// Maatram Volunteer Quest · Part 10: Automatic Background FCM Count-Sync Worker
// Drains public.fcm_count_update_queue in bounded batches and sends coalesced
// count-update data+notification payloads ONLY to authorized original broadcast
// recipients with approved profile_volunteer_links and active device tokens.
//
// Invocation authorization (server-side / scheduled worker):
//   - Scheduled pg_cron / Database Webhook with header `x-worker-secret: <FCM_WORKER_SECRET>`
//   - OR service_role Bearer token / active approved admin JWT.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-worker-secret",
};

const DEFAULT_BATCH_SIZE = 100;
const MAX_BATCHES_PER_RUN = 10;

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === "string" ? new TextEncoder().encode(input) : input;
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const raw = atob(b64);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes.buffer;
}

async function getFirebaseAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${claim}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(unsigned),
    ),
  );
  const assertion = `${unsigned}.${base64UrlEncode(sig)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`OAuth token exchange failed (${res.status})`);
  const data = await res.json();
  return data.access_token as string;
}

function jsonResponse(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const workerSecret = Deno.env.get("FCM_WORKER_SECRET") ?? "";
    const saRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";

    if (!supabaseUrl || !anonKey || !serviceKey) {
      return jsonResponse({ error: "Supabase environment not configured" }, 500);
    }

    const reqSecret = req.headers.get("x-worker-secret") ?? "";
    const authHeader = req.headers.get("Authorization") ?? "";
    const isWorker = workerSecret !== "" && reqSecret === workerSecret;
    const isServiceRole = authHeader === `Bearer ${serviceKey}`;

    const adminClient = createClient(supabaseUrl, serviceKey);
    if (!isWorker && !isServiceRole) {
      if (!authHeader) return jsonResponse({ error: "Unauthorized" }, 401);
      const userClient = createClient(supabaseUrl, anonKey, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data: { user }, error: userErr } = await userClient.auth.getUser();
      if (userErr || !user) return jsonResponse({ error: "Unauthorized" }, 401);
      const { data: profile, error: profErr } = await adminClient
        .from("profiles")
        .select("role, verification")
        .eq("id", user.id)
        .single();
      if (profErr || !profile || profile.role !== "admin" || profile.verification !== "approved") {
        return jsonResponse({ error: "Forbidden" }, 403);
      }
    }

    if (!saRaw) {
      return jsonResponse({
        acceptedByFcm: 0,
        failed: 0,
        skipped: true,
        reason: "FIREBASE_SERVICE_ACCOUNT_JSON secret not configured",
      });
    }

    // Prevent recursive webhook loops when record_fcm_count_update_result
    // updates fcm_count_update_queue.status to 'sent'.
    try {
      const bodyText = await req.text();
      if (bodyText.trim().length > 0) {
        const hookPayload = JSON.parse(bodyText) as {
          type?: string;
          record?: { status?: string };
        };
        if (
          hookPayload?.record &&
          hookPayload.record.status !== undefined &&
          hookPayload.record.status !== "pending"
        ) {
          return jsonResponse({
            skipped: true,
            reason: `Ignoring non-pending queue state (${hookPayload.record.status})`,
          });
        }
      }
    } catch {
      // Empty or non-JSON manual trigger body continues normally.
    }

    const sa = JSON.parse(saRaw) as Partial<ServiceAccount>;
    if (!sa.project_id || !sa.client_email || !sa.private_key) {
      return jsonResponse({ error: "Invalid Firebase service account configuration" }, 500);
    }

    const accessToken = await getFirebaseAccessToken(sa as ServiceAccount);
    const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    let acceptedByFcm = 0;
    let failed = 0;
    let skippedStaleOrRevoked = 0;
    let deactivated = 0;
    let resultRecordErrors = 0;
    let batches = 0;
    let hasMore = false;

    while (batches < MAX_BATCHES_PER_RUN) {
      batches++;
      const { data: rows, error: claimErr } = await adminClient.rpc(
        "claim_fcm_count_updates",
        { p_limit: DEFAULT_BATCH_SIZE },
      );
      if (claimErr) throw claimErr;
      const batch = Array.isArray(rows) ? rows : [];
      if (batch.length === 0) {
        hasMore = false;
        break;
      }

      for (const row of batch) {
        const { data: ready, error: readyErr } = await adminClient.rpc(
          "verify_fcm_count_attempt_ready",
          { p_attempt_id: row.attempt_id, p_claim_nonce: row.claim_nonce },
        );
        if (readyErr || ready !== true) {
          skippedStaleOrRevoked++;
          continue;
        }

        const remaining = Math.max(0, Number(row.capacity) - Number(row.confirmed_count));
        const bodyText = row.cancelled
          ? `${row.event_name} has been cancelled.`
          : remaining === 0 && Number(row.capacity) > 0
            ? `${row.event_name}: Full (${row.confirmed_count}/${row.capacity} registered)`
            : `${row.event_name}: ${row.confirmed_count}/${row.capacity} registered (${remaining} slots left)`;

        const payload = {
          message: {
            token: row.token,
            data: {
              type: "count_sync",
              event_id: String(row.event_id),
              event_name: String(row.event_name || "Maatram Volunteering"),
              description: String(row.event_description || bodyText),
              date: String(row.event_date || ""),
              location: String(row.event_location || ""),
              link: `/opportunities/${row.event_id}`,
              confirmed_count: String(row.confirmed_count),
              capacity: String(row.capacity),
              cancelled: String(Boolean(row.cancelled)),
              count_version: String(row.count_version),
            },
            android: {
              collapse_key: `count_${row.event_id}`,
              priority: "NORMAL",
            },
          },
        };

        const res = await fetch(fcmEndpoint, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(payload),
        });

        if (res.ok) {
          const json = await res.json();
          const { data: rec, error: recErr } = await adminClient.rpc(
            "record_fcm_count_update_result",
            {
              p_attempt_id: row.attempt_id,
              p_claim_nonce: row.claim_nonce,
              p_event_id: row.event_id,
              p_count_version: row.count_version,
              p_token_id: row.token_id,
              p_success: true,
              p_message_id: json?.name ?? null,
              p_error: null,
              p_deactivate_token: false,
            },
          );
          if (recErr || rec !== true) resultRecordErrors++;
          else acceptedByFcm++;
        } else {
          const errText = await res.text();
          // Deactivate ONLY for UNREGISTERED tokens, never generic INVALID_ARGUMENT.
          const unregistered =
            res.status === 404 || errText.includes("UNREGISTERED");
          const { data: rec, error: recErr } = await adminClient.rpc(
            "record_fcm_count_update_result",
            {
              p_attempt_id: row.attempt_id,
              p_claim_nonce: row.claim_nonce,
              p_event_id: row.event_id,
              p_count_version: row.count_version,
              p_token_id: row.token_id,
              p_success: false,
              p_message_id: null,
              p_error: errText.slice(0, 400),
              p_deactivate_token: unregistered,
            },
          );
          if (recErr || rec !== true) resultRecordErrors++;
          failed++;
          if (unregistered) deactivated++;
        }
      }

      hasMore = batch.length === DEFAULT_BATCH_SIZE;
      if (!hasMore) break;
    }

    return jsonResponse({
      acceptedByFcm,
      failed,
      skippedStaleOrRevoked,
      deactivated,
      resultRecordErrors,
      batches,
      hasMore,
    });
  } catch (err) {
    return jsonResponse(
      { error: (err as Error).message ?? "Internal error" },
      500,
    );
  }
});

// Maatram Volunteer Quest · Part 9: Server-Side FCM Tier Delivery Edge Function
// Sends FCM HTTP v1 push notifications ONLY to verified recipients recorded in
// public.broadcast_deliveries with active device_push_tokens.
//
// Required Edge Function secrets (set on isolated test project only):
//   - SUPABASE_URL
//   - SUPABASE_ANON_KEY
//   - SUPABASE_SERVICE_ROLE_KEY
//   - FIREBASE_SERVICE_ACCOUNT_JSON  (Firebase service account JSON string; strictly server-side)

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const DEFAULT_BATCH_SIZE = 100;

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
  if (!res.ok) {
    throw new Error(`OAuth token exchange failed (${res.status})`);
  }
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
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const saRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "";

    if (!supabaseUrl || !anonKey || !serviceKey) {
      return jsonResponse({ error: "Supabase environment not configured" }, 500);
    }

    // 1. Verify caller is an approved active admin (profiles uses role + verification)
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const {
      data: { user },
      error: userErr,
    } = await userClient.auth.getUser();
    if (userErr || !user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const adminClient = createClient(supabaseUrl, serviceKey);
    const { data: profile, error: profErr } = await adminClient
      .from("profiles")
      .select("role, verification")
      .eq("id", user.id)
      .single();

    if (
      profErr ||
      !profile ||
      profile.role !== "admin" ||
      profile.verification !== "approved"
    ) {
      return jsonResponse({ error: "Admin access required" }, 403);
    }

    let body: Record<string, unknown>;
    try {
      body = (await req.json()) as Record<string, unknown>;
    } catch {
      return jsonResponse({ error: "Invalid JSON body" }, 400);
    }

    const eventId = String(body?.eventId ?? "").trim();
    const tier = Number(body?.tier);
    const batchSize = Math.min(
      Math.max(Number(body?.limit ?? DEFAULT_BATCH_SIZE) || DEFAULT_BATCH_SIZE, 1),
      500,
    );
    if (!eventId || ![1, 2, 3].includes(tier)) {
      return jsonResponse({ error: "Valid eventId and tier (1-3) required" }, 400);
    }

    if (!saRaw) {
      return jsonResponse({
        acceptedByFcm: 0,
        failed: 0,
        skippedStaleOrRevoked: 0,
        deactivated: 0,
        resultRecordErrors: 0,
        skipped: true,
        reason: "FIREBASE_SERVICE_ACCOUNT_JSON secret not configured",
      });
    }

    const sa = JSON.parse(saRaw) as Partial<ServiceAccount>;
    if (!sa.project_id || !sa.client_email || !sa.private_key) {
      return jsonResponse({ error: "Invalid Firebase service account configuration" }, 500);
    }

    const { data: deliveries, error: claimErr } = await adminClient.rpc(
      "claim_fcm_deliveries",
      { p_event_id: eventId, p_tier: tier, p_limit: batchSize },
    );
    if (claimErr) throw claimErr;

    const rows = Array.isArray(deliveries) ? deliveries : [];
    if (rows.length === 0) {
      return jsonResponse({
        acceptedByFcm: 0,
        failed: 0,
        skippedStaleOrRevoked: 0,
        deactivated: 0,
        resultRecordErrors: 0,
        hasMore: false,
      });
    }

    const accessToken = await getFirebaseAccessToken(sa as ServiceAccount);
    const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    let acceptedByFcm = 0;
    let failed = 0;
    let skippedStaleOrRevoked = 0;
    let deactivated = 0;
    let resultRecordErrors = 0;

    for (const row of rows) {
      // Revalidate recipient approval and token ownership immediately before sending
      const { data: isReady, error: readyErr } = await adminClient.rpc(
        "verify_fcm_attempt_ready",
        {
          p_attempt_id: row.attempt_id,
          p_claim_nonce: row.claim_nonce,
        },
      );
      if (readyErr || isReady !== true) {
        skippedStaleOrRevoked++;
        continue;
      }

      const payload = {
        message: {
          token: row.token,
          data: {
            type: "tier_announcement",
            event_id: String(row.event_id),
            event_name: String(row.event_name || "Maatram Volunteering"),
            description: String(row.event_description || row.notification_text || ""),
            date: String(row.event_date || ""),
            location: String(row.event_location || ""),
            confirmed_count: String(row.confirmed_count ?? 0),
            capacity: String(row.capacity ?? 0),
            cancelled: String(Boolean(row.cancelled)),
            count_version: String(row.count_version ?? 1),
            link: String(row.notification_link),
            tier: String(row.tier),
            notification_id: String(row.notification_id),
          },
          android: {
            collapse_key: `event_${row.event_id}`,
            priority: "HIGH",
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
        const { data: recorded, error: recErr } = await adminClient.rpc(
          "record_fcm_delivery_result",
          {
            p_attempt_id: row.attempt_id,
            p_claim_nonce: row.claim_nonce,
            p_delivery_id: row.delivery_id,
            p_token_id: row.token_id,
            p_success: true,
            p_message_id: json?.name ?? null,
            p_error: null,
            p_deactivate_token: false,
          },
        );
        if (recErr || recorded !== true) {
          resultRecordErrors++;
        } else {
          acceptedByFcm++;
        }
      } else {
        const errText = await res.text();
        // Deactivate ONLY for UNREGISTERED tokens, never generic INVALID_ARGUMENT.
        const invalidToken =
          res.status === 404 || errText.includes("UNREGISTERED");
        const { data: recorded, error: recErr } = await adminClient.rpc(
          "record_fcm_delivery_result",
          {
            p_attempt_id: row.attempt_id,
            p_claim_nonce: row.claim_nonce,
            p_delivery_id: row.delivery_id,
            p_token_id: row.token_id,
            p_success: false,
            p_message_id: null,
            p_error: errText.slice(0, 400),
            p_deactivate_token: invalidToken,
          },
        );
        if (recErr || recorded !== true) {
          resultRecordErrors++;
        }
        failed++;
        if (invalidToken) deactivated++;
      }
    }

    return jsonResponse({
      acceptedByFcm,
      failed,
      skippedStaleOrRevoked,
      deactivated,
      resultRecordErrors,
      hasMore: rows.length === batchSize,
    });
  } catch (err) {
    return jsonResponse(
      { error: (err as Error).message ?? "Internal error" },
      500,
    );
  }
});

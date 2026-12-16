export interface PackFile { p: string; s: number; h: string; g?: string }
export interface Manifest { game: string; version: string; total: number; files: PackFile[] }
export type Progress = (done: number, total: number, label: string) => void;

const TYPES: Record<string, string> = { webp: 'image/webp', png: 'image/png', json: 'application/json', mp3: 'audio/mpeg', m4a: 'audio/mp4', glb: 'model/gltf-binary', bin: 'application/octet-stream', hdr: 'application/octet-stream' };
const sha = async (b: ArrayBuffer) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', b))].map((x) => x.toString(16).padStart(2, '0')).join('').slice(0, 32);

/** Downloads the game files once, checks every one, keeps them on the device and serves them offline. */
export class Pack {
  manifest!: Manifest;
  private urls = new Map<string, string>();
  private data = new Map<string, ArrayBuffer>();
  fromCache = 0;
  downloaded = 0;
  /** [keep] false: the files already live on this device (inside the app), so no second copy is made. */
  constructor(readonly base: string, private keep = true) {}

  private get store() { return `maatram-${this.manifest.game}-${this.manifest.version}`; }
  private async cache(): Promise<Cache | null> { try { return this.keep && 'caches' in self ? await caches.open(this.store) : null; } catch { return null; } }

  async open() {
    const key = 'mq.manifest.' + this.base;
    try {
      const r = await fetch(this.base + 'manifest.json', { cache: 'no-cache' });
      if (!r.ok) throw new Error(`manifest ${r.status}`);
      this.manifest = await r.json();
      localStorage.setItem(key, JSON.stringify(this.manifest));
    } catch (e) {
      // Offline: carry on with the copy already on this device.
      const old = localStorage.getItem(key);
      if (!old) throw e;
      this.manifest = JSON.parse(old);
    }
    if ('caches' in self) for (const k of await caches.keys()) if (k.startsWith(`maatram-${this.manifest.game}-`) && k !== this.store) await caches.delete(k);
    return this.manifest;
  }

  /** Bytes still to download. */
  async missing() {
    const c = await this.cache();
    if (!c) return this.manifest.total;
    const have = new Set((await c.keys()).map((r) => new URL(r.url).pathname));
    return this.manifest.files.reduce((a, f) => a + (have.has(new URL(this.base + f.p, location.href).pathname) ? 0 : f.s), 0);
  }

  async prepare(progress: Progress, signal?: AbortSignal) {
    const c = await this.cache(), total = this.manifest.total;
    let done = 0;
    const queue = [...this.manifest.files];
    const one = async (f: PackFile) => {
      const u = new URL(this.base + f.p, location.href).href;
      let buf: ArrayBuffer | null = null;
      const hit = await c?.match(u);
      if (hit) { const b = await hit.arrayBuffer(); if (b.byteLength === f.s) { buf = b; this.fromCache += f.s; } else await c!.delete(u); }
      for (let n = 0; !buf; n++) {
        try {
          const r = await fetch(u, { signal });
          if (!r.ok) throw new Error(`${f.p}: ${r.status}`);
          const b = await r.arrayBuffer();
          if (b.byteLength !== f.s || (crypto.subtle && (await sha(b)) !== f.h)) throw new Error(`${f.p}: the file arrived damaged`);
          buf = b;
          this.downloaded += f.s;
          try { await c?.put(u, new Response(b.slice(0), { headers: { 'content-type': TYPES[f.p.split('.').pop()!] ?? 'application/octet-stream' } })); } catch { /* storage full: the game still runs from memory */ }
        } catch (e) {
          if (signal?.aborted || n >= 4) throw e;
          await new Promise((ok) => setTimeout(ok, 500 * 2 ** n));
        }
      }
      this.data.set(f.p, buf);
      done += f.s;
      progress(done, total, f.p);
    };
    await Promise.all(Array.from({ length: 6 }, async () => { for (let f = queue.shift(); f; f = queue.shift()) await one(f); }));
  }

  has(p: string) { return this.data.has(p) || this.urls.has(p); }
  bytes(p: string) { const b = this.data.get(p); if (!b) throw new Error('Missing game file ' + p); return b; }
  json<T>(p: string): T { return JSON.parse(new TextDecoder().decode(this.bytes(p))); }
  url(p: string) {
    let u = this.urls.get(p);
    if (!u) { this.urls.set(p, (u = URL.createObjectURL(new Blob([this.bytes(p)], { type: TYPES[p.split('.').pop()!] ?? '' })))); this.data.delete(p); } // one copy is enough
    return u;
  }
  /** The engine has taken what it needs from this file: gives the memory back. */
  drop(p: string) { const u = this.urls.get(p); if (u) URL.revokeObjectURL(u); this.urls.delete(p); this.data.delete(p); }
  async clear() { if ('caches' in self) for (const k of await caches.keys()) if (k.startsWith('maatram-')) await caches.delete(k); }
  dispose() { for (const u of this.urls.values()) URL.revokeObjectURL(u); this.urls.clear(); this.data.clear(); }
}

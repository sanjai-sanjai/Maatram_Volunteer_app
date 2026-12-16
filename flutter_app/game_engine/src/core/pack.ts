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

  /** One whole, checked file: from the copy on the device, or fetched (and then kept there). */
  private async read(f: PackFile, c: Cache | null, signal?: AbortSignal) {
    const u = new URL(this.base + f.p, location.href).href, hit = await c?.match(u);
    if (hit) { const b = await hit.arrayBuffer(); if (b.byteLength === f.s) { this.fromCache += f.s; return b; } await c!.delete(u); }
    for (let n = 0; ; n++) {
      try {
        const r = await fetch(u, { signal });
        if (!r.ok) throw new Error(`${f.p}: ${r.status}`);
        const b = await r.arrayBuffer();
        if (b.byteLength !== f.s || (crypto.subtle && (await sha(b)) !== f.h)) throw new Error(`${f.p}: the file arrived damaged`);
        this.downloaded += f.s;
        try { if (c) { await c.put(u, new Response(b.slice(0), { headers: { 'content-type': TYPES[f.p.split('.').pop()!] ?? 'application/octet-stream' } })); this.stored.add(f.p); } } catch { /* storage full: the game still runs from memory */ }
        return b;
      } catch (e) {
        if (signal?.aborted || n >= 4) throw e;
        await new Promise((ok) => setTimeout(ok, 500 * 2 ** n));
      }
    }
  }
  private stored = new Set<string>();

  /**
   * Gets the files ready. Those that [later] names are not needed for the start: when they are inside the app they wait there,
   * and a downloaded one waits in the copy on the device, so neither costs time or memory before `need` asks for it.
   */
  async prepare(progress: Progress, signal?: AbortSignal, later: (p: string) => boolean = () => false) {
    const c = await this.cache(), inApp = !this.keep, have = new Set(c ? (await c.keys()).map((r) => new URL(r.url).pathname) : []);
    const here = (f: PackFile) => have.has(new URL(this.base + f.p, location.href).pathname);
    const queue = this.manifest.files.filter((f) => !(later(f.p) && (inApp || here(f)))), total = queue.reduce((a, f) => a + f.s, 0);
    let done = 0;
    const one = async (f: PackFile) => {
      const buf = await this.read(f, c, signal);
      if (!(later(f.p) && this.stored.has(f.p))) this.data.set(f.p, buf); // safely kept on the device: no second copy in memory
      done += f.s;
      progress(done, total, f.p);
    };
    await Promise.all(Array.from({ length: 6 }, async () => { for (let f = queue.shift(); f; f = queue.shift()) await one(f); }));
  }

  private names: Map<string, PackFile> | null = null;
  private find(p: string) { return (this.names ??= new Map(this.manifest.files.map((f) => [f.p, f]))).get(p); }
  /** Is this file part of the game? */
  has(p: string) { return !!this.find(p); }
  /** Any file of the game, also one that was not needed for the start. The caller may use up the copy it gets. */
  async need(p: string): Promise<ArrayBuffer> {
    const b = this.data.get(p); if (b) return b.slice(0);
    const f = this.find(p); if (!f) throw new Error('Missing game file ' + p);
    return this.read(f, await this.cache());
  }
  /** As `url`, for a file that may not be here yet. */
  async address(p: string) { if (!this.data.has(p) && !this.urls.has(p)) this.data.set(p, await this.need(p)); return this.url(p); }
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

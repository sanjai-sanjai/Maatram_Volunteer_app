// Shared by bench.mjs and views.mjs: serves a finished build and opens the game in a repeatable state. For development only; nothing of this is in the game.
import { createServer } from 'node:http';
import { createReadStream, existsSync, statSync } from 'node:fs';
import { extname, join } from 'node:path';
import puppeteer from 'puppeteer-core';
export const sleep = (m) => new Promise((r) => setTimeout(r, m));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.wasm': 'application/wasm', '.webp': 'image/webp', '.png': 'image/png', '.ttf': 'font/ttf', '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4' };
export function serve(dir) {
  const log = { n: 0, bytes: 0 };
  const s = createServer((q, r) => {
    const p = decodeURIComponent(q.url.split('?')[0]), f = join(dir, p === '/' ? 'index.html' : p);
    if (p.includes('..') || !existsSync(f) || !statSync(f).isFile()) { r.writeHead(404).end(); return; }
    const z = statSync(f).size; log.n++; log.bytes += z;
    r.writeHead(200, { 'content-type': TYPES[extname(f)] ?? 'application/octet-stream', 'content-length': z, 'cache-control': 'no-cache' }); createReadStream(f).pipe(r);
  });
  return new Promise((ok) => s.listen(0, '127.0.0.1', () => ok({ url: `http://127.0.0.1:${s.address().port}/`, log, close: () => s.close() })));
}
export async function browser({ free = false, low = process.env.GPU !== 'high', args = [] } = {}) {
  return puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', protocolTimeout: 900000, args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--enable-precise-memory-info', '--js-flags=--expose-gc', '--enable-webgl-draft-extensions', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', ...(free ? ['--disable-frame-rate-limit', '--disable-gpu-vsync'] : []), ...(low ? ['--force-low-power-gpu'] : []), ...args] });
}
/** Counts what reaches the graphics card, before the game starts. */
const WATCH = () => {
  const P = WebGL2RenderingContext.prototype, W = (window.__gl = { tex: 0, buf: 0, rb: 0, peak: 0, links: [], draws: 0, tris: 0, uploads: 0, programs: 0 });
  const size = new Map(), cur = new WeakMap(); const set = (o, kind, v) => { const e = size.get(o) ?? { kind, v: 0 }; W[kind] += v - e.v; e.v = v; size.set(o, e); W.peak = Math.max(W.peak, W.tex + W.buf + W.rb); };
  const px = (f) => ({ [0x8058]: 4, [0x8C43]: 4, [0x1908]: 4, [0x881A]: 8, [0x8814]: 16, [0x8815]: 12, [0x822E]: 4, [0x8230]: 8, [0x822D]: 2, [0x822F]: 4, [0x8C3A]: 4, [0x81A6]: 4, [0x8CAC]: 4, [0x88F0]: 4, [0x81A5]: 2, [0x8229]: 1, [0x822B]: 2, [0x8051]: 3, [0x1907]: 3 })[f] ?? 4;
  const b = { t: new Map(), unit: 0, buf: new Map(), rb: null }, key = (t) => (t >= 0x8515 && t <= 0x851A ? 0x8513 : t);
  const lv = new Map(); // texture -> Map(face/level -> bytes)
  const wrap = (k, f) => { const o = P[k]; P[k] = function (...a) { f.call(this, a); return o.apply(this, a); }; };
  wrap('activeTexture', (a) => { b.unit = a[0]; }); wrap('bindTexture', (a) => b.t.set(b.unit + ':' + a[0], a[1])); wrap('bindBuffer', (a) => b.buf.set(a[0], a[1])); wrap('bindRenderbuffer', (a) => { b.rb = a[1]; });
  const put = (target, level, w, h, d, fmt, bytes) => { const t = b.t.get(b.unit + ':' + key(target)); if (!t) return; const m = lv.get(t) ?? new Map(); lv.set(t, m); m.set(target + ':' + level, bytes ?? w * h * d * px(fmt)); let s = 0; for (const v of m.values()) s += v; set(t, 'tex', s); };
  wrap('texImage2D', (a) => { const src = a[5]; a.length >= 8 ? put(a[0], a[1], a[3], a[4], 1, a[2]) : put(a[0], a[1], src?.naturalWidth || src?.videoWidth || src?.width || 1, src?.naturalHeight || src?.videoHeight || src?.height || 1, 1, a[2]); });
  wrap('texImage3D', (a) => put(a[0], a[1], a[3], a[4], a[5], a[2])); wrap('compressedTexImage2D', (a) => put(a[0], a[1], a[3], a[4], 1, a[2], a[6]?.byteLength ?? a[6]));
  const st = (a, d) => { const t = b.t.get(b.unit + ':' + key(a[0])); let s = 0; for (let l = 0; l < a[1]; l++) s += Math.max(1, a[3] >> l) * Math.max(1, a[4] >> l) * d * px(a[2]); if (t) set(t, 'tex', s * (a[0] === 0x8513 ? 6 : 1)); }; wrap('texStorage2D', (a) => st(a, 1)); wrap('texStorage3D', (a) => st(a, a[5]));
  wrap('generateMipmap', (a) => { const t = b.t.get(b.unit + ':' + a[0]), m = t && lv.get(t); if (m && m.size <= 6) { let s = 0; for (const v of m.values()) s += v; set(t, 'tex', s * 4 / 3); } });
  wrap('renderbufferStorage', (a) => b.rb && set(b.rb, 'rb', a[2] * a[3] * px(a[1]))); wrap('renderbufferStorageMultisample', (a) => b.rb && set(b.rb, 'rb', Math.max(1, a[1]) * a[3] * a[4] * px(a[2])));
  wrap('bufferData', (a) => { const o = b.buf.get(a[0]); if (o) set(o, 'buf', typeof a[1] === 'number' ? a[1] : a[1]?.byteLength ?? 0); if (typeof a[1] !== 'number') W.uploads += a[1]?.byteLength ?? 0; }); wrap('bufferSubData', (a) => { W.uploads += a[2]?.byteLength ?? 0; });
  for (const [k, kind] of [['deleteTexture', 'tex'], ['deleteBuffer', 'buf'], ['deleteRenderbuffer', 'rb']]) wrap(k, (a) => { if (a[0] && size.has(a[0])) { set(a[0], kind, 0); size.delete(a[0]); lv.delete(a[0]); } });
  wrap('linkProgram', () => { W.links.push(Math.round(performance.now())); W.programs++; }); wrap('deleteProgram', () => { W.programs--; });
  wrap('drawElements', (a) => { W.draws++; W.tris += a[1] / 3; }); wrap('drawElementsInstanced', (a) => { W.draws++; W.tris += a[1] / 3 * a[4]; }); wrap('drawArrays', (a) => { W.draws++; W.tris += a[2] / 3; }); wrap('drawArraysInstanced', (a) => { W.draws++; W.tris += a[2] / 3 * a[3]; });
};
export async function open(b, url, { q = 'medium', st = 'SCHOOL_ENTERED', size = [844, 390], slow = 1, watch = true, menuOnly = false, seed = true } = {}) {
  const c = await b.createBrowserContext(), g = await c.newPage(); await g.setViewport({ width: size[0], height: size[1], deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  g.problems = []; g.on('pageerror', (e) => g.problems.push(String(e?.stack ?? e).slice(0, 400))); g.on('console', (m) => { if (/error|warn/.test(m.type()) && !/404|GL Driver|GPU stall|Failed to load resource/.test(m.text())) g.problems.push(m.text().slice(0, 300)); });
  if (slow > 1) await g.emulateCPUThrottling(slow);
  if (watch) await g.evaluateOnNewDocument(WATCH);
  await g.evaluateOnNewDocument((q, st, seed) => { if (seed) { let s = 7; Math.random = () => ((s = (s * 16807) % 2147483647) / 2147483647); } localStorage.setItem('mq.settings', JSON.stringify({ quality: q, auto: false })); if (st) localStorage.setItem('mq.school_visit.guest', JSON.stringify({ v: 1, game: 'school_visit', state: st, char: 'male', bag: ['pendrive'], permits: [], slide: 0, slides: [], heard: [], answers: {}, intro: 1, done: ['team', 'pendrive'], started: '', updated: '', completed: null, plugged: st === 'PRESENTATION_COMPLETED' })); }, q, st, seed);
  const t0 = Date.now(); await g.goto(url + '?game=school_visit&local=1'); await g.waitForSelector('.menu [data-go]', { timeout: 600000 }); g.start = Date.now() - t0; g.context0 = c;
  if (!menuOnly) { await g.click('.menu [data-go]'); await g.waitForFunction(() => window.game?.player && !document.querySelector('.load') && !document.querySelector('.menu'), { timeout: 300000 }); }
  return g;
}

// Quick before/after: what one frame costs the processor, several short rounds in turn so that a busy computer hits both alike.
// node tools/cost.mjs <build A> <build B> [quality] ; SLOW=4
import { browser, open, serve, sleep } from './lab.mjs';
const [A, B, q = 'medium'] = process.argv.slice(2), slow = +(process.env.SLOW ?? 4), R = +(process.env.R ?? 4);
for (const st of (process.env.ST ?? 'SCHOOL_ENTERED,PRESENTATION_COMPLETED').split(',')) {
  const run = []; for (const d of [A, B]) { const s = await serve(d), b = await browser({ free: false }), g = await open(b, s.url, { q, st, slow, watch: false }); await sleep(3000); await g.evaluate(() => window.game.stage.engine.stopRenderLoop()); run.push({ s, b, g, js: [], part: {} }); }
  for (let r = 0; r < R; r++) for (const x of run) { await x.g.bringToFront(); const o = await x.g.evaluate(async () => {
    const G = window.game, js = [], per = { render: 0, people: 0, player: 0, overlay: 0, campus: 0 }, un = [], wrap = (o, k, p) => { const own = Object.hasOwn(o, k), f = o[k]; o[k] = function (...a) { const t = performance.now(); try { return f.apply(this, a); } finally { per[p] += performance.now() - t; } }; un.push(() => { if (own) o[k] = f; else delete o[k]; }); };
    wrap(G.stage.scene, 'render', 'render'); wrap(G.campus, 'update', 'campus'); wrap(G, 'overlay', 'overlay'); wrap(G.player, 'update', 'player'); for (const p of G.people) wrap(p, 'update', 'people');
    const gl = G.stage.engine._gl, px = new Uint8Array(4); for (let i = 0; i < 90; i++) { if (!G.cinema) G.chase.yaw += .035; const t = performance.now(); G.tick(1 / 60); js.push(performance.now() - t); await new Promise((r) => requestAnimationFrame(r)); } un.forEach((f) => f()); for (const k in per) per[k] /= 90; return { js, per }; });
    x.js.push(...o.js); for (const k in o.per) x.part[k] = (x.part[k] ?? 0) + o.per[k] / R; }
  const out = run.map((x) => { x.js.sort((a, b) => a - b); const at = (k) => +x.js[Math.floor((x.js.length - 1) * k)].toFixed(2); return { p50: at(.5), p95: at(.95), p99: at(.99), mean: +(x.js.reduce((a, b) => a + b) / x.js.length).toFixed(2), ...Object.fromEntries(Object.entries(x.part).map(([k, v]) => [k, +v.toFixed(2)])) }; });
  console.log(st, q, slow + 'x\n  A', JSON.stringify(out[0]), '\n  B', JSON.stringify(out[1])); for (const x of run) { await x.b.close(); x.s.close(); }
}

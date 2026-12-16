// Full measurement of a finished build. node tools/bench.mjs <build folder> <out.json> [low,medium,high] ; SLOW=4 slows the processor, GPU=high uses the fast graphics card
import { writeFileSync } from 'node:fs';
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, out, qs = 'low,medium,high'] = process.argv.slice(2), slow = +(process.env.SLOW ?? 1), SEC = +(process.env.SEC ?? 15), all = [];
const states = (process.env.ST ?? 'SCHOOL_ENTERED,PRESENTATION_COMPLETED').split(',');
for (const q of qs.split(',')) for (const st of states) {
  const s = await serve(dir), r = { q, st, slow };
  // 1. the real thing: screen rate, frames as the player gets them while turning and walking
  let b = await browser(), g = await open(b, s.url, { q, st, slow }); r.start = g.start; r.files = s.log.n; r.mb = +(s.log.bytes / 1048576).toFixed(1); await sleep(5000);
  r.real = await g.evaluate(async (sec) => {
    const G = window.game, t = []; let l = performance.now(); const a = l, n0 = __gl.links.length; if (!G.cinema) G.input.run = false;
    await new Promise((ok) => { const f = (n) => { t.push(n - l); l = n; if (!G.cinema) G.chase.yaw += .012; n - a < sec * 1000 ? requestAnimationFrame(f) : ok(); }; requestAnimationFrame(f); });
    t.shift(); const x = [...t].sort((p, q) => p - q), at = (k) => +x[Math.min(x.length - 1, Math.floor(x.length * k))].toFixed(1); return { fps: +(1000 / (t.reduce((p, q) => p + q) / t.length)).toFixed(1), p50: at(.5), p95: at(.95), p99: at(.99), max: at(1), over33: t.filter((v) => v > 34).length, frames: t.length, linksInPlay: __gl.links.length - n0 };
  }, SEC);
  r.mem = await g.evaluate(async () => { const before = performance.memory.usedJSHeapSize; for (let i = 0; i < 3; i++) { gc(); await new Promise((o) => setTimeout(o, 200)); } const m = (v) => +(v / 1048576).toFixed(1); let ab = 0; try { const u = await performance.measureUserAgentSpecificMemory?.(); ab = u?.bytes ?? 0; } catch { ab = 0; } return { heapBefore: m(before), heap: m(performance.memory.usedJSHeapSize), all: m(ab), tex: m(__gl.tex), buf: m(__gl.buf), rb: m(__gl.rb), peak: m(__gl.peak), programs: __gl.programs }; });
  const cdp = await g.createCDPSession(); await cdp.send('Performance.enable'); const me = Object.fromEntries((await cdp.send('Performance.getMetrics')).metrics.map((m) => [m.name, m.value])); r.mem.arrays = undefined; r.nodes = me.Nodes; r.listeners = me.JSEventListeners; r.problems = g.problems; await b.close();
  // 2. without the screen limit: what one frame costs
  b = await browser({ free: true }); g = await open(b, s.url, { q, st, slow }); await sleep(5000);
  r.cost = await g.evaluate(async () => {
    const G = window.game, e = G.stage.engine, gl = e._gl, ext = gl.getExtension('EXT_disjoint_timer_query_webgl2'), js = [], qs = [], tick = G.tick, sc = G.stage.scene; let n = 0; const d0 = __gl.draws, t0 = __gl.tris, u0 = __gl.uploads;
    const per = { people: 0, campus: 0, overlay: 0, render: 0, player: 0 }, un = [], wrap = (o, k, p) => { const own = Object.hasOwn(o, k), f = o[k]; o[k] = function (...a) { const t = performance.now(); try { return f.apply(this, a); } finally { per[p] += performance.now() - t; } }; un.push(() => { if (own) o[k] = f; else delete o[k]; }); };
    wrap(sc, 'render', 'render'); wrap(G.campus, 'update', 'campus'); wrap(G, 'overlay', 'overlay'); if (G.player) wrap(G.player, 'update', 'player'); for (const p of G.people) wrap(p, 'update', 'people');
    G.tick = function (dt) { const Q = ext && gl.createQuery(); if (Q) gl.beginQuery(ext.TIME_ELAPSED_EXT, Q); const t = performance.now(); if (!G.cinema) G.chase.yaw += .012; tick.call(G, Math.min(dt, .033)); js.push(performance.now() - t); if (Q) { gl.endQuery(ext.TIME_ELAPSED_EXT); qs.push(Q); } n++; };
    const a = performance.now(); await new Promise((o) => setTimeout(o, 10000)); const sec = (performance.now() - a) / 1000; G.tick = tick; un.forEach((f) => f()); const draws = __gl.draws - d0, tris = __gl.tris - t0, up = __gl.uploads - u0;
    await new Promise((o) => setTimeout(o, 600)); const gpu = qs.filter((x) => gl.getQueryParameter(x, gl.QUERY_RESULT_AVAILABLE)).map((x) => gl.getQueryParameter(x, gl.QUERY_RESULT) / 1e6).sort((p, k) => p - k); js.sort((p, k) => p - k); const at = (l, k) => (l.length ? +l[Math.floor((l.length - 1) * k)].toFixed(2) : null);
    return { fps: +(n / sec).toFixed(1), js50: at(js, .5), js95: at(js, .95), js99: at(js, .99), gpu50: at(gpu, .5), gpu95: at(gpu, .95), draws: Math.round(draws / n), tris: Math.round(tris / n), uploadKB: Math.round(up / n / 1024), per: Object.fromEntries(Object.entries(per).map(([k, v]) => [k, +(v / n).toFixed(2)])), people: G.people.size, px: e.getRenderWidth() + 'x' + e.getRenderHeight(), card: e.getGlInfo().renderer.slice(0, 60) };
  });
  await b.close(); s.close(); all.push(r); console.log(JSON.stringify(r)); writeFileSync(out, JSON.stringify(all, null, 1));
}

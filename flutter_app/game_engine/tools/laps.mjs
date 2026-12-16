// Where and when do slow frames happen? Walks the same loop several times; a slow frame only on the first lap is a first-use cost. For development only.
// node tools/laps.mjs <build> [quality] [laps] [st]
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, q = 'high', laps = '3', st = 'SCHOOL_ENTERED'] = process.argv.slice(2), s = await serve(dir), b = await browser(), g = await open(b, s.url, { q, st, watch: false }); await sleep(4000);
const r = await g.evaluate(async (laps) => {
  const G = window.game, gl = G.stage.engine._gl, ext = gl.getExtension('EXT_disjoint_timer_query_webgl2'), now = () => performance.now(), spots = [[0, 25], [-8, 46], [10, 47.4], [5, 22]], me = () => [G.player.who.position.x, -G.player.who.position.z]; let path = [], k = -1;
  const steer = () => { const m = me(); if (k < 0 || Math.hypot(m[0] - spots[k % 4][0], m[1] - spots[k % 4][1]) < 1.5) { k++; path = G.nav.path(m, spots[k % 4]); } let j = 0, best = 1e9; path.forEach((v, i) => { const d = Math.hypot(v[0] - m[0], v[1] - m[1]); if (d < best) { best = d; j = i; } }); const t = path[Math.min(path.length - 1, j + 1)] ?? spots[k % 4], a = Math.atan2(t[0] - m[0], -(t[1] - m[1])) - G.chase.yaw; G.input.run = true; G.input.x = -Math.sin(a); G.input.y = Math.cos(a); };
  const tick = G.tick, L = []; let last = 0;
  await new Promise((ok) => { G.tick = function (dt) { const t = now(); if (last) L.at(-1).gap = t - last; last = t; if (k >= 4 * laps) { G.tick = tick; ok(); return; } steer(); const Q = gl.createQuery(), d = { k, at: me(), yaw: G.chase.yaw, Q, gap: 0 }; gl.beginQuery(ext.TIME_ELAPSED_EXT, Q); tick.call(G, dt); d.js = now() - t; gl.endQuery(ext.TIME_ELAPSED_EXT); L.push(d); }; });
  G.input.reset(); await new Promise((o) => setTimeout(o, 800));
  return L.map((d) => ({ k: d.k, x: d.at[0], z: d.at[1], yaw: d.yaw, gap: d.gap, js: d.js, gpu: gl.getQueryParameter(d.Q, gl.QUERY_RESULT_AVAILABLE) ? gl.getQueryParameter(d.Q, gl.QUERY_RESULT) / 1e6 : -1 }));
}, +laps);
for (let l = 0; l < +laps; l++) { const p = r.filter((d) => Math.floor(d.k / 4) === l), slow = p.map((d, i) => ({ ...d, i })).filter((d) => d.gap > 28); const sorted = p.map((d) => d.gap).sort((a, b) => a - b); console.log(`lap ${l + 1}: ${p.length} frames, p99 ${sorted[Math.floor(p.length * .99)].toFixed(1)}, slow ${slow.length}`); for (const d of slow) console.log(`   gap ${d.gap.toFixed(0)} js ${d.js.toFixed(1)} gpu ${d.gpu.toFixed(1)} (next ${p[d.i + 1]?.gpu.toFixed(1)}, before ${p[d.i - 1]?.gpu.toFixed(1)}) leg ${d.k % 4} at ${d.x.toFixed(1)},${d.z.toFixed(1)} yaw ${d.yaw.toFixed(2)}`); }
console.log(g.problems.join('|') || 'no errors'); await b.close(); s.close();

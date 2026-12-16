// What does each part of the picture cost on the graphics card? Fixed cameras, one switch at a time, taking turns. For development only.
// node tools/gpu.mjs <build> [quality] [rounds]
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, q = 'high', rounds = '4'] = process.argv.slice(2), s = await serve(dir), b = await browser({ free: true }), g = await open(b, s.url, { q, st: 'SCHOOL_ENTERED', watch: false }); await sleep(3000);
const r = await g.evaluate(async (rounds) => {
  const G = window.game, S = G.stage, sc = S.scene, p = S.pipe, gl = S.engine._gl, ext = gl.getExtension('EXT_disjoint_timer_query_webgl2'), wait = (m) => new Promise((o) => setTimeout(o, m));
  const front = (a, c) => a._distanceToCamera - c._distanceToCamera;
  const T = { 'as it is': [() => {}, () => {}], 'no bloom': [() => { p.bloomEnabled = false; }, () => { p.bloomEnabled = true; }], 'no sharpen': [() => { p.sharpenEnabled = false; }, () => { p.sharpenEnabled = true; }], 'no fxaa': [() => { p.fxaaEnabled = false; }, () => { p.fxaaEnabled = true; }], 'msaa 1': [() => { p.samples = 1; }, () => { p.samples = 4; }], 'no shadow map': [() => { S.shadow.getShadowMap().refreshRate = 0; }, () => { S.shadow.getShadowMap().refreshRate = 1; }], 'near first': [() => sc.setRenderingOrder(0, front), () => sc.setRenderingOrder(0, null)], 'no scene': [() => { sc.meshes.forEach((m) => { m.__v = m.isVisible; m.isVisible = false; }); }, () => { sc.meshes.forEach((m) => { m.isVisible = m.__v; }); }] };
  const spots = [[0, 12, Math.PI], [0, 32, Math.PI], [2, 47, 4.77], [2.5, 38, 6.1]], R = {}; let cam = null;
  const one = async (n) => { const L = [], tick = G.tick; await new Promise((ok) => { let i = 0; G.tick = function (dt) { const Q = i > 12 ? gl.createQuery() : null; if (Q) gl.beginQuery(ext.TIME_ELAPSED_EXT, Q); tick.call(G, dt); if (Q) { gl.endQuery(ext.TIME_ELAPSED_EXT); L.push(Q); } if (++i > n + 12) { G.tick = tick; ok(); } }; }); await wait(250); const v = L.filter((x) => gl.getQueryParameter(x, gl.QUERY_RESULT_AVAILABLE)).map((x) => gl.getQueryParameter(x, gl.QUERY_RESULT) / 1e6).sort((a, c) => a - c); L.forEach((x) => gl.deleteQuery(x)); return v[v.length >> 1]; };
  void cam; for (const [i, at] of spots.entries()) { const v = G.player.who.position.clone(); v.x = at[0]; v.z = -at[1]; G.player.place(v, at[2]); G.chase.yaw = at[2]; await wait(1500); for (let n = 0; n < rounds; n++) for (const k of Object.keys(T)) { T[k][0](); await wait(60); (R[k] ??= []).push([i, await one(40)]); T[k][1](); } }
  return R;
}, +rounds);
const med = (l) => [...l].sort((a, c) => a - c)[l.length >> 1]; for (const [k, l] of Object.entries(r)) console.log(k.padEnd(16), [0, 1, 2, 3].map((i) => med(l.filter((v) => v[0] === i).map((v) => v[1])).toFixed(2)).join('  '));
console.log(g.problems.join('|') || 'no errors'); await b.close(); s.close();

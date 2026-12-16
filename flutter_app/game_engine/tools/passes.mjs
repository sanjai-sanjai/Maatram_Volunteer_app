// Time of every drawing pass on the graphics card, one after the other. For development only. node tools/passes.mjs <build> [quality] [st]
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, q = 'high', st = 'SCHOOL_ENTERED'] = process.argv.slice(2), s = await serve(dir), b = await browser({ free: true }), g = await open(b, s.url, { q, st, watch: false }); await sleep(3000); if (process.env.EXEC) console.log('with', await g.evaluate(process.env.EXEC));
const r = await g.evaluate(async () => {
  const G = window.game, e = G.stage.engine, gl = e._gl, ext = gl.getExtension('EXT_disjoint_timer_query_webgl2'), L = []; let cur = null, on = false, n = 0;
  const stop = () => { if (cur) { gl.endQuery(ext.TIME_ELAPSED_EXT); cur.draws ? L.push(cur) : gl.deleteQuery(cur.Q); cur = null; } }, start = (w) => { stop(); if (on) { cur = { Q: gl.createQuery(), w, names: new Set(), draws: 0, n, vp: [0, 0] }; gl.beginQuery(ext.TIME_ELAPSED_EXT, cur.Q); } };
  const bf = gl.bindFramebuffer; gl.bindFramebuffer = function (t, f) { if (t !== gl.READ_FRAMEBUFFER) start(); return bf.call(this, t, f); };
  const bl = gl.blitFramebuffer; gl.blitFramebuffer = function (...a) { if (cur) { cur.draws++; cur.names.add('resolve'); cur.vp = [a[2], a[3]]; } return bl.apply(this, a); };
  const en = e.enableEffect; let name = ''; e.enableEffect = function (x) { const f = x?.effect ?? x; name = (typeof f?.name === 'string' ? f.name : f?.name?.fragmentElement ?? f?.name?.fragment ?? '?'); return en.call(this, x); };
  for (const k of ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced']) { const o = gl[k]; gl[k] = function (...a) { if (cur) { cur.draws++; cur.names.add(name); const v = e._viewportCached ?? {}; cur.vp = [v.z, v.w]; } return o.apply(this, a); }; }
  const tick = G.tick; await new Promise((ok) => { G.tick = function (dt) { on = ++n > 20; start(); tick.call(G, dt); on = false; stop(); if (n > 120) { G.tick = tick; ok(); } }; }); await new Promise((o) => setTimeout(o, 800));
  const by = new Map(); let i = 0, f = -1; for (const c of L) { if (c.n !== f) { f = c.n; i = 0; } const k = i++ + ' ' + (c.names.size > 3 ? 'SCENE ' + c.names.size + ' kinds' : [...c.names].join('+')) + ' ' + c.vp.join('x'); if (!gl.getQueryParameter(c.Q, gl.QUERY_RESULT_AVAILABLE)) continue; (by.get(k) ?? by.set(k, []).get(k)).push([gl.getQueryParameter(c.Q, gl.QUERY_RESULT) / 1e6, c.draws]); }
  return [...by].map(([k, v]) => [k, v.length, v.map((x) => x[0]).sort((a, c) => a - c)[v.length >> 1], v[0][1]]);
});
let sum = 0; for (const [k, n, ms, d] of r) if (n > 5) { sum += ms * (n / 100); console.log(ms.toFixed(2).padStart(6), 'ms', String(n).padStart(4), 'x', String(d).padStart(4), 'draws ', k); } console.log(sum.toFixed(2), 'ms together', g.problems.join('|')); await b.close(); s.close();

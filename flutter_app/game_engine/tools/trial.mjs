// Before and after under the same conditions. For development only.
// node tools/trial.mjs <original build> <new build> <out.jsonl> [repeats] [low,medium,high] [1,4]
// The two versions take turns (A B, B A, …). Every sample: fresh browser, same random numbers, same 15 s walk by the clock (not by the frame). Each line also says whether the charger was in
// and how fast a fixed piece of work ran (cal), so samples taken while the computer was slowed down can be told apart. summary.py reads the file.
// AC=1 waits until the charger is in and the processor runs at its normal speed, and repeats a sample that was slowed down (a hot laptop or one on battery is 3 to 5 times slower).
import { execFileSync } from 'node:child_process';
import { appendFileSync, existsSync, readFileSync } from 'node:fs';
import { browser, open, serve, sleep } from './lab.mjs';
const [A, B, out, reps = '5', qs = 'low,medium,high', slows = '1,4'] = process.argv.slice(2), done = new Set(existsSync(out) ? readFileSync(out, 'utf8').trim().split('\n').filter(Boolean).map((l) => { const r = JSON.parse(l); return [r.v, r.q, r.st, r.slow, r.rep].join(); }) : []);
const power = () => { try { return execFileSync('powershell', ['-NoProfile', '-Command', "$b=(Get-CimInstance Win32_Battery).BatteryStatus; $p=(Get-Counter '\\Processor Information(_Total)\\% Processor Performance').CounterSamples[0].CookedValue; \"$b $([math]::Round($p))\""]).toString().trim().split(' ').map(Number); } catch { return [0, 0]; } };
const run = async (dir, q, st, slow) => {
  const [battery, speed] = power(), s = await serve(dir), b = await browser(), g = await open(b, s.url, { q, st, slow }), r = { battery, speed, start: g.start, files: s.log.n, mb: +(s.log.bytes / 1048576).toFixed(1) }; await sleep(slow > 1 ? 6000 : 4000);
  Object.assign(r, await g.evaluate(async (sec) => {
    const G = window.game, gl = G.stage.engine._gl, ext = gl.getExtension('EXT_disjoint_timer_query_webgl2'), now = () => performance.now(), js = [], gaps = [], qs = [], sleep = (m) => new Promise((o) => setTimeout(o, m));
    let x = 1; const c0 = now(); for (let i = 0; i < 6e6; i++) x = (x * 16807 + i) % 2147483647; const cal = now() - c0 + (x < 0 ? 1 : 0);
    const spots = [[0, 25], [-8, 46], [10, 47.4], [5, 22]], me = () => [G.player.who.position.x, -G.player.who.position.z]; let path = [], k = -1; const walks = !G.cinema && !!G.goal;
    const steer = (dt) => { const m = me(); if (k < 0 || Math.hypot(m[0] - spots[k % 4][0], m[1] - spots[k % 4][1]) < 1.5) { k++; path = G.nav.path(m, spots[k % 4]); } let j = 0, best = 1e9; path.forEach((v, i) => { const d = Math.hypot(v[0] - m[0], v[1] - m[1]); if (d < best) { best = d; j = i; } }); const t = path[Math.min(path.length - 1, j + 1)] ?? spots[k % 4], a = Math.atan2(t[0] - m[0], -(t[1] - m[1])) - G.chase.yaw; G.input.run = true; G.input.x = -Math.sin(a); G.input.y = Math.cos(a); void dt; };
    const tick = G.tick, d0 = __gl.draws, t0 = __gl.tris, u0 = __gl.uploads, l0 = __gl.links.length; let n = 0, last = 0;
    await new Promise((ok) => { const a = now(); G.tick = function (dt) {
      const t = now(); if (last) gaps.push(t - last); last = t; if (walks) steer(dt); const Q = ext && n % 2 === 0 ? gl.createQuery() : null; if (Q) gl.beginQuery(ext.TIME_ELAPSED_EXT, Q); const j0 = now(); tick.call(G, dt); js.push(now() - j0); if (Q) { gl.endQuery(ext.TIME_ELAPSED_EXT); qs.push(Q); } n++; if (t - a > sec * 1000) { G.tick = tick; ok(); } }; });
    const draws = __gl.draws - d0, tris = __gl.tris - t0, up = __gl.uploads - u0, links = __gl.links.length - l0; G.input.reset(); await sleep(500);
    const gpu = qs.filter((v) => gl.getQueryParameter(v, gl.QUERY_RESULT_AVAILABLE)).map((v) => gl.getQueryParameter(v, gl.QUERY_RESULT) / 1e6), f = (l) => l.map((v) => +v.toFixed(2));
    for (let i = 0; i < 3; i++) { gc(); await sleep(150); } const m = (v) => +(v / 1048576).toFixed(1);
    return { cal: +cal.toFixed(1), gaps: f(gaps), js: f(js), gpu: f(gpu), draws: draws / n, tris: Math.round(tris / n), upKB: +(up / n / 1024).toFixed(1), links, walked: walks, heap: m(performance.memory.usedJSHeapSize), tex: m(__gl.tex), buf: m(__gl.buf), rb: m(__gl.rb), peak: m(__gl.peak), programs: __gl.programs, card: G.stage.engine.getGlInfo().renderer.slice(0, 50), px: G.stage.engine.getRenderWidth() + 'x' + G.stage.engine.getRenderHeight() };
  }, 15)); r.problems = g.problems; await b.close(); s.close(); return r;
};
const fixed = () => { let x = 1; const a = performance.now(); for (let i = 0; i < 6e6; i++) x = (x * 16807 + i) % 2147483647; return performance.now() - a + (x < 0 ? 1 : 0); };
const calm = async () => { if (!process.env.AC) return; await sleep(8000); while (power()[0] !== 2 || Math.min(fixed(), fixed(), fixed()) > 200) await sleep(30000); };
for (let rep = 0; rep < +reps; rep++) for (const slow of slows.split(',').map(Number)) for (const q of qs.split(',')) for (const st of ['SCHOOL_ENTERED', 'PRESENTATION_COMPLETED']) for (const v of rep % 2 ? ['B', 'A'] : ['A', 'B']) {
  if (done.has([v, q, st, slow, rep].join())) continue;
  try { let r; do { await calm(); r = { v, q, st, slow, rep, at: new Date().toISOString(), ...(await run(v === 'A' ? A : B, q, st, slow)) }; } while (process.env.AC && (power()[0] !== 2 || r.cal > 200 * (slow > 1 ? 4 : 1))); appendFileSync(out, JSON.stringify(r) + '\n'); const s = [...r.gaps].sort((a, b) => a - b); console.log(rep, slow + 'x', q, st.slice(0, 8), v, 'fps', (1000 / (r.gaps.reduce((a, b) => a + b) / r.gaps.length)).toFixed(1), 'p99', s[Math.floor(s.length * .99)], 'cal', r.cal, 'power', r.battery, r.speed); } catch (e) { console.log(rep, slow, q, st, v, 'SAMPLE FAILED', String(e).slice(0, 200)); }
}

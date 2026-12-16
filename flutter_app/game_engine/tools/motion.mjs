// Repeatable movement. For development only.
//   node tools/motion.mjs rates <build>                 the same joystick movements at 30, 60 and 120 pictures a second: does everybody end up in the same place?
//   node tools/motion.mjs film <build> <out> [quality]  the same walk with the team, picture by picture, to compare two versions in motion (compare.py on <out>, film.mp4 to watch)
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { browser, open, serve, sleep } from './lab.mjs';
const [mode, dir, out, q = 'medium'] = process.argv.slice(2), s = await serve(dir), b = await browser();
/** Stops the clock and the story, and puts everybody in the same pose, so only the test moves time. */
const hold = (g) => g.evaluate(() => {
  const G = window.game; G.stage.engine.stopRenderLoop(); G.stage.auto = false; G.goal = null; G.onFrame = G.onFrame ?? null; G.timers.length = G.checks.length = 0; G.onFar = null; G.aside = async () => {}; G.tell = () => {}; G.sound.update = () => {};
  Math.random = () => .37; const seen = {}; G.walks.clear();
  for (const p of G.people) {
    const i = (seen[p.kind] = (seen[p.kind] ?? -1) + 1), base = p.base; p.variant = (i * .37 + .11) % 1; const h = p.pos[0].y ? Math.abs(p.pos[0].y) : .9; p.hipScale = h / (p.clip('idle').hip || h); p.blink = 1.5 + i * .4; p.vis = 0; p.tick = i; p.skip = 0; p.mouth = 0; p.look[0] = p.look[1] = 0; p.lookAt = null; p.wantYaw = null; p.face = 'neutral'; p.yaw = Math.round(p.yaw * 10) / 10;
    p.tracks.length = 0; p.play(p.seated ? (/^sit/.test(base) ? base : 'sit') : 'idle'); for (const t of p.tracks) { t.t = (i * .61 + .3) % t.clip.sec; t.w = 1; } for (const l of Object.values(p.morphs)) for (const m of l) m.influence = 0;
  }
  // the passers-by each walk one fixed way
  const ways = [[-6, 16, -6, 44], [8, 40, 8, 14], [-14, 24, 12, 26], [12, 33, -12, 35], [-10, 47.4, 14, 47.4], [4, 20, -12, 20], [16, 18, 16, 40]]; let w = 0; for (const p of G.walkers) if (!p.seated) { const v = ways[w++ % ways.length]; G.put(p, v[0], v[1], 0); void G.go(p, v[2], v[3], { speed: 1.2 }); }
  G.campus.time = 3; G.put(G.player.who, 0, 9, Math.PI); G.mates.forEach((m, i) => G.put(m, [-.9, .9, -1.6, 1.7][i], 7.6 - (i >> 1) * .8, Math.PI)); G.chase.yaw = G.player.who.yaw; G.chase.pitch = .16; G.chase.idle = 9; G.resetTrail(); G.following = true; G.input.reset(); G.input.enabled = true; G.player.active = true; G.chase.d = 3.15; G.chase.back = 1; G.stepT = .2;
  for (const p of G.people) { p.root.rotation.y = p.yaw; p.relight(1); } const c = document.createElement('style'); c.textContent = 'body > *:not(#view) { display: none !important }'; document.head.append(c);
});
// joystick x, y, run, camera drag in points a second: from second, to second
const PLAN = [[0, 3, 0, 1, 0, 0], [3, 5, .6, .8, 0, 0], [5, 9, 0, 1, 1, 0], [9, 10, 0, 0, 0, 60], [10, 13, 0, 1, 1, 0], [13, 15, -.7, .7, 0, 0], [15, 17, 0, .5, 0, -70], [17, 20, 0, 1, 1, 0]];
const step = (g, i, dt, draw) => g.evaluate((i, dt, PLAN, draw) => { const G = window.game, t = i * dt, p = PLAN.find((v) => t >= v[0] && t < v[1]) ?? [0, 0, 0, 0, 0, 0]; G.input.x = p[2]; G.input.y = p[3]; G.input.run = !!p[4]; if (p[5]) G.input.dx += p[5] * dt; const f = () => { if (draw) G.tick(dt / 2); G.tick(draw ? dt / 2 : dt); }; /* always sixty steps a second, thirty pictures */ if (!draw) { f(); return; } return new Promise((r) => requestAnimationFrame(() => { f(); requestAnimationFrame(r); })); }, i, dt, PLAN, draw);
if (mode === 'walls') { // runs against walls, furniture, steps and people from 150 places: node tools/motion.mjs walls <build> <out.json>
  const g = await open(b, s.url, { q: 'low', st: 'SCHOOL_ENTERED' }); await sleep(1500); await hold(g);
  const r = await g.evaluate(() => { const G = window.game, l = []; let k = 5; const R = () => ((k = (k * 16807) % 2147483647) / 2147483647); G.stage.scene.render = () => {}; G.following = false; let inside = 0, fell = 0;
    for (let i = 0; i < 150; i++) { let x, y, n = 0; do { x = R() * 70 - 35; y = R() * 62 - 4; } while (!G.nav.free(x, y) && ++n < 400); const a = R() * 6.283; G.put(G.player.who, x, y, a); G.chase.yaw = a; G.chase.idle = 0; let moved = 0; for (let t = 0; t < 180; t++) { G.input.x = 0; G.input.y = 1; G.input.run = i % 2 === 0; G.chase.idle = 0; const b4 = G.player.who.position.clone(); G.player.update(1 / 60, G.input, a); moved += Math.hypot(G.player.who.position.x - b4.x, G.player.who.position.z - b4.z); } const p = G.player.who.position, e = [p.x, -p.z];
      if (p.y < -1) fell++; let near = false; for (let dx = -.5; dx <= .5 && !near; dx += .125) for (let dy = -.5; dy <= .5; dy += .125) if (G.nav.free(e[0] + dx, e[1] + dy)) { near = true; break; } if (!near && Math.abs(e[0]) < 36 && e[1] > -6 && e[1] < 60) inside++; l.push([x, y, a, p.x, p.y, p.z, moved].map((v) => +v.toFixed(4))); }
    return { inside, fell, ends: l }; });
  (await import('node:fs')).writeFileSync(out, JSON.stringify(r)); console.log('150 runs: ended inside something', r.inside, '| fell out of the world', r.fell, '| stopped early by an obstacle', r.ends.filter((e, i) => e[6] < (i % 2 ? 4 : 10) * .9).length);
} else if (mode === 'rates') {
  const got = {};
  for (const hz of [60, 30, 120, 45, 24]) {
    const g = await open(b, s.url, { q: 'low', st: 'SCHOOL_ENTERED' }); await sleep(1500); await hold(g);
    got[hz] = await g.evaluate(async (hz, PLAN) => { const G = window.game, dt = 1 / hz, l = []; G.stage.scene.render = () => {}; for (let i = 0; i <= 20 * hz; i++) { const t = i * dt, p = PLAN.find((v) => t >= v[0] - 1e-6 && t < v[1] - 1e-6) ?? [0, 0, 0, 0, 0, 0]; G.input.x = p[2]; G.input.y = p[3]; G.input.run = !!p[4]; if (p[5]) G.input.dx += p[5] * dt; if (Math.abs(t * 2 - Math.round(t * 2)) < 1e-6) { const w = G.player.who, c = G.stage.cam; l.push([t, w.position.x, w.position.z, G.chase.yaw, c.position.x, c.position.y, c.position.z, w.tracks[0]?.t ?? 0, ...G.mates.flatMap((m) => [m.position.x, m.position.z])]); } G.tick(dt); } return l; }, hz, PLAN);
    await g.close();
  }
  let walked = 0; { const A = got[60]; for (let i = 1; i < A.length; i++) walked += Math.hypot(A[i][1] - A[i - 1][1], A[i][2] - A[i - 1][2]); } console.log('distance walked in 20 s at 60 a second:', walked.toFixed(2), 'm');
  for (const hz of [120, 45, 30, 24]) { const all = new Map(got[hz].map((v) => [Math.round(v[0] * 2), v])), A = got[60].filter((v) => all.has(Math.round(v[0] * 2))), B = A.map((v) => all.get(Math.round(v[0] * 2))), n = A.length, worst = (f) => Math.max(...Array.from({ length: n }, (_, i) => f(A[i], B[i]))); let d = 0; for (let i = 1; i < n; i++) d += Math.hypot(B[i][1] - B[i - 1][1], B[i][2] - B[i - 1][2]); console.log(`${hz} a second: distance ${d.toFixed(2)} m, player apart at most ${worst((a, c) => Math.hypot(a[1] - c[1], a[2] - c[2])).toFixed(3)} m, camera ${worst((a, c) => Math.hypot(a[4] - c[4], a[5] - c[5], a[6] - c[6])).toFixed(3)} m, direction ${(worst((a, c) => Math.abs(Math.atan2(Math.sin(a[3] - c[3]), Math.cos(a[3] - c[3])))) * 57.3).toFixed(2)}°, team ${worst((a, c) => Math.max(...[8, 10, 12, 14].map((k) => Math.hypot(a[k] - c[k], a[k + 1] - c[k + 1])))).toFixed(2)} m`); }
} else {
  mkdirSync(out + '/all', { recursive: true }); const g = await open(b, s.url, { q, st: 'SCHOOL_ENTERED' }); await sleep(2500); await hold(g); await g.evaluate(() => document.querySelectorAll('body > *').forEach((e) => { if (e.id !== 'view') e.style.visibility = 'hidden'; }));
  for (let i = 0; i < 600; i++) { await step(g, i, 1 / 30, true); await g.screenshot({ path: `${out}/all/${String(i).padStart(4, '0')}.jpg`, type: 'jpeg', quality: 92 }); if (i % 12 === 0) await g.screenshot({ path: `${out}/${q}_${String(i).padStart(4, '0')}.png` }); }
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', '30', '-i', `${out}/all/%04d.jpg`, '-c:v', 'libx264', '-crf', '17', '-pix_fmt', 'yuv420p', `${out}/film.mp4`]); console.log('film', out, g.problems);
}
await b.close(); s.close();

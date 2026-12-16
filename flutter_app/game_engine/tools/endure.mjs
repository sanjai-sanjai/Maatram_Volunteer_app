// Long continuous play: does the speed hold and does anything pile up? For development only.
// node tools/endure.mjs <build> [minutes] [quality] [out.json]
// The player runs all over the campus while people talk, panels open and close, the game is paused, sent to the background and brought back. Every minute: speed, memory, pictures on the graphics card, shaders, listeners, sounds, physics bodies, people, loops, and every pause over 0.1 s as [length, the game's own work in it] in ms.
import { writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, minutes = '45', q = 'medium', out] = process.argv.slice(2), s = await serve(dir), b = await browser(), g = await open(b, s.url, { q, st: 'SCHOOL_ENTERED' }), c = await g.createCDPSession(); await c.send('Performance.enable');
const power = () => { try { return execFileSync('powershell', ['-NoProfile', '-Command', '(Get-CimInstance Win32_Battery).BatteryStatus']).toString().trim(); } catch { return '?'; } };
await sleep(5000);
await g.evaluate(() => {
  const G = window.game, S = G.sound, sc = G.stage.scene, W = (window.__e = { gaps: [], n: { said: 0, panels: 0, pauses: 0, away: 0, laps: 0 }, playing: 0, raf: 0, ctx: 0 });
  const st = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...a) { W.playing++; this.addEventListener('ended', () => { W.playing--; }); return st.apply(this, a); };
  const C = window.AudioContext; window.AudioContext = class extends C { constructor(...a) { super(...a); W.ctx++; } };
  const raf = window.requestAnimationFrame; window.requestAnimationFrame = function (f) { W.raf++; return raf.call(window, f); };
  const tick = G.tick; let last = 0, work = 0; W.long = []; G.tick = function (dt) { const t = performance.now(); if (last && !G.paused && !W.skip && !W.off) { W.gaps.push(t - last); if (t - last > 100) W.long.push([Math.round(t - last), Math.round(work)]); } last = t; W.skip = G.paused || W.off; tick.call(G, dt); work = performance.now() - t; };
  const spots = [[0, 10], [0, 25], [-8, 47.4], [16, 47.5], [5, 20], [-5, 30], [0, 4], [10, 47.5], [-20, 20], [24, 30]]; let k = 0, t = 0;
  setInterval(() => { if (G.paused || G.cinema || !G.player) return; const me = [G.player.who.position.x, -G.player.who.position.z], to = spots[k % spots.length], p = G.nav.path(me, to); if (Math.hypot(me[0] - to[0], me[1] - to[1]) < 1.2 || ++t > 150 || !p.length) { k++; W.n.laps = k / spots.length; t = 0; return; } const n = p.find((v) => Math.hypot(v[0] - me[0], v[1] - me[1]) > .7) ?? to, turn = Math.atan2(n[0] - me[0], -(n[1] - me[1])) - G.chase.yaw; G.input.run = k % 4 !== 0; G.input.x = -Math.sin(turn); G.input.y = Math.cos(turn); }, 200);
  const ids = Object.keys(G.lines).filter((i) => !i.includes('~') && ['leader', 'member1', 'member2', 'member3', 'player'].includes(G.lines[i].who)); let i = 0, busy = false; S.start();
  setInterval(() => { if (busy || G.paused || G.speaker || G.cinema) return; busy = true; W.n.said++; G.say(ids[i++ % ids.length]).finally(() => { busy = false; }); }, 4000);
  const close = () => document.querySelector('.sheet [data-x]')?.click(), hud = G.hud.on; let v = 0;
  setInterval(() => { if (G.paused || document.hidden) return; W.n.panels++; [hud.map, hud.bag, hud.list, hud.gear][v++ % 4](); setTimeout(close, 1200); }, 23000);
  setInterval(() => { if (G.paused) return; W.n.pauses++; hud.pause(); setTimeout(close, 1500); }, 41000);
  let away = false; Object.defineProperty(document, 'hidden', { configurable: true, get: () => away });
  setInterval(() => { if (G.paused) return; W.n.away++; away = true; document.dispatchEvent(new Event('visibilitychange')); setTimeout(() => { away = false; document.dispatchEvent(new Event('visibilitychange')); setTimeout(close, 900); }, 2500); }, 97000);
});
const rows = [], t0 = Date.now();
for (let m = 1; m <= +minutes; m++) {
  await sleep(Math.max(0, t0 + m * 60000 - Date.now())); const pow = power(); await g.evaluate(() => { window.__e.off = true; }); for (let i = 0; i < 2; i++) await c.send('HeapProfiler.collectGarbage'); const { metrics } = await c.send('Performance.getMetrics'), M = Object.fromEntries(metrics.map((x) => [x.name, x.value]));
  const r = await g.evaluate(async () => {
    const G = window.game, W = window.__e, l = W.gaps.splice(0).sort((a, b) => a - b), at = (p) => +(l[Math.min(l.length - 1, Math.floor(l.length * p))] ?? 0).toFixed(1), w = l.slice(-Math.max(1, Math.floor(l.length / 100))), n0 = W.raf; await new Promise((o) => setTimeout(o, 1000)); const mb = (v) => +(v / 1048576).toFixed(1), ph = G.stage.scene.getPhysicsEngine().getPhysicsPlugin(); W.off = false;
    return { sound: G.sound.ctx?.state, soundLoops: [...G.sound.loops.values()].map((v) => v.name).join('+'), speaking: G.sound.speaking, frames: l.length, fps: +(1000 * l.length / l.reduce((a, b) => a + b, 0)).toFixed(1), low1: +(1000 * w.length / w.reduce((a, b) => a + b, 0)).toFixed(1), p50: at(.5), p95: at(.95), p99: at(.99), worst: +(l.at(-1) ?? 0).toFixed(1), long: W.long.splice(0), raf: W.raf - n0, loops: G.stage.engine._activeRenderLoops.length, tex: mb(__gl.tex), buf: mb(__gl.buf), rb: mb(__gl.rb), programs: __gl.programs, links: __gl.links.length, meshes: G.stage.scene.meshes.length, materials: G.stage.scene.materials.length, textures: G.stage.scene.textures.length, people: G.people.size, bodies: ph._bodies.size, shapes: ph._shapes.size, sounds: W.playing, unpacked: G.sound.buf.size, ctx: W.ctx, sheets: document.querySelectorAll('.sheet').length, timers: G.timers.length + G.checks.length, did: { ...W.n, laps: +W.n.laps.toFixed(1) } };
  });
  const row = { min: m, at: new Date().toTimeString().slice(0, 8), power: pow, heap: +(M.JSHeapUsedSize / 1048576).toFixed(1), nodes: M.Nodes, listeners: M.JSEventListeners, ...r }; rows.push(row); console.log(JSON.stringify(row)); if (out) writeFileSync(out, JSON.stringify({ q, rows, problems: g.problems }, null, 1));
}
console.log(g.problems.length ? 'PROBLEMS ' + g.problems.join(' | ') : 'no errors'); await b.close(); s.close();

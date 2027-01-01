// Do the lips move with the voice? Speaks lines in the running game and compares how far the speaker's mouth is open,
// frame by frame, with what lips.json says for that moment of the sound. For development only.
//   node tools/lipcheck.mjs <build>        (e.g. ../assets/game; OLD=1 measures the mouth moved by loudness alone, as before lips.json)
import { browser, open, serve, sleep } from './lab.mjs';
const s = await serve(process.argv[2] ?? '../assets/game'), b = await browser(), g = await open(b, s.url, { q: 'low', st: 'SCHOOL_ENTERED', watch: false }); await sleep(2000);
const r = await g.evaluate(async (old) => {
  const G = window.game, S = G.sound, w = (m) => new Promise((o) => setTimeout(o, m)); S.start(); await w(800); G.onFar = null;
  const lips = JSON.parse(new TextDecoder().decode(G.pack.bytes('lips.json'))); if (old) S.lipCodes = {}; // OLD=1: how the mouth moved by loudness alone
  // how far open each of Rhubarb's shapes is, and the same measured on the face
  const OPEN = { X: 0, A: 0, B: .3, C: .75, D: 1, E: .6, F: .45, G: .15, H: .55 };
  const face = (p) => { const m = p.morphs, v = (n) => m[n]?.[0]?.influence ?? 0; return Math.min(1, v('aa') + v('E') * .6 + v('I') * .3 + v('O') * .6 + v('U') * .4); };
  const want = (code, t) => { let o = 0; for (const [, sh, at] of code.matchAll(/([A-HX])(\d+)/g)) { if (+at / 100 > t) break; o = OPEN[sh]; } return o; };
  const ids = Object.keys(G.lines).filter((i) => !i.includes('~') && (G.line(i).line.who === 'player' || G.cast[G.line(i).line.who]) && lips[G.voiceKey(G.line(i).key, G.line(i).line.who)]).slice(0, 14);
  const out = [];
  for (const id of ids) {
    const key = G.voiceKey(G.line(id).key, G.line(id).line.who), frames = []; let on = true;
    const done = G.say(id, { cam: false }).then(() => { on = false; });
    const tick = () => { const sp = S.speech; if (sp && G.speaker) frames.push([S.ctx.currentTime - sp.at, face(G.speaker), G.speaker.synced ? 1 : 0]); if (on) requestAnimationFrame(tick); };
    requestAnimationFrame(tick); await done; await w(300);
    // best fitting shift between the face and the sound (positive: the face comes later)
    const exp = (k) => frames.map(([t]) => want(lips[key].c, t - k / 1000)), corr = (a, c) => { const n = a.length, ma = a.reduce((x, y) => x + y, 0) / n, mc = c.reduce((x, y) => x + y, 0) / n; let sab = 0, sa = 0, sc = 0; for (let i = 0; i < n; i++) { sab += (a[i] - ma) * (c[i] - mc); sa += (a[i] - ma) ** 2; sc += (c[i] - mc) ** 2; } return sab / Math.sqrt(sa * sc || 1); };
    const f = frames.map((x) => x[1]); let best = [-1, 0]; for (let k = -150; k <= 150; k += 10) { const c = corr(f, exp(k)); if (c > best[0]) best = [c, k]; }
    out.push({ id: key, frames: frames.length, synced: frames.filter((x) => x[2]).length / Math.max(1, frames.length), corr: +best[0].toFixed(2), at0: +corr(f, exp(0)).toFixed(2), lag: best[1] });
  }
  return { out, latency: [S.ctx.baseLatency, S.ctx.outputLatency] };
}, !!process.env.OLD);
for (const l of r.out) console.log(`${l.id.padEnd(14)} ${String(l.frames).padStart(4)} frames, lip sync on ${(l.synced * 100).toFixed(0)}%, fit ${l.at0} (best ${l.corr} at ${l.lag} ms)`);
const lags = r.out.map((l) => l.lag).sort((a, c) => a - c), fits = r.out.map((l) => l.corr).sort((a, c) => a - c);
console.log(`${r.out.length} lines: median fit ${fits[fits.length >> 1]}, face later than the sound by a median ${lags[lags.length >> 1]} ms (sound card latency ${r.latency.map((x) => Math.round((x ?? 0) * 1000)).join('+')} ms)`, g.problems.join('|'));
await b.close(); s.close();

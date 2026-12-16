// Lines that run into each other, as when the player reaches the next person while the narrator still speaks. For development only. node tools/overlap.mjs <build>
import { browser, open, serve, sleep } from './lab.mjs';
const s = await serve(process.argv[2]), b = await browser(), g = await open(b, s.url, { q: 'low', st: 'SCHOOL_ENTERED', watch: false }); await sleep(2000);
const r = await g.evaluate(async () => {
  const G = window.game, S = G.sound, w = (m) => new Promise((o) => setTimeout(o, m)); S.start(); await w(800); G.onFar = null; let playing = 0, most = 0; const st = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...a) { if (this.buffer?.duration > .8 && !this.loop) { playing++; most = Math.max(most, playing); this.addEventListener('ended', () => playing--); } return st.apply(this, a); };
  const ids = Object.keys(G.lines).filter((i) => !i.includes('~')); let hang = 0, cut = 0, n = 0; const R = []; let k = 3; const rnd = () => ((k = (k * 16807) % 2147483647) / 2147483647);
  for (let i = 0; i < 24; i++) {
    const a = ids[(i * 7) % ids.length], c = ids[(i * 7 + 3) % ids.length]; let da = false, dc = false; void G.say(a, { cam: false }).then(() => { da = true; }); await w([0, 5, 20, 60, 200, 900][i % 6]); const t = performance.now(); void G.say(c, { cam: false }).then(() => { dc = performance.now() - t; }); const len = (await S.buf.get(`voice/${G.voiceKey(G.line(c).key, G.line(c).line.who)}.m4a`))?.duration ?? 0;
    await w(len * 1000 + 1500); n++; if (!da || !dc) hang++; if (dc && dc < len * 1000 * .8) cut++; R.push([a, c]); void rnd;
  }
  return { pairs: n, hang, cut, most };
});
console.log(`${r.pairs} pairs of overlapping lines: never ended ${r.hang}, newer line cut off ${r.cut}, voices at the same time ${r.most}`, g.problems.join('|')); await b.close(); s.close();

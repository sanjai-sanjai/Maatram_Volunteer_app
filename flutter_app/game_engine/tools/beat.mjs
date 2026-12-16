// Are late pictures caused by the game or by the computer? An empty page and any number of builds take turns; counts late frames and how many come on a one second beat. For development only.
// node tools/beat.mjs <rounds> <seconds> <build> [build…]
import { browser, open, serve, sleep } from './lab.mjs';
const [rounds, sec, ...dirs] = process.argv.slice(2), sum = {};
const watch = (sec) => new Promise((ok) => { const g = [], a = performance.now(); let last = a; const f = () => { const t = performance.now(); g.push([t - a, t - last]); last = t; t - a < sec * 1000 ? requestAnimationFrame(f) : ok(g.slice(2)); }; requestAnimationFrame(f); });
const tell = (n, g) => { const m = g.map((x) => x[1]).sort((a, b) => a - b), late = g.filter((x) => x[1] > 1.4 * m[m.length >> 1]), o = (sum[n] ??= { s: 0, late: 0, sq: 0 }); o.s += g.at(-1)[0] / 1000; o.late += late.length; console.log(n.padEnd(8), 'median', m[m.length >> 1].toFixed(1), 'late', late.length, '|', late.slice(0, 14).map((x) => (x[0] / 1000).toFixed(2) + ':' + x[1].toFixed(0)).join(' ')); };
for (let r = 0; r < +rounds; r++) for (const i of r % 2 ? [...dirs.keys(), -1].reverse() : [-1, ...dirs.keys()]) {
  const b = await browser();
  if (i < 0) { const g = await b.newPage(); await g.setViewport({ width: 844, height: 390, deviceScaleFactor: 2 }); await g.goto('about:blank'); await sleep(3000); tell('empty', await g.evaluate(watch, +sec)); }
  else { const s = await serve(dirs[i]), g = await open(b, s.url, { q: process.env.Q ?? 'medium', st: 'PRESENTATION_COMPLETED', watch: false }); await sleep(5000); tell(dirs[i].split(/[\\/]/).pop(), await g.evaluate(watch, +sec)); s.close(); }
  await b.close(); await sleep(3000);
}
for (const [n, o] of Object.entries(sum)) console.log(n, (o.late / o.s * 60).toFixed(1), 'late frames a minute');

// Long play, pausing again and again, and entering and leaving: does memory come back? For development only.
// node tools/soak.mjs <build folder> [minutes] [entries]
import { execFileSync } from 'node:child_process';
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, minutes = '5', entries = '5'] = process.argv.slice(2), s = await serve(dir), bad = [];
const all = (b) => { // memory of this browser and everything it started, in MB
  const rows = JSON.parse(execFileSync('powershell', ['-NoProfile', '-Command', "Get-CimInstance Win32_Process -Filter \"Name='chrome.exe'\" | Select-Object ProcessId,ParentProcessId,PrivatePageCount | ConvertTo-Json -Compress"], { maxBuffer: 1e8 }).toString());
  const mine = new Set([b.process().pid]); for (let i = 0; i < 4; i++) for (const r of rows) if (mine.has(r.ParentProcessId)) mine.add(r.ProcessId); return Math.round(rows.filter((r) => mine.has(r.ProcessId)).reduce((a, r) => a + r.PrivatePageCount, 0) / 1048576);
};
const look = async (g, c) => { await c.send('HeapProfiler.collectGarbage'); const { metrics } = await c.send('Performance.getMetrics'), m = Object.fromEntries(metrics.map((x) => [x.name, x.value])); return { heap: +(m.JSHeapUsedSize / 1048576).toFixed(1), nodes: m.Nodes, listeners: m.JSEventListeners, ...(await g.evaluate(() => ({ tex: +(window.__gl.tex / 1048576).toFixed(1), buf: +(window.__gl.buf / 1048576).toFixed(1), programs: window.__gl.programs, meshes: window.game.stage.scene.meshes.length, links: window.__gl.links.length }))) }; };
{
  const b = await browser(), g = await open(b, s.url, { q: 'medium', st: 'SCHOOL_ENTERED' }), c = await g.createCDPSession(); await c.send('Performance.enable'); g.on('pageerror', (e) => bad.push(String(e))); await sleep(4000);
  await g.evaluate(() => { const G = window.game, spots = [[0, 10], [0, 25], [-8, 47.4], [16, 47.5], [5, 20], [-5, 30], [0, 4], [10, 47.5]]; let k = 0, t = 0; window.__walk = setInterval(() => { if (G.paused || !G.player) return; const me = [G.player.who.position.x, -G.player.who.position.z], to = spots[k % spots.length]; const p = G.nav.path(me, to); if (Math.hypot(me[0] - to[0], me[1] - to[1]) < 1.2 || ++t > 120 || !p.length) { k++; t = 0; return; } const n = p.find((v) => Math.hypot(v[0] - me[0], v[1] - me[1]) > .7) ?? to, turn = Math.atan2(n[0] - me[0], -(n[1] - me[1])) - G.chase.yaw; G.input.run = true; G.input.x = -Math.sin(turn); G.input.y = Math.cos(turn); window.__went = (window.__went ?? 0) + 1; }, 200); });
  console.log('start ', JSON.stringify(await look(g, c)), all(b), 'MB in all');
  for (let i = 1; i <= +minutes; i++) { await sleep(60000); console.log(`${i} min `, JSON.stringify(await look(g, c)), all(b), 'MB in all', await g.evaluate(() => [window.game.player.who.position.x, -window.game.player.who.position.z].map((v) => +v.toFixed(0)).join())); }
  await g.evaluate(() => { clearInterval(window.__walk); window.game.input.x = window.game.input.y = 0; window.game.input.run = false; }); await sleep(1500); const a = await look(g, c);
  const drawn = await g.evaluate(async () => { const G = window.game, w = (ms) => new Promise((r) => setTimeout(r, ms)); for (let i = 0; i < 100; i++) { G.pause(true); await w(30); G.pause(false); await w(30); } G.pause(true); await w(700); const d = window.__gl.draws; await w(2000); const n = window.__gl.draws - d; G.pause(false); await w(500); return n; });
  console.log('100 pauses: before', JSON.stringify(a), 'after', JSON.stringify(await look(g, c)), '| draw calls in 2 s of pause:', drawn); await b.close();
}
{
  const b = await browser(), g = await b.newPage(); await g.setViewport({ width: 844, height: 390, deviceScaleFactor: 2 }); await g.goto(s.url + 'packs/school_visit/manifest.json'); g.on('pageerror', (e) => bad.push(String(e)));
  await g.evaluate(() => { document.body.innerHTML = '<iframe style="border:0;position:fixed;inset:0;width:100%;height:100%"></iframe>'; localStorage.setItem('mq.settings', JSON.stringify({ quality: 'medium', auto: false })); window.addEventListener('message', (e) => { const m = JSON.parse(e.data); if (m.type === 'ready') e.source.postMessage(JSON.stringify({ to: 'maatram-game', type: 'profile', profile: { name: 'Test', key: 'guest', signedIn: false } }), location.origin); }); });
  console.log('empty page', all(b), 'MB in all');
  for (let i = 1; i <= +entries; i++) { const t = Date.now(); await g.evaluate((u) => { document.querySelector('iframe').src = u; }, s.url + 'index.html?game=school_visit&local=1'); for (;;) { await sleep(150); const f = g.frames()[1]; if (f && (await f.$('.menu [data-go]').catch(() => null))) break; } const ms = Date.now() - t; await sleep(1500); const inside = all(b); await g.evaluate(() => { document.querySelector('iframe').src = 'about:blank'; }); await sleep(5000); console.log(`visit ${i}: ready after ${ms} ms, ${inside} MB inside, ${all(b)} MB after leaving`); }
  await b.close();
}
console.log(bad.length ? 'ERRORS ' + bad.join(' | ') : 'no errors'); s.close();

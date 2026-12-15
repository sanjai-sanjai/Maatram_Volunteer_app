// Measures start time, frame rate and memory in several places. node tools/perf.mjs [W x H] [phone slowdown]
import puppeteer from 'puppeteer-core';
const [size = '844x390', slow = '1'] = process.argv.slice(2), [w, h] = size.split('x').map(Number), sleep = (m) => new Promise((r) => setTimeout(r, m));
const b = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--mute-audio', '--enable-precise-memory-info', ...(process.env.GPU === 'low' ? ['--force-low-power-gpu'] : [])] });
for (const q of (process.env.Q ?? 'low,medium,high,ultra').split(',')) {
  const c = await b.createBrowserContext(), g = await c.newPage(); await g.setViewport({ width: w, height: h, deviceScaleFactor: 2, isMobile: true, hasTouch: true }); if (+slow > 1) await g.emulateCPUThrottling(+slow);
  await g.evaluateOnNewDocument((q) => { localStorage.setItem('mq.settings', JSON.stringify({ quality: q, auto: false })); localStorage.setItem('mq.school_visit.guest', JSON.stringify({ v: 1, game: 'school_visit', state: sessionStorage.st ?? 'SCHOOL_ENTERED', char: 'male', bag: ['pendrive'], permits: [], slide: 0, slides: [], heard: [], answers: {}, intro: 1, done: ['team', 'pendrive'], started: '', updated: '', completed: null, plugged: sessionStorage.st === 'PRESENTATION_COMPLETED' })); }, q);
  for (const st of ['SCHOOL_ENTERED', 'PRESENTATION_COMPLETED']) {
    await g.goto((process.env.URL ?? 'http://127.0.0.1:5199/') + '?game=school_visit&local=1'); await g.evaluate((s) => { sessionStorage.st = s; }, st); const t0 = Date.now(); await g.reload(); await g.waitForSelector('.menu [data-go]', { timeout: 120000 }); const start = Date.now() - t0; await g.click('.menu [data-go]'); await g.waitForFunction(() => window.game?.player && !document.querySelector('.load'), { timeout: 60000 }); await sleep(5000);
    const r = await g.evaluate(() => new Promise((ok) => { const t = []; let l = performance.now(), s = l; const f = (n) => { t.push(n - l); l = n; if (n - s < 6000) requestAnimationFrame(f); else { t.sort((a, b) => a - b); const e = window.game.stage.engine, sc = window.game.stage.scene; ok({ fps: Math.round(1000 / (t.reduce((a, b) => a + b) / t.length)), slow5: Math.round(1000 / t[Math.floor(t.length * .95)]), px: e.getRenderWidth() + 'x' + e.getRenderHeight(), tris: Math.round(sc.getActiveIndices() / 3), meshes: sc.getActiveMeshes().length, heap: Math.round(performance.memory.usedJSHeapSize / 1048576), gpu: e.getGlInfo?.().renderer }); } }; requestAnimationFrame(f); }));
    console.log(q.padEnd(7), st.padEnd(23), 'start', start + ' ms', JSON.stringify(r));
  } await c.close();
}
await b.close();

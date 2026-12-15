// Checks in the built game that dialogue text shows and voice files are fetched and played.
// Like a phone: normal autoplay rules (sound only after a tap), touch screen, finger taps.
// URL=http://localhost:8124/assets/assets/game/index.html node tools/voicecheck.mjs <out folder>
import puppeteer from 'puppeteer-core';
const [out = 'shots'] = process.argv.slice(2), sleep = (m) => new Promise((r) => setTimeout(r, m)); let fail = 0;
const ok = (t, v, x = '') => { if (!v) fail++; console.log(v ? 'ok  ' : 'FAIL', t, x ? '— ' + String(x).slice(0, 160) : ''); };
const b = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--mute-audio'] });
const g = await b.newPage(); await g.setViewport({ width: 844, height: 390, isMobile: true, hasTouch: true, deviceScaleFactor: 2 });
const tap = async (sel) => { const r = await (await g.$(sel)).boundingBox(); await g.touchscreen.tap(r.x + r.width / 2, r.y + r.height / 2); };
const voices = [];
g.on('response', (r) => { if (/\/voice\/.*\.m4a/.test(r.url())) voices.push([r.url().split('/').pop(), r.status()]); });
g.on('pageerror', (e) => { fail++; console.log('PAGE ERROR', String(e).slice(0, 300)); });
await g.evaluateOnNewDocument(() => { window.__played = []; const s = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...a) { if (this.buffer?.duration > 1) window.__played.push(Math.round(this.buffer.duration * 10) / 10); return s.apply(this, a); }; });
await g.goto(process.env.URL + '?game=school_visit&local=1');
await g.evaluate(() => { localStorage.removeItem('mq.school_visit.guest'); localStorage.setItem('mq.settings', JSON.stringify({ quality: 'low', auto: false })); }); await g.reload();
const dl = await g.waitForSelector('.load .btn.gold, .menu [data-go]', { timeout: 90000 }); if (await dl.evaluate((e) => e.matches('.load .btn.gold'))) await tap('.load .btn.gold');
await g.waitForSelector('.menu [data-go]', { timeout: 180000 }); await tap('.menu [data-go]');
await g.waitForSelector('.pick', { timeout: 30000 }); await sleep(1200); await tap('.opt.m'); await sleep(600); await tap('[data-ok]');
const texts = new Set(), subs = new Set();
for (let i = 0; i < 60; i++) { await sleep(500); const t = await g.evaluate(() => [document.querySelector('.talk p')?.textContent ?? '', document.querySelector('.talk small')?.textContent ?? '', !document.querySelector('.talk')?.hidden]); if (t[2] && t[0]) texts.add(t[0]); if (t[1]) subs.add(t[1]); if (i === 12) await g.screenshot({ path: out + '/talk.jpg', type: 'jpeg', quality: 80 }); }
const played = await g.evaluate(() => window.__played), state = await g.evaluate(() => window.game?.sound?.ctx?.state);
ok('sound is running after taps (no autoplay exemption)', state === 'running', state);
ok('dialogue text appears (not "…")', [...texts].some((t) => t !== '…' && t.length > 10), [...texts].slice(0, 3).join(' | '));
ok('English subtitles appear', subs.size > 0, [...subs].slice(0, 2).join(' | '));
ok('voice files are downloaded', voices.length > 0 && voices.every(([, s]) => s === 200 || s === 304), voices.slice(0, 4).map((v) => v.join(' ')).join(', '));
ok('voices are played', played.length > 0, played.join(', ') + ' s');
await b.close(); process.exit(fail ? 1 : 0);

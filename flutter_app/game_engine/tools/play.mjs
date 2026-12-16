// Plays a whole adventure in Chrome with real movement and taps, and takes pictures on the way.
// node tools/play.mjs <out folder> [from state] [until state] [quality] [width x height] [speed]
// CHAR=male plays the other volunteer; WRONG=1 picks a wrong answer first at every question; EVERY=n takes a picture every n steps; MAX=n pictures per state.
import puppeteer from 'puppeteer-core';
const [out = 'shots', from = '', until = 'MISSION_COMPLETED', quality = 'high', size = '1280x640', skip = '1'] = process.argv.slice(2);
const [w, h] = size.split('x').map(Number), sleep = (m) => new Promise((r) => setTimeout(r, m));
const b = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required', '--mute-audio'] });
const g = await b.newPage(); let bad = 0;
g.on('console', (m) => { const t = m.text(); if (/error|warn/.test(m.type()) && !/404|GL Driver|GPU stall|DevTools/.test(t)) { bad++; console.log(m.type().toUpperCase(), t.slice(0, 500)); } }); g.on('pageerror', (e) => { bad++; console.log('PAGE ERROR', String(e?.stack ?? e?.message ?? e).slice(0, 600)); });
await g.setViewport({ width: w, height: h, hasTouch: false });
const url = (process.env.URL ?? 'http://127.0.0.1:5199/') + '?game=school_visit&local=1'; await g.goto(url);
await g.evaluate((q, from) => { localStorage.setItem('mq.settings', JSON.stringify({ quality: q, auto: false })); localStorage.removeItem('mq.school_visit.guest'); if (from) localStorage.setItem('mq.school_visit.guest', JSON.stringify({ v: 1, game: 'school_visit', state: from, char: globalThis.localStorage.getItem('test.char') ?? 'female', bag: [], permits: [], slide: 0, slides: [...Array(10).keys()], heard: [...Array(10).keys()], answers: ['STUDENT_QA_COMPLETED','PENDRIVE_RECOLLECTED','SCHOOL_VISIT_COMPLETED','SCHOOL_EXITED','IMPACT_CINEMATIC_COMPLETED','MISSION_COMPLETED'].includes(from) ? { q1: { tries: 1 }, q2: { tries: 1 }, q3: { tries: 2 }, q4: { tries: 1 }, q5: { tries: 1 } } : {}, intro: 1, done: ['team', 'pendrive', 'headmaster', 'teacher', 'slides', 'questions', 'visit'].slice(0, 5), started: '', updated: '', completed: null })); }, quality, from);
await g.reload(); let n = 0; const shot = async (k) => { await g.screenshot({ path: `${out}/${String(n++).padStart(3, '0')}_${k}.jpg`, type: 'jpeg', quality: 80 }); };
await g.waitForSelector('.menu [data-go]', { timeout: 90000 }); await sleep(1800); if (process.env.WRONG) await g.evaluate(() => { window.__wrong = true; }); await shot('menu'); const t0 = Date.now();
await g.click('.menu [data-go]');
if (!from) { await g.waitForSelector('.pick', { timeout: 30000 }); await sleep(1500); await shot('pick'); await g.click(process.env.CHAR === 'male' ? '.opt.m' : '.opt.f'); await sleep(900); await shot('pick_f'); await g.click('[data-ok]'); }
let state = '', since = Date.now(), every = 0, spot = ''; const seen = {};
for (;;) {
  await sleep(90);
  const s = await g.evaluate((skip) => {
    const G = window.game; if (!G?.quest) return null; const $ = (q) => document.querySelector(q), P = G.player, out = { state: G.quest.state, cinema: G.cinema, ask: !!$('.ask'), talk: $('.talk p')?.textContent?.slice(0, 40) ?? '', pos: P ? [P.who.position.x, P.who.position.y, -P.who.position.z].map((v) => +v.toFixed(2)) : null, goal: G.goal ? +Math.hypot(G.goal.x - P.who.position.x, G.goal.y + P.who.position.z).toFixed(1) : null, fps: +G.stage.fps.toFixed(0), win: !!$('.win') };
    if (skip === '1' && $('.talk [data-n]') && G.sound) { window.__t = (window.__t ?? 0) + 1; if (window.__t % 4 === 0) $('.talk [data-n]').click(); }
    const a = $('.ask button:not(.tried)'); if (a) { window.__a = (window.__a ?? 0) + 1; if (window.__a % 7 === 0) { const all = [...document.querySelectorAll('.ask button')]; const want = window.__wrong && !window.__did?.[all[0].textContent] ? all[1] ?? all[0] : a; (window.__did ??= {})[all[0].textContent] = 1; want.click(); } }
    const item = [...document.querySelectorAll('.sheet button.gold')][0]; if (item) { window.__i = (window.__i ?? 0) + 1; if (window.__i % 9 === 0) item.click(); }
    const nx = $('.deck [data-d=next]'); if (nx && nx.style.animation) nx.click();
    if (G.input) { G.input.x = G.input.y = 0; G.input.run = false; if (G.goal && !G.cinema && P) { const act = $('[data-k=act]'); if (act && !act.hidden) act.click(); else { const q = G.path, me = [P.who.position.x, -P.who.position.z]; let t = q.find((v, i) => i && Math.hypot(v[0] - me[0], v[1] - me[1]) > .45) ?? [G.goal.x, G.goal.y]; const a = Math.atan2(t[0] - me[0], -(t[1] - me[1])) - G.chase.yaw; G.input.x = -Math.sin(a); G.input.y = Math.cos(a); G.input.run = G.goal && Math.hypot(t[0] - me[0], t[1] - me[1]) > 2; } } }
    return out;
  }, skip);
  if (!s) continue; every++;
  if (s.state !== state) { console.log(((Date.now() - t0) / 1000).toFixed(0) + 's', s.state, JSON.stringify(s.pos), 'fps', s.fps); state = s.state; since = Date.now(); seen[state] = 0; }
  const k = s.ask ? 'ask' : s.talk ? 'talk' : s.cinema ? 'cine' : 'walk'; if (k + s.talk !== spot || every % (+process.env.EVERY || 45) === 0) { spot = k + s.talk; if (seen[state] < (+process.env.MAX || 26)) { seen[state]++; await shot(`${state.toLowerCase().slice(0, 22)}_${k}`); } }
  if (s.win || state === until) { await sleep(2500); await shot('end'); break; }
  if (Date.now() - since > 300000) { console.log('STUCK in', state, JSON.stringify(s)); await shot('stuck'); bad++; break; }
}
console.log(bad ? `${bad} problem(s)` : 'no problems', 'in', ((Date.now() - t0) / 1000).toFixed(0) + 's'); await b.close(); process.exit(bad ? 1 : 0);

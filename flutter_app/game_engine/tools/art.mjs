// Photographs scenes of the game for slides, faces and the dashboard cards. node tools/art.mjs <out folder> [names…]
import puppeteer from 'puppeteer-core';
const [out, ...only] = process.argv.slice(2), sleep = (m) => new Promise((r) => setTimeout(r, m));
const S = {
  face_male: [512, 512, `A('player_m',4,30,0); cam(3.75,29.1,1.66, 4,30,1.6,.5)`], face_female: [512, 512, `A('player_f',4,30,0); cam(3.75,29.1,1.57, 4,30,1.51,.5)`],
  s01: [900, 900, `const g=A('girl1',6,24,-.5); g.lookAt=at(3,15,4.0); cam(5.1,21.9,1.2, 5.95,24,1.42,.56)`],
  s02: [1320, 1120, `A('leader',-.3,-6.4,.1); A('member1',.75,-6.1,-.1); A('member2',-1.25,-6.0,.25); A('member3',1.65,-5.8,-.3); cam(-.9,-10.6,1.35, .2,-5,1.42,.62)`],
  s03: [1420, 330, `['girl1','boy1','girl2','boy3'].forEach((k,i)=>A(k,-2.6+i*1.25,13.4-(i%2)*.9,N+.5,'walk')); cam(2.6,8.2,1.45, -1.0,14.5,1.3,.31)`],
  s04: [1320, 1120, `const a=A('member2',5.3,24.2,1.15,'talk'), g=A('girl1',6.3,24.25,-1.2); a.lookAt=g.eyes; g.lookAt=a.eyes; cam(5.7,21.3,1.5, 5.8,24.2,1.22,.6)`],
  s05: [1320, 1120, `['boy1','girl1','girl3'].forEach((k,i)=>A(k,-.82+i*.58,26-(i==1?.45:0),-.15+i*.12)); cam(-.4,22.6,1.42, -.24,26,1.32,.5)`],
  s06: [1320, 1120, `const g=A('grad',-119.9,91.2,N,'walk'); cam(-121.3,87.9,1.7, -119.5,96,2.3,.62)`],
  s09: [1320, 1120, `const a=A('member1',-121,86,.75,'talk'),b=A('grad',-120.0,85.8,-1.0),c=A('boy2',-120.45,86.9,-.1); b.lookAt=c.lookAt=a.eyes; a.lookAt=b.eyes; cam(-119.6,82.8,1.55, -120.5,86.4,1.32,.56)`],
  s10: [900, 900, `const g=A('girl1',6,24,-.35,'cheer'); g.lookAt=at(4,12,3.0); cam(5.3,21.2,1.1, 6,24,1.42,.64)`],
  card1: [900, 1200, `const p=A('player_f',-.25,-7.3,.18); const a=A('girl1',-1.35,-5.9,.35), b=A('boy1',.95,-5.9,-.25), c=A('member1',1.75,-5.2,-.35); cam(-.55,-11.4,1.12, .1,-4,1.95,.78)`],
  card2: [900, 1200, `const a=A('member2',101.95,102.75,1.0,'present'), m=A('mother',102.6,103.55,-.35), g=A('girl1',103.2,102.95,-1.0); m.lookAt=g.lookAt=a.eyes; a.lookAt=m.eyes; cam(102.75,100.1,1.5, 102.55,103.2,1.2,.78)`],
  card3: [900, 1200, `plate('INTERVIEW PANEL'); hide('hm'); hide('teacher'); const a=A('hm',-11.95,54.55,.15), b=A('teacher',-11.35,54.45,-.1), g=A('boy1',-13.15,52.65,N+.45,'talk'); a.lookAt=b.lookAt=g.eyes; g.lookAt=a.eyes; door(1); cam(-12.7,49.6,1.75, -12.3,53.6,1.2,.74)`],
  card4: [900, 1200, `palm(-14.6,26.4,.19); const a=A('player_m',-15.3,26.45,1.1), b=A('girl2',-13.95,26.5,-1.1), c=A('leader',-14.55,27.45,0,'clap'); a.lookAt=b.lookAt=c.lookAt=at(-14.6,26.4,.9); cam(-14.35,22.5,1.3, -14.6,27,1.2,.72)`],
  card5: [900, 1200, `hide('teacher'); const a=A('member3',16.75,52.35,1.0,'talk'), g=A('girl3',17.6,53.05,-2.1); a.lookAt=g.eyes; g.lookAt=a.eyes; screen(9); cam(18.75,49.85,1.95, 17.0,53.0,1.72,.76)`],
  card6: [900, 1200, `const K=['grad','boy2','member1','girl2','boy1','player_f','member2','girl1','leader','boy3','player_m','girl3']; K.forEach((k,i)=>{const r=Math.floor(i/4),c=i%4; const p=A(k,-121.6+c*.95+(r%2)*.45,87+r*1.05,(1.5-c)*-.12,['cheer','clap','wave','clap'][(i+r)%4]); p.lookAt=at(-120,82,1.7)}); cam(-120.2,82.2,1.95, -120.1,90.5,2.75,.86)`],
};
const b = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--mute-audio'] }), g = await b.newPage(); g.on('pageerror', (e) => console.log('ERR', String(e?.message ?? e)));
await g.setViewport({ width: 900, height: 900 }); const u = (process.env.URL ?? 'http://127.0.0.1:5199/') + '?game=school_visit&local=1'; await g.goto(u); await g.evaluate(() => { localStorage.clear(); localStorage.setItem('mq.settings', JSON.stringify({ quality: 'ultra', auto: false })); }); await g.reload(); await g.waitForSelector('.menu [data-go]', { timeout: 90000 });
await g.evaluate(() => { const G = window.game, V = G.stage.cam.position.constructor; document.getElementById('ui').style.display = 'none'; G.frames.clear(); Object.assign(window, { N: Math.PI, at: (x, y, z) => new V(x, z, -y), extra: [], undo: [] });
  window.cam = (a, b, c, d, e, f, fov) => { const k = G.stage.cam; k.fov = fov; k.position.copyFrom(at(a, b, c)); k.setTarget(at(d, e, f)); };
  window.hide = (n) => { const p = G.cast[n]; G.yearShow.add(p); p.show(false); undo.push(() => { G.yearShow.delete(p); p.show(true); }); }; window.plate = (t) => { G.campus.sign('hmname', (_, g, w, h) => { g.fillStyle = '#c9a24a'; g.fillRect(0, 0, w, h); g.fillStyle = '#2a1600'; g.font = `700 ${h * .46}px Pop`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(t, w / 2, h * .54, w * .9); }); }; window.door = (v) => G.campus.setHmDoor(v); window.screen2 = 0; window.setSlide = (i) => G.showSlide(i);
  window.hideSeats = (x, y, r) => { for (const p of G.class) if (Math.hypot(p.position.x - x, -p.position.z - y) < r) { G.yearShow.add(p); p.show(false); undo.push(() => G.yearShow.delete(p)); } };
  window.palm = (x, y, k) => { for (const { mesh } of G.campus.props.filter((q) => /^palm/.test(q.key))) { const old = mesh._thinInstanceDataStorage.matrixData, n = new Float32Array(old); n.set([k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, x, 0, -y, 1], 0); mesh.thinInstanceSetBuffer('matrix', n, 16, true); mesh.alwaysSelectAsActiveMesh = true; undo.push(() => mesh.thinInstanceSetBuffer('matrix', old, 16, true)); } };
  G.mates.forEach((m) => { m.show(false); G.yearShow.add(m); }); });
for (const [k, [w, h, code]] of Object.entries(S)) {
  if (only.length && !only.includes(k)) continue;
  await g.setViewport({ width: w, height: h }); await sleep(400);
  await g.evaluate(async (code) => { const G = window.game; extra.splice(0).forEach((p) => G.remove(p)); undo.splice(0).forEach((f) => f()); G.walkers.forEach((p) => p.show(false)); const kinds = [...code.matchAll(/'([a-z]+_?[a-z]*\d?)'/g)].map((m) => m[1]); for (const q of kinds) { try { await G.box(q); } catch { /* not a person */ } }
    const jobs = []; const A = (kind, x, y, yaw, play) => { const stub = { }; let real = null; const pr = G.spawn(kind, x, y, yaw).then((p) => { real = p; p.position.y = Math.max(0, x < -90 ? .03 : x > 90 ? 0 : G.nav.height(x, y)); extra.push(p); p.face = 'smile'; G.yearShow.add(p); if (play === 'walk') p.play('walk'); else if (play) void p.once(play, 30); for (const f of late) f(); }); jobs.push(pr); const late = []; return new Proxy(stub, { get: (_, n) => n === 'eyes' ? at(x, y, 1.5) : real?.[n], set: (_, n, v) => { late.push(() => { real[n] = v; }); if (real) real[n] = v; return true; } }); };
    const screen = (i) => G.showSlide(i); new Function('A', 'screen', code)(A, screen); await Promise.all(jobs); extra.forEach((p) => { p.blink = 99; }); }, code);
  await sleep(1900); await g.screenshot({ path: `${out}/${k}.png` }); console.log(k);
}
await b.close();

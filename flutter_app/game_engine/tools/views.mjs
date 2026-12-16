// Repeatable pictures of a finished build, to compare versions pixel by pixel. For development only.
// node tools/views.mjs <build folder> <out folder> [medium,high]
import { mkdirSync } from 'node:fs';
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, out, qs = 'medium,high'] = process.argv.slice(2); mkdirSync(out, { recursive: true });
// plan coordinates: eye (east, north, up), target, field of view
const V = {
  gate: [[0, -13, 1.9], [0, 10, 2.2], .86], gate_back: [[0, 6, 2], [0, -14, 2], .86], yard: [[-6, 14, 1.8], [4, 46, 2.6], .86], yard_high: [[-30, 2, 14], [6, 44, 1], .9], yard_left: [[6, 20, 1.7], [-30, 34, 1.5], .86], yard_right: [[-4, 24, 1.7], [31, 34, 1.5], .86],
  corridor: [[-20, 47.4, 1.95], [10, 47.4, 1.7], .86], corridor2: [[28, 47.4, 1.95], [-6, 47.6, 1.6], .86], door: [[-11, 46.2, 1.9], [-11.2, 50, 1.5], .8], boards: [[4, 45.6, 1.9], [0, 49, 1.8], .8],
  hm: [[-8.6, 49.6, 2], [-12.6, 53.5, 1.3], .86], hm2: [[-13.8, 53.6, 2], [-9, 49.6, 1.2], .86], class: [[15.5, 49.8, 2.2], [22, 54, 1.3], .9], class2: [[25.5, 54.4, 2.2], [17, 50, 1.3], .9], screen: [[21, 52, 1.9], [14, 52, 1.9], .86], faces: [[17.2, 52, 1.75], [20.5, 52.6, 1.3], .55],
  building: [[18, -2, 5], [-4, 48, 4], .8], roof: [[-34, 60, 12], [4, 44, 3], .9], home: [[100, -2, 2], [104, 3, 1.4], .9], college: [[-104, -6, 2], [-112, 14, 3], .9], leader: 'leader', member1: 'member1', member2: 'member2', member3: 'member3', hmface: 'hm', teacher: 'teacher', player: 'player', playerback: 'player-',
};
const only = process.env.ONLY?.split(',');
for (const q of qs.split(',')) {
  const s = await serve(dir), b = await browser(), g = await open(b, s.url, { q, st: 'PRESENTATION_COMPLETED' }); await sleep(3000);
  const bad = await g.evaluate(() => {
    const G = window.game; G.stage.engine.stopRenderLoop(); G.frames.clear(); G.onFrame = null; G.walks.clear(); document.querySelectorAll('body > *').forEach((e) => { if (e.id !== 'view') e.style.visibility = 'hidden'; });
    const seen = {}, all = [...G.people].map((p) => { const n = Object.keys(G.cast).find((k) => G.cast[k] === p); return { p, n: n ?? p.kind }; }); G.views = all; G.eyes = 0;
    const spots = [[-5, 20], [9, 24], [-18, 14], [24, 40], [-9, 44.5], [12, 30]]; let w = 0;
    for (const x of all) {
      const i = (seen[x.p.kind] = (seen[x.p.kind] ?? -1) + 1), p = x.p; p.variant = (i * .37 + .11) % 1; { const h = p.pos[0].y ? Math.abs(p.pos[0].y) : .9; p.hipScale = h / (p.clip('idle').hip || h); } p.tracks.length = 0; p.lookAt = null; p.wantYaw = null; p.look[0] = p.look[1] = 0; p.mouth = 0; p.face = i % 2 ? 'smile' : 'neutral'; p.blink = 3; p.vis = 0; p.rate = 1;
      if (G.walkers.indexOf(p) >= 0 && !p.seated) { const [a, b] = spots[w++ % spots.length]; G.put(p, a, b, i); p.play(i % 2 ? 'walk' : 'idle'); } else p.play(p.seated ? 'sit' : 'idle');
      for (const t of p.tracks) { t.t = (i * .61 + .3) % t.clip.sec; t.w = 1; t.speed = 1; } for (const l of Object.values(p.morphs)) for (const m of l) m.influence = 0;
    }
    for (const { p } of all) { p.yaw = Math.round(p.yaw * 10) / 10; p.position.set(Math.round(p.position.x * 50) / 50, Math.round(p.position.y * 50) / 50, Math.round(p.position.z * 50) / 50); } // people may still be turning
    ['leader', 'member1', 'member2', 'member3'].forEach((k, i) => G.put(G.cast[k], -3 + i * 1.1, 22 + (i % 2) * .6, Math.PI)); G.put(G.player.who, 0, 19, Math.PI); G.campus.setHmDoor(.6); G.campus.hmDoorBody ??= null;
    return all.length;
  });
  for (const [name, v] of Object.entries(V)) {
    if (only && !only.includes(name)) continue;
    const ok = await g.evaluate((v) => {
      const G = window.game, c = G.stage.cam, s = G.stage, at = (p) => { const o = c.position.clone(); o.set(p[0], p[2], -p[1]); return o; };
      for (const { p } of G.views) p.show(true);
      if (typeof v === 'string') { const k = v.replace('-', ''), p = k === 'player' ? G.player.who : G.cast[k]; if (!p) return 'no ' + k; p.pose(0, 1); const h = p.head(), a = p.yaw + (v.endsWith('-') ? Math.PI : .35), far = v.endsWith('-') ? 2.4 : 1.15; c.position.set(h.x + Math.sin(a) * far, h.y + .03, h.z + Math.cos(a) * far); c.setTarget(h.add(c.position.clone().set(0, v.endsWith('-') ? -.5 : -.12, 0))); c.fov = .6; }
      else { c.position.copyFrom(at(v[0])); c.setTarget(at(v[1])); c.fov = v[2]; }
      G.campus.time = 3.2; s.auto = false;
      for (let i = 0; i < 3; i++) { // three still pictures: light on people has settled and every list is up to date
        const planes = s.frustum(); for (const { p } of G.views) { p.locate?.(planes); p.seen = true; p.tick = 0; p.skip = 0; p.light[0] = p.light[1] = -1; p.root.rotation.y = p.yaw; p.settle?.(); p.pose(0, 1); p.relight(1); }
        G.campus.update(0, c.position, s.shadow, planes);
        if (s.shadow) { const d = c.getTarget().subtract(c.position).normalize(), f = c.position.add(d.scale(4)); f.y = 0; const l = G.views.map(({ p }) => ({ p, d: p.position.subtract(f).length() })).filter((x) => x.d < 12).sort((a, b) => a.d - b.d).slice(0, 14); s.castFrom(f, l.flatMap((x) => x.p.casters ?? x.p.meshes)); }
        s.scene.render();
      }
      return '';
    }, v);
    if (ok) console.log(name, ok);
    await g.evaluate(() => new Promise((r) => { const G = window.game; requestAnimationFrame(() => { G.stage.scene.render(); requestAnimationFrame(r); }); }));
    await g.screenshot({ path: `${out}/${q}_${name}.png` });
  }
  console.log(q, bad, 'people', g.problems.slice(0, 3)); await b.close(); s.close();
}

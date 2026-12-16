// Changing the quality during play must give the same picture as starting with it. For development only. node tools/switch.mjs <build> <out>
import { mkdirSync } from 'node:fs';
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, out] = process.argv.slice(2); mkdirSync(out + '/fresh', { recursive: true }); mkdirSync(out + '/changed', { recursive: true });
const still = (g) => g.evaluate(() => { const G = window.game; G.stage.engine.stopRenderLoop(); G.stage.auto = false; document.querySelectorAll('body > *').forEach((e) => { if (e.id !== 'view') e.style.visibility = 'hidden'; }); const c = G.stage.cam; G.campus.time = 3.2; for (const p of G.people) p.show(false); c.position.set(-6, 1.8, -14); c.setTarget(c.position.clone().set(4, 2.6, -46)); });
const shot = async (g, p) => { await g.evaluate(async () => { const G = window.game; for (let i = 0; i < 8; i++) { G.campus.update(0, G.stage.cam.position, G.stage.shadow, G.stage.frustum()); G.stage.scene.render(); await new Promise((r) => setTimeout(r, 60)); } await new Promise((r) => requestAnimationFrame(() => { G.stage.scene.render(); requestAnimationFrame(r); })); }); await g.screenshot({ path: p }); };
const s = await serve(dir), b = await browser(), qs = ['low', 'medium', 'high', 'ultra'];
for (const q of qs) { const g = await open(b, s.url, { q }); await sleep(1500); await still(g); await shot(g, `${out}/fresh/${q}.png`); if (q !== 'ultra') { await g.close(); continue; }
  for (const n of ['high', 'low', 'ultra', 'medium', 'high', 'low', 'medium', 'ultra', 'high']) { await g.evaluate((n) => { const G = window.game; G.stage.set(n, G.campus); }, n); await shot(g, `${out}/changed/${n}.png`); }
  const t = []; for (let i = 0; i < 12; i++) { for (const n of qs) { await g.evaluate((n) => { const G = window.game; G.stage.set(n, G.campus); for (let k = 0; k < 3; k++) G.stage.scene.render(); }, n); await sleep(80); } t.push(await g.evaluate(() => [+(__gl.tex / 1048576).toFixed(0), +(__gl.rb / 1048576).toFixed(0), __gl.programs].join('/'))); }
  console.log('textures/buffers/shaders after each round of changes:', t.join(' ')); console.log(g.problems.join('|') || 'no errors'); }
await b.close(); s.close();

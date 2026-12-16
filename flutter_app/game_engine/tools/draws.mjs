// Who causes the draw calls: node tools/draws.mjs <build folder> <quality>
import { browser, open, serve, sleep } from './lab.mjs';
const [dir, q = 'medium'] = process.argv.slice(2);
for (const st of ['SCHOOL_ENTERED', 'PRESENTATION_COMPLETED']) {
  const s = await serve(dir), b = await browser(), g = await open(b, s.url, { q, st }); await sleep(4000);
  console.log(st, JSON.stringify(await g.evaluate(async () => {
    const G = window.game, sc = G.stage.scene, P = new Map([...G.people].flatMap((p) => p.meshes.map((m) => [m, p]))), out = {}, n = {}; let frames = 0, pass = 'main';
    const kind = (m) => P.has(m) ? 'person:' + (m.material?.name ?? '').replace(/_.*/, '') : m.hasThinInstances ? 'prop' : /sign_/.test(m.material?.name ?? '') ? 'sign' : /^(bldg|room|ground|home|college)\./.test(m.material?.name ?? '') ? 'building:' + m.material.name.split('.')[0] : 'other:' + m.name;
    const map = G.stage.shadow?.getShadowMap(); map?.onBeforeRenderObservable.add(() => { pass = 'shadow'; }); map?.onAfterRenderObservable.add(() => { pass = 'main'; });
    const proto = Object.getPrototypeOf(sc.meshes.find((m) => m.getTotalVertices())), draw = proto._draw; const old = {}; for (const m of sc.meshes) { const o = m._draw; m._draw = function (...a) { const k = pass + ' ' + kind(this.skeleton ? this : this); n[k] = (n[k] ?? 0) + 1; return o.apply(this, a); }; old[m.uniqueId] = 1; }
    const f0 = sc.getFrameId(); for (let i = 0; i < 60; i++) { G.chase.yaw += .1; await new Promise((r) => requestAnimationFrame(r)); } frames = sc.getFrameId() - f0; for (const [k, v] of Object.entries(n)) out[k] = +(v / 60).toFixed(1);
    const mats = {}; for (const p of G.people) mats[p.kind] ??= p.meshes.map((m) => `${m.material.name}:${Math.round(m.getTotalIndices() / 3)}${m.material.needAlphaBlending() ? 'B' : m.material.needAlphaTesting() ? 'T' : ''}${m.material.albedoTexture ? '#' + m.material.albedoTexture.getSize().width : ''}${m.morphTargetManager ? '*' : ''}${m.material.backFaceCulling ? '' : '2'}`).join(' ');
    return { frames, per: Object.entries(out).sort((a, b) => b[1] - a[1]), sum: +(Object.values(out).reduce((a, b) => a + b, 0)).toFixed(0), mats };
  }), null, 1)); await b.close(); s.close();
}

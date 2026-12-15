import { Pack } from '../src/core/pack'; import { Stage } from '../src/core/stage'; import { Campus, at, type CampusData } from '../src/core/campus'; import { Motion, Person } from '../src/core/people'; import { LoadAssetContainerAsync, Vector3 } from '../src/core/babylon';
const w = window as any;
(async () => {
  const t0 = performance.now(), pack = new Pack('/packs/school_visit/'); await pack.open(); await pack.prepare(() => {}); const t1 = performance.now();
  const st = new Stage(document.querySelector('canvas')!); await st.init();
  const c = new Campus(st.scene, pack.json<CampusData>('world/campus.json'), pack); await c.load((id, g, W, H) => { g.fillStyle = '#1c3b4a'; g.fillRect(0, 0, W, H); g.fillStyle = '#fff'; g.font = `${H * .4}px sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(id, W / 2, H / 2, W); });
  st.light(c); st.set((new URLSearchParams(location.search).get('q') as any) ?? 'high', c);
  const mo = new Motion(pack.bytes('people/motion.bin')), ppl: Person[] = [];
  const names = ['player_m', 'player_f', 'leader', 'member1', 'member2', 'member3', 'hm', 'teacher', 'boy1', 'boy2', 'boy3', 'girl1', 'girl2', 'girl3'];
  for (const [i, n] of names.entries()) { const b = await LoadAssetContainerAsync(pack.url(`people/${n}.glb`), st.scene, { pluginExtension: '.glb' }); const p = new Person(n, b, mo, st.scene, c); p.position.copyFrom(at(-2.6 + (i % 7) * .85, 5 + Math.floor(i / 7) * 1.4)); p.play(i > 6 ? 'idle' : ['walk', 'talk', 'listen', 'present', 'idle', 'clap', 'run'][i]); ppl.push(p); }
  w.s = { st, c, ppl, at, V: Vector3 }; w.times = [t1 - t0, performance.now() - t1];
  w.cam = (p: number[], l: number[], f = .86) => { st.cam.position = at(p[0], p[1], p[2]); st.cam.fov = f; st.cam.setTarget(at(l[0], l[1], l[2])); };
  w.cam([0, -8, 1.9], [0, 20, 2.6]); st.engine.runRenderLoop(() => { const dt = st.engine.getDeltaTime() / 1000; for (const p of ppl) p.update(dt, st.cam.position); st.castFrom(at(0, 6), ppl.flatMap((p) => p.meshes)); c.update(dt, st.cam.position, st.shadow); st.scene.render(); st.tick(dt); w.n = (w.n ?? 0) + 1; });
})().catch((e) => { console.error('LOOK', e.stack ?? e); w.err = String(e.stack ?? e); });

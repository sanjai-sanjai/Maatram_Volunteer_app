import { Color3, CreateBox, CreateDisc, CreateTorus, DynamicTexture, Mesh, PBRMaterial, Scene, StandardMaterial, Texture, TransformNode, Vector3 } from '../../core/babylon';

/** The presentation pendrive: black and gold body, cap loop and steel plug, at real size (6 cm). */
export function pendrive(scene: Scene) {
  const root = new TransformNode('pendrive', scene), m = (n: string, c: string, metal: number, rough: number) => { const x = new PBRMaterial(n, scene); x.albedoColor = Color3.FromHexString(c).toLinearSpace(); x.metallic = metal; x.roughness = rough; x.sideOrientation = 0; x.environmentIntensity = 1.2; return x; };
  const black = m('pd1', '#1b1a1c', .1, .35), gold = m('pd2', '#f0b52e', .9, .28), steel = m('pd3', '#c9ccd2', 1, .22), dark = m('pd4', '#26282c', .2, .6);
  const b = (w: number, h: number, d: number, x: number, y: number, mt: PBRMaterial) => { const k = CreateBox('pd', { width: w, height: h, depth: d }, scene); k.position.set(x, y, 0); k.material = mt; k.parent = root; k.isPickable = false; return k; };
  b(.036, .0085, .0185, 0, 0, black); b(.0055, .0095, .0195, .0155, 0, gold); b(.0035, .0095, .0195, -.0165, 0, gold); b(.0135, .0048, .0122, .025, 0, steel); b(.004, .0052, .0026, .027, 0, dark).position.z = .0028; b(.004, .0052, .0026, .027, 0, dark).position.z = -.0028;
  const t = new DynamicTexture('pdl', { width: 256, height: 128 }, scene, true), g = t.getContext() as unknown as CanvasRenderingContext2D; g.fillStyle = '#1b1a1c'; g.fillRect(0, 0, 256, 128); g.fillStyle = '#ffd667'; g.font = '700 44px Pop'; g.textAlign = 'center'; g.fillText('MAATRAM', 128, 60); g.fillStyle = '#fff'; g.font = '500 22px Pop'; g.fillText('PRESENTATION', 128, 96); t.update(false);
  const lab = CreateBox('pdl', { width: .024, height: .0002, depth: .0145 }, scene), lm = m('pd5', '#ffffff', 0, .4); lm.albedoTexture = t; lab.material = lm; lab.position.set(-.0005, .0044, 0); lab.parent = root; lab.isPickable = false;
  const ring = CreateTorus('pdr', { diameter: .011, thickness: .0022, tessellation: 24 }, scene); ring.position.set(-.023, 0, 0); ring.material = steel; ring.parent = root; ring.isPickable = false;
  root.setEnabled(false); return root;
}

/** Soft clouds that drift past during the descent. */
export function clouds(scene: Scene, n = 26) {
  const t = new DynamicTexture('cloud', 256, scene, true), g = t.getContext() as unknown as CanvasRenderingContext2D; let s = 9; const R = () => ((s = (s * 16807) % 2147483647) / 2147483647);
  for (let i = 0; i < 46; i++) { const x = 128 + (R() - .5) * 130, y = 138 + (R() - .5) * 62, r = 18 + R() * 34, l = g.createRadialGradient(x, y, 0, x, y, r); l.addColorStop(0, 'rgba(255,255,255,.26)'); l.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = l; g.fillRect(0, 0, 256, 256); }
  t.hasAlpha = true; t.update(false);
  const m = new StandardMaterial('cloud', scene); m.diffuseTexture = t; m.opacityTexture = t; m.emissiveColor = new Color3(.93, .95, 1); m.disableLighting = true; m.disableDepthWrite = true; m.backFaceCulling = false;
  const root = new TransformNode('clouds', scene);
  for (let i = 0; i < n; i++) { const d = CreateDisc('cl', { radius: 9 + R() * 12, tessellation: 4 }, scene); d.billboardMode = Mesh.BILLBOARDMODE_ALL; d.material = m; const a = R() * 6.283, r = 10 + R() * 46; d.position.set(Math.cos(a) * r, 34 + R() * 62, Math.sin(a) * r + 14); d.parent = root; d.isPickable = false; d.applyFog = false; }
  return { root, dispose: () => { root.dispose(false, false); m.dispose(); t.dispose(); } };
}

/** A short puff of dust on the ground. */
export function dust(scene: Scene, at: Vector3) {
  const t = new DynamicTexture('dust', 128, scene, true), g = t.getContext() as unknown as CanvasRenderingContext2D, l = g.createRadialGradient(64, 64, 4, 64, 64, 62); l.addColorStop(0, 'rgba(214,180,134,.55)'); l.addColorStop(1, 'rgba(214,180,134,0)'); g.fillStyle = l; g.fillRect(0, 0, 128, 128); t.hasAlpha = true; t.update(false);
  const m = new StandardMaterial('dust', scene); m.diffuseTexture = m.opacityTexture = t; m.emissiveColor = new Color3(.8, .68, .5); m.disableLighting = true; m.disableDepthWrite = true; m.backFaceCulling = false;
  const puffs = Array.from({ length: 12 }, (_, i) => { const d = CreateDisc('du', { radius: .5, tessellation: 16 }, scene); d.billboardMode = Mesh.BILLBOARDMODE_ALL; d.material = m; d.isPickable = false; const a = (i / 12) * 6.283; return { d, x: Math.cos(a), z: Math.sin(a) }; });
  let age = 0; return (dt: number) => { age += dt; const k = age / 1.3; for (const p of puffs) { p.d.position.set(at.x + p.x * (.25 + k * 1.3), at.y + .12 + k * .28, at.z + p.z * (.25 + k * 1.3)); p.d.scaling.setAll(.5 + k * 1.4); } m.alpha = Math.max(0, 1 - k); if (k >= 1) { for (const p of puffs) p.d.dispose(); m.dispose(); t.dispose(); return false; } return true; };
}

/** Gold ring under the chosen character. */
export function halo(scene: Scene) {
  const r = CreateTorus('halo', { diameter: 1.05, thickness: .035, tessellation: 64 }, scene), m = new StandardMaterial('halo', scene); m.emissiveColor = new Color3(1.6, 1.1, .3); m.disableLighting = true; r.material = m; r.isPickable = false; return r;
}

/** A printed sheet: the application, the letter. */
export function paper(scene: Scene, title: string, lines: string[]) {
  const t = new DynamicTexture('paper', { width: 512, height: 720 }, scene, true, Texture.TRILINEAR_SAMPLINGMODE), g = t.getContext() as unknown as CanvasRenderingContext2D; g.fillStyle = '#fffdf6'; g.fillRect(0, 0, 512, 720); g.fillStyle = '#c5830e'; g.fillRect(0, 0, 512, 16); g.fillStyle = '#2b1a08'; g.font = '700 40px Pop'; g.textAlign = 'center'; g.fillText(title, 256, 92, 460); g.textAlign = 'left'; g.font = '500 24px Pop'; lines.forEach((l, i) => g.fillText(l, 46, 168 + i * 48, 420)); g.fillStyle = 'rgba(40,40,50,.25)'; for (let i = 0; i < 6; i++) g.fillRect(46, 200 + lines.length * 48 + i * 34, i % 3 === 2 ? 250 : 420, 10); t.update(false);
  const p = CreateBox('paper', { width: .15, height: .21, depth: .001 }, scene), m = new PBRMaterial('paper', scene); m.albedoTexture = t; m.metallic = 0; m.roughness = .9; m.sideOrientation = 0; m.backFaceCulling = false; p.material = m; p.isPickable = false; return p;
}

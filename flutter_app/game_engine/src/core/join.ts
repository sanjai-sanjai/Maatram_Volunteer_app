import { Mesh, StandardMaterial, VertexBuffer, type AbstractMesh, type AssetContainer, type Scene } from './babylon';

/** Puts the triangles of several meshes into one, so they reach the graphics card in a single call. [part] adds a number to every corner: the one [mark] gives to its source. */
export function join(name: string, list: Mesh[], kinds: string[], scene: Scene, part?: string, mark: number[] = []) {
  const out = new Mesh(name, scene), index: number[] = [], bufs = kinds.map(() => [] as Float32Array[]), parts: number[] = [];
  const sizes = kinds.map((k) => list.reduce((s, m) => s || (m.getVertexBuffer(k)?.getSize() ?? 0), 0)); let base = 0;
  list.forEach((m, j) => {
    const n = m.getTotalVertices(); for (const i of m.getIndices()!) index.push(i + base);
    kinds.forEach((k, c) => bufs[c].push(new Float32Array(m.getVerticesData(k, true) ?? new Float32Array(n * sizes[c]))));
    if (part) for (let i = 0; i < n; i++) parts.push(mark[j] ?? j); base += n;
  });
  const flat = (l: Float32Array[]) => { const r = new Float32Array(l.reduce((a, b) => a + b.length, 0)); let o = 0; for (const b of l) { r.set(b, o); o += b.length; } return r; };
  kinds.forEach((k, c) => { if (sizes[c]) out.setVerticesData(k, flat(bufs[c]), false, sizes[c]); });
  if (part) out.setVerticesData(part, new Float32Array(parts), false, 1);
  out.setIndices(base > 65535 ? new Uint32Array(index) : new Uint16Array(index), base);
  out.sideOrientation = list[0].sideOrientation; return out; // which side is the front, as in the model file
}

const SKIN = [VertexBuffer.PositionKind, VertexBuffer.MatricesIndicesKind, VertexBuffer.MatricesWeightsKind];
const FULL = [VertexBuffer.PositionKind, VertexBuffer.NormalKind, VertexBuffer.UVKind, VertexBuffer.MatricesIndicesKind, VertexBuffer.MatricesWeightsKind];
export const CASTER = 'caster';

/**
 * Prepares one kind of person, once, before copies are made of it:
 * parts with the same material become one, and one plain body is added that only throws the shadow (instead of every part again).
 */
export function tidyPerson(box: AssetContainer, scene: Scene) {
  const parts = box.meshes.filter((m): m is Mesh => m instanceof Mesh && m.getTotalVertices() > 0), same = new Map<string, Mesh[]>();
  for (const m of parts) if (!m.morphTargetManager && m.skeleton && !m.getVertexBuffer(VertexBuffer.ColorKind)) { const k = `${m.material?.uniqueId}/${m.skeleton.uniqueId}`; same.set(k, [...(same.get(k) ?? []), m]); }
  const swap = (from: Mesh, to: Mesh) => { to.skeleton = from.skeleton; to.numBoneInfluencers = from.numBoneInfluencers; to.parent = from.parent; scene.removeMesh(to); box.meshes.push(to); };
  for (const l of same.values()) {
    if (l.length < 2) continue;
    const one = join(l[0].name, l, FULL, scene); one.material = l[0].material; swap(l[0], one);
    for (const m of l) { box.meshes.splice(box.meshes.indexOf(m), 1); m.dispose(true, false); }
  }
  const solid = box.meshes.filter((m): m is Mesh => m instanceof Mesh && m.getTotalVertices() > 0 && !!m.skeleton && !/^(hair|logo)/.test(m.material?.name ?? ''));
  if (solid.length) swap(solid[0], join(CASTER, solid, SKIN, scene));
}

const plain = new WeakMap<Scene, StandardMaterial>();
/** Turns a person's plain body into something only the shadow map sees. */
export function shadowOnly(m: AbstractMesh, scene: Scene) {
  let mat = plain.get(scene); if (!mat) { mat = new StandardMaterial(CASTER, scene); mat.backFaceCulling = false; plain.set(scene, mat); }
  m.material = mat; m.isReady = () => true; // its own material is never drawn
  scene.removeMesh(m);
}

import { AssetContainer, Matrix, Mesh, PBRMaterial, Quaternion, Scene, TransformNode, Vector3, Color3, type AbstractMesh, type Plane } from './babylon';
import type { MorphTargetManager } from '@babylonjs/core/Morph/morphTargetManager';
import type { Campus } from './campus';

interface Clip { at: number; n: number; sec: number; hip: number; speed?: number }

/** Every body motion, sampled at 15 fps as 16-bit quaternions (see tools/blender/anims.py). */
export class Motion {
  bones: string[];
  clips: Record<string, Clip>;
  data: Int16Array;
  constructor(buf: ArrayBuffer) {
    const len = new DataView(buf).getUint32(0, true);
    const head = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 4, len)));
    this.bones = head.bones;
    this.clips = head.clips;
    this.data = new Int16Array(buf.slice(4 + len));
  }
}

const qa = new Quaternion(), qb = new Quaternion(), qr = new Quaternion(), tr = new Vector3(), one = Vector3.One();
// Blender's Z-up world to glTF's Y-up world, applied to the root joint only.
const UP = new Quaternion(-Math.SQRT1_2, 0, 0, Math.SQRT1_2);
const wrap = (a: number) => Math.atan2(Math.sin(a), Math.cos(a));
/** How often someone outside the picture is still refreshed, so they are right when the camera turns to them. */
const AWAY = .12;

/** Own face movements for one person, with the face shapes themselves shared on the graphics card by everyone of the same kind. */
function face(src: MorphTargetManager) {
  const a = src as unknown as Record<string, any>, n = src.numTargets;
  if (src.isUsingTextureForTargets && !a._targetStoreTexture) src.synchronize();
  const copy = src.clone(), b = copy as unknown as Record<string, any>;
  // One shader for every expression: without this each new mix of movements compiles another one in the middle of the game.
  copy.numMaxInfluencers = n;
  if (a._targetStoreTexture) {
    for (const k of ['_targetStoreTexture', '_textureVertexStride', '_textureWidth', '_textureHeight', '_vertexCount', '_supportsPositions', '_supportsNormals', '_supportsTangents', '_supportsUVs', '_supportsUV2s', '_supportsColors']) b[k] = a[k];
    b._mustSynchronize = false;
  }
  return copy;
}
export const turn = (a: number, b: number, t: number) => a + wrap(b - a) * Math.min(1, t);

interface Track { clip: Clip; t: number; speed: number; loop: boolean; w: number; len: number; done?: () => void }

/** What a person's hand, body and face are doing. Names map to `m_…` / `f_…` clips. */
export const ACT: Record<string, string[]> = {
  idle: ['idle_breathe_01', 'idle_neutral_01', 'idle_neutral_03'],
  look: ['idle_look_around_01'], wait: ['idle_waiting_01'],
  walk: ['walk_neutral'], run: ['run_neutral'],
  talk: ['gestic_talk_neutral_01'], talk2: ['gestic_talk_neutral_02', 'gestic_talk_relaxed_01'],
  listen: ['gestic_listen_neutral_01'], nod: ['gestic_listen_accept_01'], nod2: ['gestic_listen_accept_02'],
  present: ['gestic_presentation_left_01'], point: ['gestic_presentation_right_01'],
  think: ['gestic_thoughtful_01'], knock: ['knock_door'], open: ['try_door_inwards'],
  clap: ['claphands_01', 'claphands_02'], wave: ['wave_01'], give: ['documents_take'], cheer: ['cheer_01'], work: ['work_table'],
  invite: ['invite_sit'], crouch: ['crouch_idle'],
  sit: ['sit_table_breathe_01', 'sit_table_idle_neutral_01', 'sit_table_idle_neutral_02'],
  'sit.talk': ['sit_table_gestic_thoughtful'], 'sit.look': ['sit_table_idle_look_around'], 'sit.relax': ['sit_table_idle_relaxed_01', 'sit_chair_idle_neutral_01'],
};

export class Person {
  root: TransformNode;
  meshes: AbstractMesh[] = [];
  yaw = 0;
  wantYaw: number | null = null;
  lookAt: Vector3 | null = null;
  /** Where this person's eyes are, also right after being moved. */
  get eyes() { return this.position.add(new Vector3(0, this.seated ? 1.15 : 1.5, 0)); }
  visible = true;
  seated = false;
  /** 0..1 mouth opening right now, driven by the voice. */
  mouth = 0;
  face = 'neutral';
  base = 'idle';
  rate = 1;
  private sex: 'm' | 'f';
  private mats: Float32Array;
  private glob: Matrix[] = [];
  private loc: Matrix = new Matrix();
  private inv: Matrix[] = [];
  private parent: number[] = [];
  private pos: Vector3[] = [];
  private map: number[] = [];
  private scale: Matrix;
  private hipScale = 1;
  private tracks: Track[] = [];
  private cur: Float32Array;
  private look = [0, 0];
  private morphs: Record<string, { influence: number }[]> = {};
  private blink = Math.random() * 4;
  private textures: { update(d: Float32Array): void }[] = [];
  private pbr: PBRMaterial[] = [];
  private light = [1, 1];
  private skip = 0;
  private headBone: number;
  private low: boolean[];
  private variant = Math.random();
  private seen = true;
  private faces: MorphTargetManager[] = [];

  constructor(readonly kind: string, box: AssetContainer, private motion: Motion, scene: Scene, private campus: Campus | null) {
    this.sex = /^(player_f|member2|member3|teacher|girl)/.test(kind) ? 'f' : 'm';
    const inst = box.instantiateModelsToScene((n) => n, true, { doNotInstantiate: true });
    this.root = new TransformNode(kind, scene);
    const sk = inst.skeletons[0];
    const n = sk.bones.length;
    this.mats = new Float32Array(16 * (n + 1)).map((_, i) => (i % 5 === 0 && i % 16 < 16 && [0, 5, 10, 15].includes(i % 16) ? 1 : 0));
    const arm = sk.bones[0].getTransformNode()!.parent as TransformNode;
    this.scale = Matrix.Compose(arm.scaling, Quaternion.Identity(), Vector3.Zero());
    sk.bones.forEach((b, i) => {
      const node = b.getTransformNode()!;
      this.parent.push(b.getParent() ? sk.bones.indexOf(b.getParent()!) : -1);
      this.pos.push(node.position.clone());
      this.inv.push(b.getAbsoluteInverseBindMatrix().clone());
      this.glob.push(new Matrix());
      this.map.push(motion.bones.indexOf(b.name));
      this.mats[16 * i] ||= 0;
    });
    this.headBone = sk.bones.findIndex((b) => b.name === 'Bip01 Head');
    this.cur = new Float32Array(motion.bones.length * 4 + 3);
    // While seated, gestures move the upper body only.
    this.low = motion.bones.map((b) => /Thigh|Calf|Foot|Toe|Pelvis|^Bip01$|Spine$/.test(b));
    for (const m of inst.rootNodes.flatMap((r) => r.getChildMeshes(false))) {
      if (!m.getTotalVertices()) continue;
      m.parent = this.root;
      m.position.setAll(0);
      m.rotationQuaternion = null;
      m.rotation.setAll(0);
      m.scaling.setAll(1);
      m.alwaysSelectAsActiveMesh = false;
      m.isPickable = false;
      m.receiveShadows = false;
      const mgr = m.morphTargetManager;
      if (mgr) {
        this.faces.push((m.morphTargetManager = face(mgr)));
        for (let i = 0; i < m.morphTargetManager!.numTargets; i++) {
          const t = m.morphTargetManager!.getTarget(i);
          (this.morphs[t.name] ??= []).push(t);
        }
      }
      const mat = m.material as PBRMaterial;
      if (mat) this.tune(m as Mesh, mat);
      this.meshes.push(m);
    }
    // Drive the skinning matrices directly: far cheaper than 42 scene nodes a person.
    sk.useTextureToStoreBoneMatrices = scene.getEngine().getCaps().textureFloat;
    const s = sk as unknown as Record<string, any>;
    sk.prepare(true);
    s._transformMatrices = this.mats;
    s.prepare = () => {};
    s.getTransformMatrices = () => this.mats;
    if (s._transformMatrixTexture) this.textures.push(s._transformMatrixTexture);
    for (const r of inst.rootNodes) r.setEnabled(false);
    const hip = this.pos[0].y ? Math.abs(this.pos[0].y) : 0.9;
    this.hipScale = hip / (this.clip('idle').hip || hip);
    this.play('idle');
    this.pose(0);
  }

  private tune(m: Mesh, src: PBRMaterial) {
    const mat = this.pbr.find((p) => p.name === src.name) ?? (src.clone(src.name) as PBRMaterial);
    if (!this.pbr.includes(mat)) this.pbr.push(mat);
    mat.metallic = mat.name.startsWith('zip') ? 0.8 : 0;
    mat.specularIntensity = 0.5;
    mat.enableSpecularAntiAliasing = true;
    if (mat.name.startsWith('head')) mat.roughness = 0.52;
    if (mat.name.startsWith('logo')) { mat.transparencyMode = PBRMaterial.PBRMATERIAL_ALPHABLEND; mat.zOffset = -2; mat.backFaceCulling = true; }
    if (mat.name.startsWith('hair')) { mat.transparencyMode = PBRMaterial.PBRMATERIAL_ALPHATEST; mat.alphaCutOff = 0.35; mat.backFaceCulling = false; }
    if (/^(strap|dupatta|bagstrap)/.test(mat.name)) { mat.backFaceCulling = false; mat.twoSidedLighting = true; }
    m.material = mat;
  }

  get position() { return this.root.position; }
  get height() { return 1.7 * this.scale.m[5]; }
  get speedOf() { return (c: 'walk' | 'run') => (this.clip(c).speed ?? 1.3) * this.hipScale * this.scale.m[5]; }

  private clip(name: string): Clip {
    const list = ACT[name] ?? ACT.idle;
    const id = list[Math.floor(this.variant * list.length)];
    return this.motion.clips[`${this.sex}_${id}`] ?? this.motion.clips[`${this.sex}_idle_breathe_01`];
  }

  /** Long-running body state: idle, walk, sit, talk… */
  play(name: string, speed = 1) {
    this.base = name;
    const clip = this.clip(name);
    const top = this.tracks.find((t) => t.loop && t.clip === clip);
    if (top) { top.speed = speed; this.tracks.push(this.tracks.splice(this.tracks.indexOf(top), 1)[0]); if (this.tracks.some((t) => !t.loop)) this.tracks.sort((a, b) => +b.loop - +a.loop); return; }
    const t: Track = { clip, t: Math.random() * (clip.speed ? 0 : clip.sec), speed, loop: true, w: this.tracks.length ? 0 : 1, len: clip.sec };
    const at = this.tracks.findIndex((x) => !x.loop);
    at < 0 ? this.tracks.push(t) : this.tracks.splice(at, 0, t);
  }

  /** A single gesture on top of the body state. */
  once(name: string, sec?: number, speed = 1): Promise<void> {
    return new Promise((done) => {
      const clip = this.clip(name);
      for (const t of this.tracks) if (!t.loop) t.len = Math.min(t.len, t.t + 0.3);
      this.tracks.push({ clip, t: 0, speed, loop: false, w: 0, len: Math.min(sec ?? clip.sec, clip.sec), done });
    });
  }

  stopGesture() { for (const t of this.tracks) if (!t.loop) t.len = Math.min(t.len, t.t + 0.35); }

  faceTo(p: Vector3) { this.wantYaw = Math.atan2(p.x - this.position.x, p.z - this.position.z); }

  show(on: boolean) { if (on !== this.visible) { this.visible = on; for (const m of this.meshes) m.setEnabled(on); } }

  /** World position of the mouth/eyes, for cameras and labels. */
  head(out = new Vector3()) {
    const g = this.glob[this.headBone];
    out.set(g.m[12], g.m[13] + 0.08, g.m[14]);
    return Vector3.TransformCoordinatesToRef(out, this.root.computeWorldMatrix(true), out), out;
  }

  hand(side: 'L' | 'R', out = new Vector3()) {
    const i = this.map.indexOf(this.motion.bones.indexOf(`Bip01 ${side} Finger1`));
    const g = this.glob[i];
    out.set(g.m[12], g.m[13], g.m[14]);
    return Vector3.TransformCoordinatesToRef(out, this.root.computeWorldMatrix(true), out), out;
  }

  /** Is any part of this person in the picture? Roomy enough for raised arms and a turning camera. */
  private inView(planes: Plane[]) {
    const p = this.root.position, y = p.y + .95;
    for (const { normal: n, d } of planes) if (n.x * p.x + n.y * y + n.z * p.z + d < -1.45) return false;
    return true;
  }

  /** [near]: people closer than this are always refreshed, because their shadow can be in the picture. */
  update(dt: number, eye: Vector3, planes?: Plane[], near = 2.5) {
    if (!this.visible) return;
    if (this.wantYaw !== null) {
      this.yaw = turn(this.yaw, this.wantYaw, dt * 6);
      if (Math.abs(wrap(this.wantYaw - this.yaw)) < 0.02) this.wantYaw = null;
    }
    this.root.rotation.y = this.yaw;
    const d = Vector3.Distance(eye, this.position);
    // Far people are refreshed less often.
    const every = d > 30 ? 4 : d > 16 ? 2 : 1, seen = !planes || d < near || this.inView(planes), back = seen && !this.seen;
    this.skip += dt; this.seen = seen; this.tick++;
    if (!back && (seen ? this.tick % every : this.skip < AWAY)) return; // coming into the picture: right at once
    this.pose(this.skip, d);
    this.skip = 0;
    if (this.campus && d < 45) this.relight(seen && !back ? Math.min(1, dt * every * 5) : 1);
  }
  private tick = Math.floor(Math.random() * 4);

  private calm = -1;
  /** After a change of light or picture quality the materials are looked at again. */
  thaw() { if (this.calm >= 45) for (const m of this.pbr) m.checkReadyOnlyOnce = false; this.calm = 0; }
  private relight(k: number) {
    const [s, a] = this.campus!.probe(this.position.x, this.position.z);
    const was0 = this.light[0], was1 = this.light[1];
    this.light[0] = Math.abs(s - was0) < .002 ? s : was0 + (s - was0) * k;
    this.light[1] = Math.abs(a - was1) < .002 ? a : was1 + (a - was1) * k;
    if (was0 === this.light[0] && was1 === this.light[1] && this.calm >= 0) {
      if (++this.calm === 45) for (const m of this.pbr) m.checkReadyOnlyOnce = true; // nothing about these materials changes: no more checks in every frame
      return;
    }
    this.thaw();
    // The public setters make the engine check every material of the school again; only these two numbers change.
    for (const m of this.pbr as unknown as { _directIntensity: number; _environmentIntensity: number }[]) {
      m._directIntensity = this.light[0];
      m._environmentIntensity = 0.95 + 0.9 * this.light[1];
    }
  }

  private sample(t: Track, out: Float32Array, w: number, upper = false) {
    const { data } = this.motion, c = t.clip, nb = this.motion.bones.length;
    const f = (t.t / c.sec) * (c.n - 1), i0 = Math.min(c.n - 1, Math.floor(f)), i1 = Math.min(c.n - 1, i0 + 1), k = f - i0;
    const q = c.at / 2, s0 = q + i0 * nb * 4, s1 = q + i1 * nb * 4;
    for (let b = 0; b < nb; b++) {
      if (upper && this.low[b]) continue;
      const o = b * 4;
      const x = data[s0 + o] * (1 - k) + data[s1 + o] * k, y = data[s0 + o + 1] * (1 - k) + data[s1 + o + 1] * k;
      const z = data[s0 + o + 2] * (1 - k) + data[s1 + o + 2] * k, v = data[s0 + o + 3] * (1 - k) + data[s1 + o + 3] * k;
      const n = 1 / Math.sqrt(x * x + y * y + z * z + v * v);
      const dot = w < 1 ? out[o] * x + out[o + 1] * y + out[o + 2] * z + out[o + 3] * v : 1;
      const sg = (dot < 0 ? -w : w) * n, r = 1 - w;
      out[o] = out[o] * r + x * sg; out[o + 1] = out[o + 1] * r + y * sg; out[o + 2] = out[o + 2] * r + z * sg; out[o + 3] = out[o + 3] * r + v * sg;
    }
    if (upper) return;
    const h = q + c.n * nb * 4, o = nb * 4;
    for (let a = 0; a < 3; a++) out[o + a] = out[o + a] * (1 - w) + ((data[h + i0 * 3 + a] * (1 - k) + data[h + i1 * 3 + a] * k) / 10000) * w;
  }

  private pose(dt: number, dist = 0) {
    const tr_ = this.tracks;
    for (const t of tr_) {
      t.t += dt * t.speed * this.rate;
      if (t.loop) { t.w = Math.min(1, t.w + dt * 4.5); t.t %= t.clip.sec; }
      else t.w = Math.min(1, Math.min(t.t / 0.28, Math.max(0, (t.len - t.t) / 0.35)));
    }
    let first = true;
    for (const t of tr_) {
      if (first) { this.sample(t, this.cur, 1); first = false; continue; }
      if (t.w > 0) this.sample(t, this.cur, t.w * t.w * (3 - 2 * t.w), this.seated && !t.loop);
    }
    // Drop what is fully covered or finished.
    const solid = tr_.reduce((a, t, i) => (t.loop && t.w >= 1 ? i : a), 0);
    if (solid > 0) tr_.splice(0, solid);
    for (let i = tr_.length - 1; i >= 0; i--) if (!tr_[i].loop && tr_[i].t >= tr_[i].len) { const d = tr_[i].done; tr_.splice(i, 1); d?.(); }

    // Eyes and head follow whoever matters.
    let hy = 0, hp = 0;
    if (this.lookAt) {
      const dx = this.lookAt.x - this.position.x, dz = this.lookAt.z - this.position.z, dy = this.lookAt.y - this.position.y - (this.seated ? 1.15 : 1.5);
      const a = wrap(Math.atan2(dx, dz) - this.yaw);
      if (Math.abs(a) < 1.9) { hy = Math.max(-1, Math.min(1, a)); hp = Math.max(-0.35, Math.min(0.35, -Math.atan2(dy, Math.hypot(dx, dz)))); }
    }
    this.look[0] += (hy - this.look[0]) * Math.min(1, dt * 5);
    this.look[1] += (hp - this.look[1]) * Math.min(1, dt * 5);

    const nb = this.motion.bones.length, c = this.cur;
    for (let i = 0; i < this.parent.length; i++) {
      const b = this.map[i], p = this.parent[i];
      qa.set(c[b * 4], c[b * 4 + 1], c[b * 4 + 2], c[b * 4 + 3]);
      const l = 1 / Math.sqrt(qa.x * qa.x + qa.y * qa.y + qa.z * qa.z + qa.w * qa.w);
      qa.scaleInPlace(l);
      if (p < 0) {
        UP.multiplyToRef(qa, qb);
        tr.set(c[nb * 4], c[nb * 4 + 2] * this.hipScale, -c[nb * 4 + 1]);
        Matrix.ComposeToRef(one, qb, tr, this.loc);
        this.loc.multiplyToRef(this.scale, this.glob[i]);
        continue;
      }
      if (i === this.headBone || this.parent[this.headBone] === i) {
        // Biped bones point along X: yaw turns about X, pitch about Z.
        Quaternion.RotationYawPitchRollToRef(0, this.look[0] * 0.5, this.look[1] * 0.5, qr);
        qa.multiplyToRef(qr, qb);
        Matrix.ComposeToRef(one, qb, this.pos[i], this.loc);
      } else Matrix.ComposeToRef(one, qa, this.pos[i], this.loc);
      this.loc.multiplyToRef(this.glob[p], this.glob[i]);
    }
    for (let i = 0; i < this.parent.length; i++) this.inv[i].multiplyToArray(this.glob[i], this.mats, i * 16);
    for (const t of this.textures) t.update(this.mats);
    if (dist < 14 && this.seen) this.faceUpdate(dt);
  }

  private set(n: string, v: number, k: number) {
    const l = this.morphs[n]; if (!l) return;
    for (const t of l) { const w = t.influence, d = v - w; if (d) t.influence = d < .002 && d > -.002 ? v : w + d * k; } // settles for good, so a still face costs nothing
  }
  private vis = 0;
  private faceUpdate(dt: number) {
    const k = Math.min(1, dt * 16), m = this.mouth;
    this.vis += dt * (5 + m * 7);
    const p = Math.sin(this.vis) * 0.5 + 0.5, q = Math.sin(this.vis * 1.7 + 1) * 0.5 + 0.5;
    this.set('aa', m * (0.35 + 0.5 * p), k);
    this.set('O', m * 0.55 * q * (1 - p), k);
    this.set('E', m * 0.4 * (1 - q), k);
    this.set('I', m * 0.25 * p * q, k);
    this.set('PP', m > 0.04 && m < 0.2 ? 0.5 : 0, k);
    this.blink -= dt;
    if (this.blink < -0.13) this.blink = 1.8 + Math.random() * 4;
    const b = this.blink < 0 ? 1 : this.face === 'smile' ? .14 : 0;
    this.set('blinkL', b, Math.min(1, dt * 30));
    this.set('blinkR', b, Math.min(1, dt * 30));
    const e = Math.min(1, dt * 4);
    this.set('smile', this.face === 'smile' ? 1 - m * .4 : this.face === 'neutral' ? 0.32 : 0, e);
    this.set('worry', this.face === 'worry' || this.face === 'think' ? 0.7 : this.face === 'smile' ? .22 : .08, e);
    this.set('frown', this.face === 'think' ? 0.35 : 0, e);
  }

  tint(c: Color3) { this.thaw(); for (const m of this.pbr) m.emissiveColor = c; }
  dispose() { for (const f of this.faces) { (f as unknown as { _targetStoreTexture: unknown })._targetStoreTexture = null; f.dispose(); } /* the shapes stay for the others */ for (const m of this.meshes) m.dispose(false, false); for (const p of this.pbr) p.dispose(false, false); this.root.dispose(); }
}

import { AssetContainer, DynamicTexture, Matrix, Mesh, PBRMaterial, Quaternion, Scene, Texture, TransformNode, Vector3, VertexBuffer, Color3, type RawTexture, type AbstractMesh, type Plane } from './babylon';
import type { MorphTargetManager } from '@babylonjs/core/Morph/morphTargetManager';
import type { Campus } from './campus';
import { CASTER, shadowOnly } from './join';
import type { Owned } from './stage';
import { VIS } from './lips';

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

const qa = new Quaternion(), qb = new Quaternion(), qr = new Quaternion();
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
const shades = new WeakMap<AssetContainer, DynamicTexture | null>();
/**
 * Light hardly reaches inside a mouth, but the engine does not know that: the tongue would mirror the blue sky.
 * A small map (one per kind of person) shades the tongue, teeth and gums, the back of the mouth most and the front teeth least.
 * In every head of this cast they lie in the same corner of the picture (u < .2, v > .6), just below and behind the eyes.
 */
function mouthShade(box: AssetContainer, m: Mesh, scene: Scene) {
  if (shades.has(box)) return shades.get(box)!;
  let tex: DynamicTexture | null = null;
  const P = m.getVerticesData(VertexBuffer.PositionKind), U = m.getVerticesData(VertexBuffer.UVKind), I = m.getIndices();
  if (P && U && I) {
    const c = (t: number, k: number, src: ArrayLike<number>, n: number) => (src[I[t] * n + k] + src[I[t + 1] * n + k] + src[I[t + 2] * n + k]) / 3;
    let ey = 0, ez = 0, ne = 0;
    for (let t = 0; t < I.length; t += 3) if (Math.abs(c(t, 0, U, 2) - .26) < .09 && c(t, 1, U, 2) > .86) { ey += c(t, 1, P, 3); ez += c(t, 2, P, 3); ne++; } // the eyeballs
    ey /= ne || 1; ez /= ne || 1;
    const mouth: number[] = [];
    for (let t = 0; t < I.length; t += 3) {
      const x = c(t, 0, P, 3), y = c(t, 1, P, 3) - ey, z = c(t, 2, P, 3) - ez;
      if (ne && c(t, 0, U, 2) < .2 && c(t, 1, U, 2) > .6 && Math.abs(x) < .045 && y > -.1 && y < -.03 && z > -.07 && z < .04) mouth.push(t);
    }
    if (mouth.length > 50) {
      const zs = mouth.map((t) => c(t, 2, P, 3)), lo = Math.min(...zs), hi = Math.max(...zs), S = 128;
      tex = new DynamicTexture('mouth.' + m.name, { width: S, height: S }, scene, false);
      const g = tex.getContext(); g.fillStyle = '#fff'; g.fillRect(0, 0, S, S); g.lineWidth = 1.5; g.lineJoin = 'round';
      mouth.forEach((t, k) => {
        const v = Math.round(255 * (.06 + .76 * ((zs[k] - lo) / (hi - lo || 1)) ** 1.6)), col = `rgb(${v},${v},${v})`;
        g.beginPath(); for (let j = 0; j < 3; j++) { const i = I[t + j]; g.lineTo(U[i * 2] * S, U[i * 2 + 1] * S); } g.closePath();
        g.fillStyle = g.strokeStyle = col; g.fill(); g.stroke(); // the outline closes the gaps between neighbours
      });
      tex.update(false); tex.wrapU = tex.wrapV = Texture.CLAMP_ADDRESSMODE; tex.hasAlpha = false;
    }
  }
  shades.set(box, tex); return tex;
}

/** Sends new bone positions into the place they already have on the graphics card. The engine would ask for a new place every time. */
function bones(t: RawTexture) {
  const i = t.getInternalTexture()!, e = t.getScene()!.getEngine() as unknown as { _gl: WebGL2RenderingContext; _bindTextureDirectly(k: number, t: unknown, f?: boolean): void; _unpackFlipY(v: boolean): void }, gl = e._gl; let first = true;
  return { update(d: Float32Array) {
    if (first) { first = false; t.update(d); return; }
    e._bindTextureDirectly(gl.TEXTURE_2D, i, true); e._unpackFlipY(false);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, i.width, i.height, gl.RGBA, gl.FLOAT, d);
    e._bindTextureDirectly(gl.TEXTURE_2D, null);
  } };
}
/** How far to move towards a target in [dt] seconds: at 60 pictures a second exactly k / 60, and the same movement over time at any other rate. */
export const ease = (k: number, dt: number) => 1 - Math.max(0, 1 - k / 60) ** (dt * 60);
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
  /** What throws this person's shadow: one plain body, and the hair with its gaps. */
  casters: AbstractMesh[] = [];
  yaw = 0;
  wantYaw: number | null = null;
  lookAt: Vector3 | null = null;
  /** Where this person's eyes are, also right after being moved. */
  get eyes() { return this.position.add(new Vector3(0, this.seated ? 1.15 : 1.5, 0)); }
  visible = true;
  /** Outside the picture that is drawn next. */
  away = false;
  locate(planes: Plane[]) { this.away = !this.inView(planes); }
  seated = false;
  /** 0..1 mouth opening right now, driven by the voice. */
  mouth = 0;
  /** The mouth shapes of the line being spoken (in the order of `VIS`), when it comes with lip sync; otherwise the voice's loudness moves the mouth. */
  readonly lips = new Float32Array(VIS.length);
  synced = false;
  face = 'neutral';
  base = 'idle';
  rate = 1;
  private sex: 'm' | 'f';
  private mats: Float32Array;
  /** Where every bone is in the body (12 numbers each: three axes and the place), and the way back to the resting pose. */
  private glob: Float64Array;
  private inv: Float64Array;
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
    this.glob = new Float64Array(12 * n); this.inv = new Float64Array(12 * n);
    const arm = sk.bones[0].getTransformNode()!.parent as TransformNode;
    this.scale = Matrix.Compose(arm.scaling, Quaternion.Identity(), Vector3.Zero());
    sk.bones.forEach((b, i) => {
      const node = b.getTransformNode()!;
      this.parent.push(b.getParent() ? sk.bones.indexOf(b.getParent()!) : -1);
      this.pos.push(node.position.clone());
      const v = b.getAbsoluteInverseBindMatrix().m; for (let r = 0; r < 4; r++) for (let c = 0; c < 3; c++) this.inv[i * 12 + r * 3 + c] = v[r * 4 + c];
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
      if (m.name === CASTER) { shadowOnly(m, scene); this.casters.push(m); continue; }
      const mgr = m.morphTargetManager;
      if (mgr) {
        this.faces.push((m.morphTargetManager = face(mgr)));
        for (let i = 0; i < m.morphTargetManager!.numTargets; i++) {
          const t = m.morphTargetManager!.getTarget(i);
          (this.morphs[t.name] ??= []).push(t);
        }
      }
      const mat = m.material as PBRMaterial;
      if (mat) this.tune(m as Mesh, mat, mat.name.startsWith('head') ? mouthShade(box, m as Mesh, scene) : null);
      if (mat?.name.startsWith('hair')) this.casters.push(m);
      (m as Owned).owner = this;
      this.meshes.push(m);
    }
    // Drive the skinning matrices directly: far cheaper than 42 scene nodes a person.
    sk.useTextureToStoreBoneMatrices = scene.getEngine().getCaps().textureFloat;
    const s = sk as unknown as Record<string, any>;
    sk.prepare(true);
    s._transformMatrices = this.mats;
    s.prepare = () => {};
    s.getTransformMatrices = () => this.mats;
    if (s._transformMatrixTexture) this.textures.push(bones(s._transformMatrixTexture));
    for (const r of inst.rootNodes) r.setEnabled(false);
    const hip = this.pos[0].y ? Math.abs(this.pos[0].y) : 0.9;
    this.hipScale = hip / (this.clip('idle').hip || hip);
    this.play('idle');
    this.pose(0);
  }

  private tune(m: Mesh, src: PBRMaterial, mouth: DynamicTexture | null) {
    const mat = this.pbr.find((p) => p.name === src.name) ?? (src.clone(src.name) as PBRMaterial);
    if (!this.pbr.includes(mat)) this.pbr.push(mat);
    mat.metallic = mat.name.startsWith('zip') ? 0.8 : 0;
    mat.specularIntensity = 0.5;
    mat.enableSpecularAntiAliasing = true;
    if (mat.name.startsWith('head')) mat.roughness = 0.52;
    if (mat.name.startsWith('logo')) { mat.transparencyMode = PBRMaterial.PBRMATERIAL_ALPHABLEND; mat.zOffset = -2; mat.backFaceCulling = true; }
    if (mat.name.startsWith('hair')) { mat.transparencyMode = PBRMaterial.PBRMATERIAL_ALPHATEST; mat.alphaCutOff = 0.35; mat.backFaceCulling = false; }
    if (/^(strap|dupatta|bagstrap)/.test(mat.name)) { mat.backFaceCulling = false; mat.twoSidedLighting = true; }
    if (mouth) { mat.ambientTexture = mouth; mat.ambientTextureImpactOnAnalyticalLights = .6; }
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
    const g = this.glob, o = this.headBone * 12;
    out.set(g[o + 9], g[o + 10] + 0.08, g[o + 11]);
    return Vector3.TransformCoordinatesToRef(out, this.root.computeWorldMatrix(true), out), out;
  }

  hand(side: 'L' | 'R', out = new Vector3()) {
    const i = this.map.indexOf(this.motion.bones.indexOf(`Bip01 ${side} Finger1`));
    const g = this.glob, o = i * 12;
    out.set(g[o + 9], g[o + 10], g[o + 11]);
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
    if (!this.visible) { this.settle(); return; }
    if (this.wantYaw !== null) {
      this.yaw = turn(this.yaw, this.wantYaw, ease(6, dt));
      if (Math.abs(wrap(this.wantYaw - this.yaw)) < 0.02) this.wantYaw = null;
    }
    this.root.rotation.y = this.yaw; this.settle();
    const d = Vector3.Distance(eye, this.position);
    // Far people are refreshed less often.
    const every = d > 30 ? 4 : d > 16 ? 2 : 1, seen = !planes || d < near || this.inView(planes), back = seen && !this.seen;
    this.skip += dt; this.seen = seen; this.tick++;
    if (!back && (seen ? this.tick % every : this.skip < AWAY)) return; // coming into the picture: right at once
    this.pose(this.skip, d);
    this.skip = 0;
    if (this.campus && d < 45) this.relight(seen && !back ? ease(5, dt * every) : 1);
  }
  private tick = Math.floor(Math.random() * 4);
  private last = new Vector3(NaN, 0, 0); private lastYaw = 0; private rest = 0;
  /** Someone who has not moved for a few pictures needs no new position in every one; the first step ends that. */
  private settle() {
    const p = this.root.position, y = this.root.rotation.y;
    if (p.equals(this.last) && y === this.lastYaw) { if (++this.rest === 4) for (const m of this.meshes) m.freezeWorldMatrix(); return; }
    if (this.rest >= 4) for (const m of this.meshes) m.unfreezeWorldMatrix();
    this.rest = 0; this.last.copyFrom(p); this.lastYaw = y;
  }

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
    this.look[0] += (hy - this.look[0]) * ease(5, dt);
    this.look[1] += (hp - this.look[1]) * ease(5, dt);

    const nb = this.motion.bones.length * 4, c = this.cur, G = this.glob, I = this.inv, M = this.mats, neck = this.parent[this.headBone];
    for (let i = 0, o = 0, n = this.parent.length; i < n; i++, o += 12) {
      const b = this.map[i] * 4, p = this.parent[i];
      let x = c[b], y = c[b + 1], z = c[b + 2], w = c[b + 3], tx: number, ty: number, tz: number;
      const l = 1 / Math.sqrt(x * x + y * y + z * z + w * w); x *= l; y *= l; z *= l; w *= l;
      if (p < 0) { qa.set(x, y, z, w); UP.multiplyToRef(qa, qb); x = qb.x; y = qb.y; z = qb.z; w = qb.w; tx = c[nb]; ty = c[nb + 2] * this.hipScale; tz = -c[nb + 1]; }
      else {
        if (i === this.headBone || i === neck) { // Biped bones point along X: yaw turns about X, pitch about Z.
          Quaternion.RotationYawPitchRollToRef(0, this.look[0] * 0.5, this.look[1] * 0.5, qr);
          qa.set(x, y, z, w); qa.multiplyToRef(qr, qb); x = qb.x; y = qb.y; z = qb.z; w = qb.w;
        }
        const t = this.pos[i]; tx = t.x; ty = t.y; tz = t.z;
      }
      // the bone's own turn and place …
      const a0 = 1 - 2 * (y * y + z * z), a1 = 2 * (x * y + z * w), a2 = 2 * (x * z - y * w), a3 = 2 * (x * y - z * w), a4 = 1 - 2 * (x * x + z * z), a5 = 2 * (y * z + x * w), a6 = 2 * (x * z + y * w), a7 = 2 * (y * z - x * w), a8 = 1 - 2 * (x * x + y * y);
      // … after its parent's (the first one after the body's size)
      let g0: number, g1: number, g2: number, g3: number, g4: number, g5: number, g6: number, g7: number, g8: number, g9: number, g10: number, g11: number;
      if (p < 0) { const s = this.scale.m; g0 = s[0]; g1 = s[1]; g2 = s[2]; g3 = s[4]; g4 = s[5]; g5 = s[6]; g6 = s[8]; g7 = s[9]; g8 = s[10]; g9 = s[12]; g10 = s[13]; g11 = s[14]; }
      else { const q = p * 12; g0 = G[q]; g1 = G[q + 1]; g2 = G[q + 2]; g3 = G[q + 3]; g4 = G[q + 4]; g5 = G[q + 5]; g6 = G[q + 6]; g7 = G[q + 7]; g8 = G[q + 8]; g9 = G[q + 9]; g10 = G[q + 10]; g11 = G[q + 11]; }
      const m0 = a0 * g0 + a1 * g3 + a2 * g6, m1 = a0 * g1 + a1 * g4 + a2 * g7, m2 = a0 * g2 + a1 * g5 + a2 * g8, m3 = a3 * g0 + a4 * g3 + a5 * g6, m4 = a3 * g1 + a4 * g4 + a5 * g7, m5 = a3 * g2 + a4 * g5 + a5 * g8;
      const m6 = a6 * g0 + a7 * g3 + a8 * g6, m7 = a6 * g1 + a7 * g4 + a8 * g7, m8 = a6 * g2 + a7 * g5 + a8 * g8, m9 = tx * g0 + ty * g3 + tz * g6 + g9, m10 = tx * g1 + ty * g4 + tz * g7 + g10, m11 = tx * g2 + ty * g5 + tz * g8 + g11;
      G[o] = m0; G[o + 1] = m1; G[o + 2] = m2; G[o + 3] = m3; G[o + 4] = m4; G[o + 5] = m5; G[o + 6] = m6; G[o + 7] = m7; G[o + 8] = m8; G[o + 9] = m9; G[o + 10] = m10; G[o + 11] = m11;
      // what the skin needs: from the resting pose to here
      for (let r = 0, d = i * 16, v = o; r < 4; r++, d += 4, v += 3) {
        const u = I[v], e = I[v + 1], f = I[v + 2], k = r === 3 ? 1 : 0;
        M[d] = u * m0 + e * m3 + f * m6 + k * m9; M[d + 1] = u * m1 + e * m4 + f * m7 + k * m10; M[d + 2] = u * m2 + e * m5 + f * m8 + k * m11; M[d + 3] = k;
      }
    }
    for (const t of this.textures) t.update(this.mats);
    if (dist < 14 && this.seen) this.faceUpdate(dt);
  }

  private set(n: string, v: number, k: number) {
    const l = this.morphs[n]; if (!l) return;
    for (const t of l) { const w = t.influence, d = v - w; if (d) t.influence = d < .002 && d > -.002 ? v : w + d * k; } // settles for good, so a still face costs nothing
  }
  private vis = 0;
  private faceUpdate(dt: number) {
    const m = this.mouth;
    if (this.synced) { const k = ease(40, dt); for (let i = 0; i < VIS.length; i++) this.set(VIS[i], this.lips[i], k); }
    else {
      // no lip sync for this line: the loudness opens the mouth and the shapes take turns
      const k = ease(16, dt);
      this.vis += dt * (5 + m * 7);
      const p = Math.sin(this.vis) * 0.5 + 0.5, q = Math.sin(this.vis * 1.7 + 1) * 0.5 + 0.5;
      this.set('aa', m * (0.35 + 0.5 * p), k);
      this.set('O', m * 0.55 * q * (1 - p), k);
      this.set('E', m * 0.4 * (1 - q), k);
      this.set('I', m * 0.25 * p * q, k);
      this.set('PP', m > 0.04 && m < 0.2 ? 0.5 : 0, k);
      this.set('FF', 0, k); this.set('U', 0, k);
    }
    this.blink -= dt;
    if (this.blink < -0.13) this.blink = 1.8 + Math.random() * 4;
    const b = this.blink < 0 ? 1 : this.face === 'smile' ? .14 : 0;
    this.set('blinkL', b, ease(30, dt));
    this.set('blinkR', b, ease(30, dt));
    const e = ease(4, dt);
    this.set('smile', this.face === 'smile' ? 1 - m * .4 : this.face === 'neutral' ? 0.32 : 0, e);
    this.set('worry', this.face === 'worry' || this.face === 'think' ? 0.7 : this.face === 'smile' ? .22 : .08, e);
    this.set('frown', this.face === 'think' ? 0.35 : 0, e);
  }

  tint(c: Color3) { this.thaw(); for (const m of this.pbr) m.emissiveColor = c; }
  dispose() { for (const f of this.faces) { (f as unknown as { _targetStoreTexture: unknown })._targetStoreTexture = null; f.dispose(); } /* the shapes stay for the others */ for (const m of new Set([...this.meshes, ...this.casters])) m.dispose(false, false); for (const p of this.pbr) { p.ambientTexture = null; /* the mouth map is shared by everyone of this kind */ p.dispose(false, true); } /* this person's hold on the pictures; the model keeps its own */ this.root.dispose(); }
}

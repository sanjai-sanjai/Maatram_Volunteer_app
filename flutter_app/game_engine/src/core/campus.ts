import {
  Color3, CreateBox, CreateCylinder, PBRMaterial, CreatePlane, CreateSphere, DynamicTexture, Effect, HDRCubeTexture, LoadAssetContainerAsync, Matrix, Mesh,
  PhysicsBody, PhysicsMotionType, PhysicsShapeBox, PhysicsShapeContainer, Quaternion, Scene, ShaderMaterial, ShadowGenerator, Texture, TransformNode, Vector2, VertexBuffer, Vector3, Vector4,
  type BaseTexture, type Plane,
} from './babylon';
import { join } from './join';
import type { Pack } from './pack';

/** All copies of one object (desk, tree, plant …). Only the ones in the picture are handed to the graphics card. */
interface Copies { key: string; n: number; limit: number; mtx: Float32Array; pr: Float32Array; ball: Float32Array; on: Uint8Array; shown: number; parts: { mesh: Mesh; mtx: Float32Array; pr: Float32Array }[] }

type Box = [number, number, number, number, number, number];
export interface CampusData {
  F: number; sun: [number, number, number]; bounds: [number, number, number, number];
  probe: { w: number; h: number; data: string };
  solids: Box[]; ramps: Box[]; places: Record<string, any>; props: Record<string, number[][]>;
  rooms: [string, number, number, number, number][]; signs: Record<string, [number, number]>; trees: number[][];
}

/** Blender plan coordinates (x east, y north, z up) to the game's (x, up, -north). */
export const at = (x: number, y: number, z = 0) => new Vector3(x, z, -y);

const LIGHT = /* glsl */ `
uniform vec3 sunDir; uniform vec3 eye; uniform vec4 fog; uniform sampler2D castMap; uniform mat4 castMat; uniform float castOn;
const vec3 SUN = vec3(1.46, 1.27, .99);
float dynShadow(vec3 p) {
  if (castOn < .5) return 0.;
  vec4 c = castMat * vec4(p, 1.); vec3 s = c.xyz * .5 + .5;
  if (s.x < .01 || s.y < .01 || s.x > .99 || s.y > .99) return 0.;
  float d = s.z - .0016, k = 1. / 1024., a = 0.;
  a += step(textureLod(castMap, s.xy + vec2(-k, -k), 0.).r, d); a += step(textureLod(castMap, s.xy + vec2(k, -k), 0.).r, d);
  a += step(textureLod(castMap, s.xy + vec2(-k, k), 0.).r, d); a += step(textureLod(castMap, s.xy + vec2(k, k), 0.).r, d);
  a += step(textureLod(castMap, s.xy, 0.).r, d);
  vec2 e = abs(s.xy - .5) * 2.; return a / 5. * (1. - smoothstep(.8, 1., max(e.x, e.y)));
}
vec3 haze(vec3 c, vec3 p) { float d = length(p - eye); return mix(c, fog.rgb, 1. - exp(-d * d * fog.a)); }
`;

const hex = (h: string) => Color3.FromHexString(h).toLinearSpace();
/** colour, texture, tile size (m), relief, gloss, ageing */
const LOOK: Record<string, [string, string?, number?, number?, number?, number?]> = {
  cream: ['#e8cb92', 'plaster', 2.4, .5, 0, .55], maroon: ['#93392d', 'plaster', 2.4, .5, .12, .45], white: ['#eae4d6', 'plaster', 2.4, .5, 0, .6],
  wallroom: ['#efdcae', 'plaster', 2.4, .3, 0, .18], dado: ['#a8584a', 'plaster', 2.4, .3, .15, .2], ceil: ['#efeadf', 'plaster', 3, .15, 0, .15], skirt: ['#6d2c24', 'plaster', 2, .4, 0, .6],
  tile: ['#9c9084', 'tile', 1.6, .12, .8, .12], ground: ['#c39a6d', 'dirt', 5.5, .8, 0, .35], path: ['#b7a58b', 'paver', 2.2, .9, 0, .4], road: ['#63615f', 'asphalt', 3.5, .7, .06, .2], roof: ['#8d877f', 'plaster', 4, .4, 0, .8],
  green: ['#2f4f3e', 'wood', 1.2, .25, .22, .2], wood: ['#80502d', 'wood', 1.1, .3, .25, .15], stage: ['#a3744a', 'wood', 1.6, .3, .35, .15], kerb: ['#cfc9bd', 'plaster', 2, .5, 0, .5], blue: ['#2f63a8', 'plaster', 2, .3, .15, .3],
  iron: ['#2a2c2e', , , , .3], steel: ['#a3a8ab', , , , .5], glass: ['#222a30', , , , .95], tank: ['#17181a', , , , .25], solar: ['#16234a', , , , .7], yellow: ['#e3a01b', , , , .45, .1], rubber: ['#1c1d20', , , , .15], screen: ['#0c0d10', , , , .5],
  lime: ['#9cc4c6', 'plaster', 2.4, .5, 0, .5], limelow: ['#4f8087', 'plaster', 2.4, .5, .05, .5], oxide: ['#8e3b2c', 'tile', 2.4, .05, .6, .15], brick: ['#a65a3c', 'paver', 1.1, .7, 0, .25], conc: ['#dcd8ce', 'plaster', 3, .3, 0, .3], pave: ['#bdb6a8', 'paver', 2.4, .8, 0, .25], lawn: ['#6f9238', 'dirt', 3, .7, 0, .5],
};

/** Every paint of the school, written into the shader itself: nothing to send for each part in each picture. */
const PAINT = Object.keys(LOOK);
const list = (f: (k: string) => number[]) => `vec4[](${PAINT.map((k) => `vec4(${f(k).map((v) => v.toFixed(8)).join()})`).join()})`;
const TINTS = list((k) => { const c = hex(LOOK[k][0]); return [c.r, c.g, c.b, LOOK[k][1] ? 1 : 0]; }), OPTS = list((k) => [LOOK[k][2] ?? 1, LOOK[k][3] ?? 0, LOOK[k][4] ?? 0, LOOK[k][5] ?? 0]);

Effect.ShadersStore.schoolVertexShader = /* glsl */ `precision highp float;
attribute vec3 position; attribute vec3 normal; attribute vec2 uv; attribute vec2 uv2;
uniform mat4 world; uniform mat4 viewProjection; varying vec3 vP; varying vec3 vN; varying vec2 vU; varying vec2 vL;
#ifdef JOINED
attribute float part; flat varying vec4 vT; flat varying vec4 vO; const vec4 tints[${PAINT.length}] = ${TINTS}; const vec4 opts[${PAINT.length}] = ${OPTS};
#endif
void main() { vec4 p = world * vec4(position, 1.);
#ifdef JOINED
  int i = int(part + .5); vT = tints[i]; vO = opts[i];
#endif
  vP = p.xyz; vN = normalize(mat3(world) * normal); vU = uv; vL = uv2; gl_Position = viewProjection * p; }`;
Effect.ShadersStore.schoolFragmentShader = /* glsl */ `precision highp float;
varying vec3 vP; varying vec3 vN; varying vec2 vU; varying vec2 vL;
uniform sampler2D map; uniform sampler2D bump; uniform sampler2D wear; uniform sampler2D lm; uniform samplerCube env;
#ifdef JOINED
flat varying vec4 vT; flat varying vec4 vO; /* many paints in one mesh */
#define tint vT.rgb
#define opt vO
#define kind vec4(vT.a, 0., 0., 0.)
#else
uniform vec3 tint; uniform vec4 opt; /* tile size, relief, gloss, age */ uniform vec4 kind; /* textured, painted sign, glow, - */
#endif
${LIGHT}
void main() {
  vec3 N = normalize(vN); vec2 u = vU / opt.x; vec3 a = tint;
  if (kind.y > .5) a = pow(texture2D(map, vU).rgb, vec3(2.2)); else if (kind.x > .5) a *= pow(texture2D(map, u).rgb * 2., vec3(1.35));
  vec3 l = texture2D(lm, vL).rgb; l = l * l * 4.;
  float lit = smoothstep(.75, 1.7, max(l.r, l.g));
  vec3 n = N;
  if (opt.y > 0.) {
    vec3 t = abs(N.y) > .6 ? vec3(1., 0., 0.) : normalize(cross(vec3(0., 1., 0.), N)); vec3 b = normalize(cross(N, t));
    vec2 m = texture2D(bump, u).xy * 2. - 1.; n = normalize(N + (t * m.x + b * m.y) * opt.y);
    vec3 from = mix(vec3(0., 1., 0.), sunDir, lit * .8 + .2); l *= clamp(1. + dot(n - N, from) * 1.5, .45, 1.6);
  }
  if (opt.w > 0.) {
    vec2 w = abs(N.y) > .6 ? vP.xz : vec2(vP.x + vP.z, vP.y); float g = texture2D(wear, w * .071).g, h = texture2D(wear, w * vec2(.31, .052) + .37).g;
    float f = (g - .5) * 1.5 + (h - .5); a *= 1. + f * opt.w; 
    if (abs(N.y) < .4) { float low = exp(-max(vP.y, 0.) * 2.6); a = mix(a, a * vec3(.70, .60, .50), low * opt.w * .9 * (.6 + h)); }
  }
  if (lit > 0.) l *= 1. - dynShadow(vP) * .66 * lit; // where no sun arrives a person casts no shadow: nothing to look up
  vec3 V = normalize(eye - vP); vec3 c = a * l;
  if (opt.z > 0.) {
    float fr = .04 + .96 * pow(1. - max(dot(n, V), 0.), 5.); vec3 R = reflect(-V, n); vec3 e = textureLod(env, vec3(R.x, abs(R.y), R.z), 2.5).rgb;
    float occ = clamp(max(l.r, l.b) * .9, .12, 1.); c = mix(c, e * occ, clamp(fr * opt.z * 1.5, 0., .55)); vec3 H = normalize(V + sunDir); c += SUN * pow(max(dot(n, H), 0.), 90.) * opt.z * lit * .9;
  }
  if (kind.z > 0.) c = mix(c, a * kind.z, .92);
  gl_FragColor = vec4(haze(c, vP), 1.);
}`;

Effect.ShadersStore.propVertexShader = /* glsl */ `precision highp float;
attribute vec3 position; attribute vec3 normal; attribute vec2 uv; attribute vec4 world0; attribute vec4 world1; attribute vec4 world2; attribute vec4 world3; attribute vec3 probe;
uniform mat4 viewProjection; uniform float time; uniform vec4 look; varying vec3 vP; varying vec3 vN; varying vec2 vU; varying vec3 vB;
void main() {
  mat4 w = mat4(world0, world1, world2, world3); vec3 q = position;
  if (look.y > 0.) { float a = time * look.y; q = vec3(q.x * cos(a) - q.z * sin(a), q.y, q.x * sin(a) + q.z * cos(a)); }
  vec4 p = w * vec4(q, 1.); vec3 n = mat3(w) * normal;
  if (look.y > 0.) { float a = time * look.y; vec3 m = vec3(normal.x * cos(a) - normal.z * sin(a), normal.y, normal.x * sin(a) + normal.z * cos(a)); n = mat3(w) * m; }
  float s = look.z * smoothstep(0., 5., position.y); float f = time * 1.1 + p.x * .35 + p.z * .27;
  p.xyz += vec3(sin(f) + .5 * sin(f * 2.3 + position.x * 2.), .25 * sin(f * 1.7 + position.z * 3.), cos(f * .8)) * s;
  vP = p.xyz; vN = normalize(n); vU = uv; vB = probe; gl_Position = viewProjection * p;
}`;
Effect.ShadersStore.propFragmentShader = /* glsl */ `precision highp float;
varying vec3 vP; varying vec3 vN; varying vec2 vU; varying vec3 vB; uniform sampler2D map; uniform vec4 look; /* leaf, spin, wind, gloss */ uniform vec3 tint;
${LIGHT}
void main() {
  vec4 t = texture2D(map, vU); if (look.x > .5 && t.a < .42) discard;
  vec3 a = pow(t.rgb, vec3(2.2)) * tint; vec3 N = normalize(vN); if (look.x < .5 && !gl_FrontFacing) N = -N;
  float nl = dot(N, sunDir); float d = look.x > .5 ? clamp(nl * .55 + .42, .0, 1.) : max(nl, 0.);
  vec3 V = normalize(eye - vP); float sh = look.x > .5 || d * vB.x <= 0. ? 1. : 1. - dynShadow(vP) * .7;
  vec3 l = SUN * d * vB.x * sh + mix(vec3(.52, .42, .31), vec3(.62, .74, .95), N.y * .5 + .5) * vB.y + vec3(1.05, .98, .86) * (.62 + .38 * N.y) * vB.z;
  if (look.x > .5) l += vec3(.75, .85, .22) * pow(max(dot(-V, sunDir), 0.), 3.) * vB.x * .8;
  vec3 c = a * l + look.w * SUN * vB.x * pow(max(dot(N, normalize(V + sunDir)), 0.), 40.) * .25;
  gl_FragColor = vec4(haze(c, vP), 1.);
}`;

Effect.ShadersStore.skyVertexShader = `precision highp float; attribute vec3 position; uniform mat4 viewProjection; uniform vec3 eye; varying vec3 vD; void main() { vD = position; gl_Position = (viewProjection * vec4(position * 400. + eye, 1.)).xyww; }`;
Effect.ShadersStore.skyFragmentShader = `precision highp float; varying vec3 vD; uniform sampler2D map; uniform float turn; uniform vec4 fog; uniform float clouds;
void main() { vec3 d = normalize(vD); vec2 u = vec2(atan(d.z, d.x) / 6.2831853 + turn, 0.); float y = asin(clamp(d.y, -1., 1.)) / 1.5707963;
  vec3 c = texture2D(map, vec2(u.x, clamp(y, .004, .99))).rgb; c = pow(c, vec3(2.2)) * 1.55; c = mix(fog.rgb * 1.05, c, smoothstep(-.005, .16, d.y)); gl_FragColor = vec4(c, 1.); }`;

Effect.ShadersStore.landVertexShader = `precision highp float; attribute vec3 position; attribute vec2 uv; uniform mat4 world; uniform mat4 viewProjection; varying vec2 vU; varying vec3 vP; void main() { vec4 p = world * vec4(position, 1.); vP = p.xyz; vU = uv; gl_Position = viewProjection * p; }`;
Effect.ShadersStore.landFragmentShader = `precision highp float; varying vec2 vU; varying vec3 vP; uniform sampler2D map; uniform float ring; uniform vec3 eye; uniform vec4 fog;
void main() { vec4 t = ring > .5 ? texture2D(map, vU) : vec4(1.); vec3 c;
  if (ring > .5) { if (t.a < .4) discard; c = pow(t.rgb, vec3(2.2)) * 1.25; }
  else { vec2 f = floor(vP.xz / vec2(38., 27.)); float h = fract(sin(dot(f, vec2(12.98, 78.23))) * 43758.5); float g = texture2D(map, vP.xz * .02).g; c = mix(vec3(.20, .30, .06), vec3(.36, .38, .12), h) * (.6 + .8 * g); vec2 e = abs(fract(vP.xz / vec2(38., 27.)) - .5); c = mix(c, vec3(.30, .22, .12), smoothstep(.47, .49, max(e.x, e.y))); }
  float d = length(vP - eye); gl_FragColor = vec4(mix(c, fog.rgb, 1. - exp(-d * (ring > .5 ? .0011 : .0036))), 1.); }`;

export class Campus {
  root: TransformNode;
  sun: Vector3;
  mats = new Map<string, ShaderMaterial>();
  signs = new Map<string, { tex: DynamicTexture; w: number; h: number }>();
  all: ShaderMaterial[] = [];
  env!: HDRCubeTexture;
  fog = new Vector4(.76, .82, .88, 0.0000085);
  private probes: Uint8Array;
  private time = 0;
  private props: Copies[] = [];
  private moving: ShaderMaterial[] = [];
  hmDoor!: TransformNode;
  hmDoorBody: PhysicsBody | null = null;
  sky!: Mesh;

  constructor(readonly scene: Scene, readonly data: CampusData, private pack: Pack) {
    this.root = new TransformNode('campus', scene);
    this.sun = new Vector3(...data.sun).normalize();
    this.probes = Uint8Array.from(atob(data.probe.data), (c) => c.charCodeAt(0));
  }

  /** Sun and open-sky light that reach a person at this spot, 0..1 each. */
  probe(x: number, z: number): [number, number] {
    if (x > 90) return [0, .75]; // the family home
    if (x < -90) return [1, .85]; // the college path
    const { w, h } = this.data.probe, [x0, , y0] = this.data.bounds;
    const fx = Math.max(0, Math.min(w - 1.001, x - x0 - .5)), fy = Math.max(0, Math.min(h - 1.001, -z - y0 - .5));
    const i = Math.floor(fx), j = Math.floor(fy), a = fx - i, b = fy - j, p = this.probes;
    const g = (u: number, v: number, c: number) => p[(v * w + u) * 2 + c] / 255;
    const m = (c: number) => (g(i, j, c) * (1 - a) + g(i + 1, j, c) * a) * (1 - b) + (g(i, j + 1, c) * (1 - a) + g(i + 1, j + 1, c) * a) * b;
    return [m(0), m(1)];
  }

  private tex(name: string, opt: { clamp?: boolean; aniso?: number; noMip?: boolean } = {}) {
    const t = new Texture(this.pack.url(`tex/${name}.webp`), this.scene, { invertY: false, noMipmap: !!opt.noMip, samplingMode: opt.noMip ? Texture.BILINEAR_SAMPLINGMODE : Texture.TRILINEAR_SAMPLINGMODE });
    t.anisotropicFilteringLevel = opt.aniso ?? 4;
    if (opt.clamp) t.wrapU = t.wrapV = Texture.CLAMP_ADDRESSMODE;
    return t;
  }

  private shader(name: string, kind: string, uniforms: string[], samplers: string[], attributes: string[], defines: string[] = []) {
    const m = new ShaderMaterial(name, this.scene, kind, {
      attributes, uniforms: ['world', 'viewProjection', 'eye', 'sunDir', 'fog', 'castMat', 'castOn', ...uniforms], samplers: ['castMap', ...samplers], defines,
    });
    m.sideOrientation = 1;
    m.setVector3('sunDir', this.sun);
    m.setVector4('fog', this.fog);
    m.setFloat('castOn', 0);
    m.checkReadyOnlyOnce = true; // once its shader is ready it stays ready
    this.all.push(m);
    return m;
  }

  async load(paint: (id: string, g: CanvasRenderingContext2D, w: number, h: number) => void) {
    const s = this.scene;
    const [world, props] = await Promise.all([
      LoadAssetContainerAsync(this.pack.url('world/world.glb'), s, { pluginExtension: '.glb' }),
      LoadAssetContainerAsync(this.pack.url('world/props.glb'), s, { pluginExtension: '.glb' }),
    ]);
    this.pack.drop('world/world.glb'); this.pack.drop('world/props.glb');
    this.env = new HDRCubeTexture(this.pack.url('world/sky.hdr'), s, 128, false, true, false, true);
    s.environmentTexture = this.env;
    const tx: Record<string, BaseTexture> = {}, nm: Record<string, BaseTexture> = {}, lm: Record<string, BaseTexture> = {};
    for (const k of ['plaster', 'tile', 'dirt', 'paver', 'asphalt', 'wood']) { tx[k] = this.tex(k, { aniso: 8 }); nm[k] = this.tex(k + '_n'); }
    for (const k of ['bldg', 'room', 'ground', 'home', 'college']) lm[k] = this.tex('lm_' + k, { clamp: true, noMip: true });

    // Walls, floors, rails …: everything with the same baked light and the same texture is one mesh. Signs keep their own picture.
    const joint = new Map<string, { group: string; tex: string; list: Mesh[]; names: string[] }>();
    const dress = (m: Mesh, mat: ShaderMaterial, group: string, tex: string) => {
      mat.setTexture('bump', nm[tex]); mat.setTexture('wear', tx.plaster); mat.setTexture('lm', lm[group]); mat.setTexture('env', this.env);
      m.material = mat; m.isPickable = false; m.parent = this.root; m.freezeWorldMatrix(); m.doNotSyncBoundingInfo = true;
    };
    for (const m of world.meshes as Mesh[]) {
      if (!m.getTotalVertices() || !m.material) continue;
      const name = m.material.name, id = name.startsWith('sign_') ? name.slice(5) : '', l = LOOK[name] ?? ['#c8c2b4'];
      const group = /^(bldg|room|ground|home|college)/.exec(m.name)?.[1] ?? /^(bldg|room|ground|home|college)/.exec(m.parent?.name ?? '')?.[1] ?? 'bldg'; // glTF primitives keep their group's name
      if (!id) { const tex = l[1] ?? 'plaster', k = `${group}.${tex}`, j = joint.get(k) ?? { group, tex, list: [], names: [] }; j.list.push(m); j.names.push(name); joint.set(k, j); continue; }
      const mat = this.shader(`${group}.${name}`, 'school', ['tint', 'opt', 'kind'], ['map', 'bump', 'wear', 'lm', 'env'], ['position', 'normal', 'uv', 'uv2']);
      mat.setColor3('tint', hex(l[0])); mat.setVector4('opt', new Vector4(1, 0, id === 'board' ? .1 : 0, 0)); mat.setVector4('kind', new Vector4(0, 1, 0, 0));
      mat.setTexture('map', this.sign(id, paint));
      dress(m, mat, group, 'plaster'); this.mats.set(`${group}.${name}`, mat); s.addMesh(m);
    }
    for (const [k, { group, tex, list, names }] of joint) {
      const mat = this.shader(k, 'school', [], ['map', 'bump', 'wear', 'lm', 'env'], ['position', 'normal', 'uv', 'uv2', 'part'], ['#define JOINED']);
      mat.setTexture('map', tx[tex]);
      dress(join(k, list, [VertexBuffer.PositionKind, VertexBuffer.NormalKind, VertexBuffer.UVKind, VertexBuffer.UV2Kind], s, 'part', names.map((n) => Math.max(0, PAINT.indexOf(n)))), mat, group, tex); this.mats.set(k, mat);
      for (const m of list) m.dispose(true, false);
    }
    const blocks: Record<string, Mesh[]> = {};
    for (const m of props.meshes as Mesh[]) {
      if (!m.getTotalVertices()) continue;
      const key = /^[a-z]+\d?/.exec(m.name)![0] in this.data.props ? /^[a-z]+\d?/.exec(m.name)![0] : (m.parent?.name ?? '');
      (blocks[key] ??= []).push(m);
    }
    for (const [key, list] of Object.entries(this.data.props)) {
      const mtx = new Float32Array(list.length * 16), pr = new Float32Array(list.length * 3);
      list.forEach(([x, y, z, r, k], i) => {
        Matrix.Compose(new Vector3(k, k, k), Quaternion.RotationAxis(Vector3.Up(), (r * Math.PI) / 180), at(x, y, z)).copyToArray(mtx, i * 16);
        const [a, b] = this.probe(x, -y), room = (y > 48.9 && z > .3) || x > 90, far = x < -90;
        pr.set(room ? [0, .1, 1] : [key.startsWith('tree') || key === 'palm' || far ? 1 : a, key.startsWith('tree') || key === 'palm' || far ? .8 : .25 + b * .75, .12], i * 3);
      });
      const copies: Copies = { key, n: list.length, limit: list.length, mtx, pr, ball: new Float32Array(list.length * 4), on: new Uint8Array(list.length), shown: -1, parts: [] };
      let top = 0, low = 0, wide = 0; // the object's size around its own origin
      for (const m of blocks[key] ?? []) { const b = m.getBoundingInfo().boundingBox, lo = b.minimum, hi = b.maximum; top = Math.max(top, hi.y); low = Math.min(low, lo.y); wide = Math.max(wide, Math.hypot(Math.max(-lo.x, hi.x), Math.max(-lo.z, hi.z))); }
      list.forEach(([x, y, z, , k], i) => { const c = at(x, y, z); copies.ball.set([c.x, c.y + ((top + low) / 2) * k, c.z, Math.hypot(wide, (top - low) / 2) * k + .5], i * 4); }); // half a metre for wind and a turning camera
      for (const m of blocks[key] ?? []) {
        const src = m.material as any, leaf = /leaf|frond|leaves/.test(src?.name ?? '');
        const mat = this.shader(`${key}.${src?.name}`, 'prop', ['look', 'tint', 'time'], ['map'], ['position', 'normal', 'uv', 'world0', 'world1', 'world2', 'world3', 'probe']);
        const spin = key === 'fan' ? 9 : 0, big = /^(tree|palm)/.test(key);
        mat.setVector4('look', new Vector4(leaf ? 1 : 0, spin, big ? .05 : 0, leaf ? 0 : .5));
        mat.setColor3('tint', leaf && big ? new Color3(1.05, 1.0, .8) : key === 'plant' && leaf ? new Color3(1.1, 1.25, .9) : Color3.White());
        mat.setFloat('time', 0);
        const t = src?.albedoTexture ?? src?._albedoTexture;
        mat.setTexture('map', t ?? tx.wood);
        mat.backFaceCulling = !leaf;
        m.material = mat;
        m.parent = null;
        m.position.setAll(0); m.rotationQuaternion = null; m.rotation.setAll(0); m.scaling.setAll(1);
        m.isPickable = false;
        s.addMesh(m);
        const part = { mesh: m, mtx: mtx.slice(), pr: pr.slice() };
        m.thinInstanceSetBuffer('matrix', part.mtx, 16, false);
        m.thinInstanceSetBuffer('probe', part.pr, 3, false);
        m.doNotSyncBoundingInfo = true; m.alwaysSelectAsActiveMesh = true; // `show` decides
        m.freezeWorldMatrix();
        copies.parts.push(part);
        if (spin || big) this.moving.push(mat);
      }
      if (copies.parts.length) this.props.push(copies);
    }
    this.outside(tx);
    this.doors();
    this.solids();
    for (const m of [...this.root.getChildMeshes(), ...this.props.flatMap((p) => p.parts.map((x) => x.mesh))]) (m as Mesh).geometry?.clearCachedData(); // these shapes are on the graphics card now and never change
  }

  /** (Re)paints a sign, notice, poster or the blackboard. */
  sign(id: string, paint: (id: string, g: CanvasRenderingContext2D, w: number, h: number) => void) {
    let e = this.signs.get(id);
    if (!e) {
      const [w, h] = this.data.signs[id] ?? [1, 1], big = id === 'screen' ? 1280 : Math.min(1024, Math.max(256, Math.round(w * 220)));
      const W = big, H = Math.round((big * h) / w);
      const tex = new DynamicTexture('sign.' + id, { width: W, height: H }, this.scene, true);
      tex.anisotropicFilteringLevel = 8;
      tex.wrapU = tex.wrapV = Texture.CLAMP_ADDRESSMODE;
      e = { tex, w: W, h: H };
      this.signs.set(id, e);
    }
    const g = e.tex.getContext() as unknown as CanvasRenderingContext2D;
    g.save();
    g.clearRect(0, 0, e.w, e.h);
    paint(id, g, e.w, e.h);
    g.restore();
    e.tex.update(false);
    return e.tex;
  }

  glow(id: string, v: number) {
    for (const g of ['room', 'bldg', 'home', 'college']) this.mats.get(`${g}.sign_${id}`)?.setVector4('kind', new Vector4(0, 1, v, 0));
  }

  private horizon: Mesh | null = null;
  private outside(tx: Record<string, BaseTexture>) {
    const s = this.scene, sky = CreateSphere('sky', { diameter: 2, segments: 24, sideOrientation: Mesh.DOUBLESIDE }, s);
    const sm = this.shader('sky', 'sky', ['turn', 'clouds'], ['map'], ['position']);
    sm.setTexture('map', this.tex('sky', { noMip: true }));
    sm.setFloat('turn', .02);
    sm.backFaceCulling = false;
    sm.disableDepthWrite = true;
    sky.material = sm; sky.infiniteDistance = false; sky.alwaysSelectAsActiveMesh = true; sky.isPickable = false;
    this.sky = sky;
    const land = CreatePlane('land', { size: 900 }, s);
    land.rotation.x = Math.PI / 2; land.position.y = -.06;
    const lm = this.shader('land', 'land', ['ring'], ['map'], ['position', 'uv']);
    lm.setTexture('map', tx.dirt); lm.setFloat('ring', 0); lm.backFaceCulling = false; land.material = lm; land.isPickable = false;
    // a far line of trees, palms and low hills, drawn once
    const dt = new DynamicTexture('far', { width: 2048, height: 256 }, s, true), g = dt.getContext() as unknown as CanvasRenderingContext2D;
    let seed = 5; const R = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
    g.clearRect(0, 0, 2048, 256);
    g.fillStyle = '#7f9bb0'; g.beginPath(); g.moveTo(0, 256);
    for (let x = 0; x <= 2048; x += 8) g.lineTo(x, 150 - 34 * Math.pow(Math.max(0, Math.sin((x / 2048) * Math.PI * 4 + .6)), 2) - 12 * Math.sin((x / 2048) * Math.PI * 14) - 4 * Math.sin(x * .05));
    g.lineTo(2048, 256); g.fill();
    for (let l = 0; l < 3; l++) for (let x = 0; x < 2048; x += 9) {
      const b = 190 + l * 14, r = 12 + R() * 20, c = ['#6f8767', '#5a7549', '#48652f'][l];
      g.fillStyle = c; g.beginPath(); g.ellipse(x, b, r, r * (.7 + R() * .5), 0, 0, 7); g.fill();
      if (R() < .14) { const h = 46 + R() * 30; g.fillStyle = g.strokeStyle = c; g.lineWidth = 2; g.beginPath(); g.moveTo(x, b); g.lineTo(x + 3, b - h); g.stroke(); for (let k = 0; k < 9; k++) { const a = (k / 9) * Math.PI * 2; g.beginPath(); g.moveTo(x + 3, b - h); g.quadraticCurveTo(x + 3 + Math.cos(a) * 9, b - h - 8, x + 3 + Math.cos(a) * 17, b - h + 6 + Math.sin(a) * 6); g.stroke(); } }
    }
    g.fillStyle = '#48652f'; g.fillRect(0, 214, 2048, 42);
    dt.update(true);
    const ring = CreateCylinder('far', { diameter: 560, height: 46, tessellation: 48, cap: Mesh.NO_CAP, sideOrientation: Mesh.DOUBLESIDE }, s);
    ring.position.set(0, 15, -20);
    const fm = this.shader('far', 'land', ['ring'], ['map'], ['position', 'uv']);
    fm.setTexture('map', dt); fm.setFloat('ring', 1); fm.backFaceCulling = false; ring.material = fm; ring.isPickable = false; this.horizon = ring;
  }

  /** The Headmaster's door: a framed glass panel on a top rail that slides along the corridor wall, so it never swings into anyone. */
  private doors() {
    const [x, y, z] = this.data.places.hm.door as number[], w = this.data.places.hm.width as number, s = this.scene, H = 2.18;
    const pbr = (name: string, c: [number, number, number], metal: number, rough: number, alpha = 1) => {
      const m = new PBRMaterial(name, s); m.albedoColor = new Color3(...c).toLinearSpace(); m.metallic = metal; m.roughness = rough; m.directIntensity = .55; m.environmentIntensity = .75;
      if (alpha < 1) { m.alpha = alpha; m.transparencyMode = PBRMaterial.PBRMATERIAL_ALPHABLEND; } return m;
    };
    const metal = pbr('door.frame', [.6, .62, .64], .85, .32), glass = pbr('door.glass', [.78, .9, .93], 0, .04, .2), frost = pbr('door.frost', [.95, .97, .98], 0, .55, .6);
    const root = new TransformNode('hmDoor', s); root.position = at(x - w / 2, y - .055, z); // 5.5 cm in front of the wall, on the corridor side
    const slide = new TransformNode('hmDoorPanel', s); slide.parent = root;
    const box = (parent: TransformNode, mat: PBRMaterial, x0: number, x1: number, y0: number, y1: number, d: number, dz = 0) => { const m = CreateBox('door', { width: x1 - x0, height: y1 - y0, depth: d }, s); m.position.set((x0 + x1) / 2, (y0 + y1) / 2, dz); m.parent = parent; m.material = mat; m.isPickable = false; return m; };
    const a = -.03, b = w + .03, f = .05; // the panel overlaps the opening by 3 cm on each side
    box(slide, glass, a + f, b - f, .09, H - .06, .012);
    box(slide, frost, a + f, b - f, 1.02, 1.12, .016);
    box(slide, metal, a, a + f, 0, H, .045); box(slide, metal, b - f, b, 0, H, .045); box(slide, metal, a, b, 0, .09, .045); box(slide, metal, a, b, H - .06, H, .045);
    for (const side of [1, -1]) { box(slide, metal, a + .1, a + .13, .75, 1.35, .025, side * .045); box(slide, metal, a + .1, a + .13, .78, .82, .07, side * .02); box(slide, metal, a + .1, a + .13, 1.28, 1.32, .07, side * .02); }
    box(root, metal, -.06, 2 * w + .14, H + .02, H + .09, .07, -.012); // the rail stays on the wall; the panel slides right, where the wall is bare
    this.hmDoor = slide; this.hmDoorWidth = w;
  }
  private hmDoorWidth = 1.1;
  setHmDoor(open: number) {
    this.hmDoor.position.x = open * (this.hmDoorWidth + .04);
    if (open > .5 && this.hmDoorBody) { this.hmDoorBody.dispose(); this.hmDoorBody = null; }
  }

  private solids() {
    const s = this.scene, node = new TransformNode('solids', s), shape = new PhysicsShapeContainer(s);
    for (const [x0, x1, y0, y1, z0, z1] of this.data.solids) {
      if (x1 - x0 < .01 || y1 - y0 < .01) continue;
      const b = new PhysicsShapeBox(new Vector3((x0 + x1) / 2, (z0 + z1) / 2, -(y0 + y1) / 2), Quaternion.Identity(), new Vector3(x1 - x0, z1 - z0, y1 - y0), s);
      shape.addChild(b);
    }
    for (const [x0, x1, y0, y1, z0, z1] of this.data.ramps) {
      const run = y1 - y0, rise = z1 - z0, a = Math.atan2(rise, run), len = Math.hypot(run, rise), t = .3;
      const c = new Vector3((x0 + x1) / 2, (z0 + z1) / 2, -(y0 + y1) / 2), q = Quaternion.RotationAxis(Vector3.Right(), a);
      c.addInPlace(Vector3.Up().applyRotationQuaternion(q).scale(-t / 2));
      shape.addChild(new PhysicsShapeBox(c, q, new Vector3(x1 - x0, t, len), s));
    }
    shape.material = { friction: .2, restitution: 0 };
    const body = new PhysicsBody(node, PhysicsMotionType.STATIC, false, s);
    body.shape = shape;
    const [x, y, z] = this.data.places.hm.door as number[], d = new TransformNode('hmDoorSolid', s);
    const db = new PhysicsBody(d, PhysicsMotionType.STATIC, false, s);
    db.shape = new PhysicsShapeBox(at(x, y + .1, z + 1.1), Quaternion.Identity(), new Vector3(1.2, 2.2, .2), s);
    this.hmDoorBody = db;
  }

  /** Characters' live shadows on top of the baked light. */
  shadows(gen: ShadowGenerator | null) {
    for (const m of this.all) {
      if (gen) { m.setTexture('castMap', gen.getShadowMap()!); m.setFloat('castOn', 1); } else { m.setFloat('castOn', 0); m.setTexture('castMap', this.signs.values().next().value!.tex); }
    }
  }

  /** Hands over only the copies that are in the picture, the nearest first, and only when that changes. */
  private show(planes: Plane[], eye: Vector3) {
    for (const c of this.props) {
      const { ball: b, on, limit } = c; let changed = c.shown < 0, count = 0;
      for (let i = 0; i < c.n; i++) {
        let v = i < limit ? 1 : 0;
        if (v) for (const { normal: n, d } of planes) if (n.x * b[i * 4] + n.y * b[i * 4 + 1] + n.z * b[i * 4 + 2] + d < -b[i * 4 + 3]) { v = 0; break; }
        if (on[i] !== v) { on[i] = v; changed = true; }
        count += v;
      }
      if (!changed) continue;
      c.shown = count;
      const far = (i: number) => (b[i * 4] - eye.x) ** 2 + (b[i * 4 + 1] - eye.y) ** 2 + (b[i * 4 + 2] - eye.z) ** 2, order: number[] = [];
      for (let i = 0; i < c.n; i++) if (on[i]) order.push(i);
      order.sort((i, j) => far(i) - far(j));
      for (const p of c.parts) {
        p.mesh.isVisible = count > 0;
        if (!count) continue;
        order.forEach((i, k) => { p.mtx.set(c.mtx.subarray(i * 16, i * 16 + 16), k * 16); p.pr.set(c.pr.subarray(i * 3, i * 3 + 3), k * 3); });
        p.mesh.thinInstanceCount = count;
        p.mesh.thinInstanceBufferUpdated('matrix'); p.mesh.thinInstanceBufferUpdated('probe');
      }
    }
  }

  update(dt: number, eye: Vector3, gen: ShadowGenerator | null, planes: Plane[]) {
    this.time += dt;
    this.show(planes, eye);
    if (this.horizon) { this.horizon.position.x = eye.x; this.horizon.position.z = eye.z; }
    const k = gen?.getTransformMatrix();
    for (const m of this.all) { m.setVector3('eye', eye); if (k) m.setMatrix('castMat', k); }
    for (const m of this.moving) m.setFloat('time', this.time);
  }

  plants(density: number) { for (const p of this.props) if (p.key === 'palm' || p.key === 'plant') p.limit = Math.ceil(p.n * density); }
  static v2 = Vector2;
}

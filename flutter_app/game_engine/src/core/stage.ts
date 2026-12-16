import { Color3, Color4, DefaultRenderingPipeline, DirectionalLight, Engine, FreeCamera, HavokPlugin, ImageProcessingConfiguration, Scene, ShadowGenerator, Vector3, Frustum, Matrix, type AbstractMesh, type Plane } from './babylon';
import HavokPhysics from '@babylonjs/havok';
import havokWasm from '@babylonjs/havok/lib/esm/HavokPhysics.wasm?url';
import type { Campus } from './campus';

export type Quality = 'low' | 'medium' | 'high' | 'ultra';
const Q: Record<Quality, { scale: number; msaa: number; bloom: boolean; shadow: number; people: number; plants: number; sharpen: boolean }> = {
  low: { scale: .62, msaa: 1, bloom: false, shadow: 0, people: .45, plants: .5, sharpen: false },
  medium: { scale: .82, msaa: 2, bloom: false, shadow: 1024, people: .75, plants: .8, sharpen: false },
  high: { scale: 1, msaa: 4, bloom: true, shadow: 1024, people: 1, plants: 1, sharpen: true },
  ultra: { scale: 1.35, msaa: 4, bloom: true, shadow: 1024, people: 1, plants: 1, sharpen: true },
};

export class Stage {
  engine: Engine;
  scene!: Scene;
  cam!: FreeCamera;
  sun!: DirectionalLight;
  pipe!: DefaultRenderingPipeline;
  shadow: ShadowGenerator | null = null;
  quality: Quality = 'medium';
  auto = true;
  adapt = 1;
  fps = 60;
  worst = 0;
  private slow = 0;
  private fast = 0;

  constructor(readonly canvas: HTMLCanvasElement) {
    this.engine = new Engine(canvas, false, { powerPreference: 'high-performance', preserveDrawingBuffer: false, stencil: false, audioEngine: false, alpha: false, doNotHandleContextLost: true }, false); // a lost picture reloads the page (game.ts), so no second copy of every texture is kept in memory
    if (this.engine.webGLVersion < 2) throw new Error('webgl2');
  }

  static guess(): Quality {
    const touch = matchMedia('(pointer:coarse)').matches, mem = (navigator as any).deviceMemory ?? 4, cores = navigator.hardwareConcurrency ?? 4;
    if (!touch) return mem >= 8 ? 'high' : 'medium';
    return mem <= 3 || cores <= 4 ? 'low' : mem >= 8 && cores >= 8 ? 'high' : 'medium';
  }

  async init() {
    const s = (this.scene = new Scene(this.engine, { useGeometryUniqueIdsMap: true, useMaterialMeshMap: true, useClonedMeshMap: true }));
    s.useRightHandedSystem = true;
    s.clearColor = new Color4(.7, .78, .86, 1);
    s.skipPointerMovePicking = true;
    s.autoClear = true;
    const hk = await HavokPhysics({ locateFile: () => havokWasm });
    s.enablePhysics(new Vector3(0, -9.81, 0), new HavokPlugin(true, hk));
    this.cam = new FreeCamera('cam', new Vector3(0, 2, 12), s);
    this.cam.minZ = .08; this.cam.maxZ = 620; this.cam.fov = .86;
    this.cam.inputs.clear();
    this.sun = new DirectionalLight('sun', new Vector3(.5, -.6, -.62), s);
    this.sun.diffuse = new Color3(1, .87, .68); this.sun.intensity = 4.6; this.sun.specular = new Color3(.6, .52, .4);
    this.pipe = new DefaultRenderingPipeline('pipe', true, s, [this.cam]);
    const ip = this.pipe.imageProcessing.imageProcessingConfiguration;
    ip.toneMappingEnabled = true; ip.toneMappingType = ImageProcessingConfiguration.TONEMAPPING_KHR_PBR_NEUTRAL;
    ip.exposure = 1.0; ip.contrast = 1.14; ip.vignetteEnabled = true; ip.vignetteWeight = 1.1; ip.vignetteStretch = .4; ip.vignetteColor = new Color4(.05, .03, 0, 0);
  }

  light(c: Campus) { this.sun.direction = c.sun.scale(-1); }

  set(q: Quality, c?: Campus) {
    this.quality = q;
    const o = Q[q], p = this.pipe;
    p.samples = o.msaa;
    p.fxaaEnabled = true;
    p.bloomEnabled = o.bloom;
    if (o.bloom) { p.bloomThreshold = .82; p.bloomWeight = .28; p.bloomKernel = 48; p.bloomScale = .5; }
    p.sharpenEnabled = o.sharpen;
    if (o.sharpen) { p.sharpen.edgeAmount = .18; p.sharpen.colorAmount = 1; }
    if (!o.shadow && this.shadow) { this.shadow.dispose(); this.shadow = null; }
    if (o.shadow && !this.shadow) {
      const g = new ShadowGenerator(o.shadow, this.sun);
      g.usePoissonSampling = false; g.bias = .004; g.normalBias = 0;
      this.sun.autoUpdateExtends = false; this.sun.autoCalcShadowZBounds = false;
      this.sun.orthoLeft = -13; this.sun.orthoRight = 13; this.sun.orthoTop = 13; this.sun.orthoBottom = -13; this.sun.shadowMinZ = 1; this.sun.shadowMaxZ = 60;
      this.shadow = g;
    }
    this.adapt = 1;
    this.resize();
    c?.shadows(this.shadow);
    c?.plants(o.plants);
  }
  get crowd() { return Q[this.quality].people; }

  resize() {
    const dpr = Math.min(devicePixelRatio || 1, 2) * Q[this.quality].scale * this.adapt;
    this.engine.setHardwareScalingLevel(1 / Math.max(.4, dpr));
    this.engine.resize();
  }

  private vp = new Matrix();
  private planes: Plane[] = Frustum.GetPlanes(Matrix.Identity());
  /** The edges of the picture for where the camera is right now. */
  frustum() { this.cam.getViewMatrix().multiplyToRef(this.cam.getProjectionMatrix(), this.vp); Frustum.GetPlanesToRef(this.vp, this.planes); return this.planes; }

  castFrom(p: Vector3, meshes: AbstractMesh[]) {
    if (!this.shadow) return;
    // Snap to shadow texels so edges do not swim while walking.
    const k = 26 / 1024 * 8;
    const c = new Vector3(Math.round(p.x / k) * k, p.y, Math.round(p.z / k) * k);
    this.sun.position = c.subtract(this.sun.direction.scale(30));
    const map = this.shadow.getShadowMap()!, old = map.renderList;
    if (!old || old.length !== meshes.length || old.some((m, i) => m !== meshes[i])) map.renderList = meshes;
  }

  /** Lowers the resolution a little when the device cannot keep up, and gives it back later. */
  tick(dt: number) {
    const f = 1 / Math.max(dt, .001);
    this.fps += (f - this.fps) * .04;
    if (!this.auto || document.hidden) return;
    if (this.fps < 27) { this.slow += dt; this.fast = 0; } else if (this.fps > 50) { this.fast += dt; this.slow = Math.max(0, this.slow - dt); } else { this.slow = 0; this.fast = 0; }
    if (this.slow > 2.5 && this.adapt > .6) { this.adapt = Math.max(.6, this.adapt - .12); this.slow = 0; this.resize(); }
    if (this.fast > 14 && this.adapt < 1) { this.adapt = Math.min(1, this.adapt + .08); this.fast = 0; this.resize(); }
  }
}

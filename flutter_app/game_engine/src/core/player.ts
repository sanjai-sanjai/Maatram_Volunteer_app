import { CharacterSupportedState, FreeCamera, PhysicsCharacterController, PhysicsRaycastResult, Scene, Vector3 } from './babylon';
import type { Input } from './input';
import { Person, ease, turn } from './people';

const DOWN = new Vector3(0, -1, 0), G = new Vector3(0, -9.81, 0);
const HALF = .86;

/** Third-person movement on a Havok capsule. */
export class Player {
  body: PhysicsCharacterController;
  vel = new Vector3();
  speed = 0;
  active = true;
  grounded = true;
  private safe = new Vector3();
  private safeT = 0;
  private stuck = 0;
  onLand: (v: number) => void = () => {};
  private air = 0;
  private slip = new Vector3();

  constructor(readonly who: Person, scene: Scene, at: Vector3, private others: () => Person[]) {
    this.body = new PhysicsCharacterController(at.add(new Vector3(0, HALF, 0)), { capsuleHeight: HALF * 2, capsuleRadius: .27 }, scene);
    this.body.maxSlopeCosine = Math.cos(.95);
    this.body.keepDistance = .03; this.body.keepContactTolerance = .06;
    this.safe.copyFrom(at);
    this.who.position.copyFrom(at);
  }

  place(p: Vector3, yaw?: number) {
    this.body.setPosition(p.add(new Vector3(0, HALF + .02, 0)));
    this.body.setVelocity(Vector3.Zero());
    this.vel.setAll(0); this.speed = 0;
    this.who.position.copyFrom(p);
    if (yaw !== undefined) { this.who.yaw = yaw; this.who.wantYaw = null; this.who.root.rotation.y = yaw; }
  }

  private blocked = 0;
  update(dt: number, input: Input, camYaw: number) {
    let [ix, iy] = this.active ? input.axis() : [0, 0];
    // RUN switched on with the joystick left alone: run straight ahead, where the camera looks (drag to steer)
    const auto = this.active && input.run && Math.hypot(ix, iy) < .05; if (auto) { ix = 0; iy = 1; }
    const mag = Math.hypot(ix, iy), w = this.who;
    const walk = 1.62, run = 4.1;
    const top = mag < .05 ? 0 : input.running ? run : walk * (.35 + .65 * mag);
    const a = camYaw + Math.atan2(-ix, iy); if (mag > .05) w.wantYaw = null;
    const steps = Math.min(4, Math.max(1, Math.ceil(dt / .0168))), h = Math.min(dt, .066) / steps;
    const others = this.others();
    for (let i = 0; i < steps; i++) { // a slow picture is several short steps, so the way walked does not depend on the frame rate
      this.speed += (top - this.speed) * ease(top > this.speed ? 5.5 : 9, h);
      if (mag > .05) { const d = Math.abs(Math.atan2(Math.sin(a - w.yaw), Math.cos(a - w.yaw))); w.yaw = turn(w.yaw, a, ease(d > 2 ? 9 : 8, h)); }
      const s = this.body.checkSupport(h, DOWN), on = s.supportedState === CharacterSupportedState.SUPPORTED;
      const fx = Math.sin(w.yaw) * this.speed, fz = Math.cos(w.yaw) * this.speed;
      if (on) {
        // follow the slope of the ground
        const n = s.averageSurfaceNormal, vy = n.y > .5 ? -(fx * n.x + fz * n.z) / n.y : 0;
        this.vel.set(fx, vy - .2, fz);
        if (this.air > .35) this.onLand(this.air);
        this.air = 0;
      } else { this.vel.x = fx; this.vel.z = fz; this.vel.y = Math.max(-14, this.vel.y + G.y * h); this.air += h; }
      this.slip.setAll(0);
      for (const o of others) {
        if (!o.visible) continue;
        const dx = this.body.getPosition().x - o.position.x, dz = this.body.getPosition().z - o.position.z, d = Math.hypot(dx, dz);
        if (d < .58 && d > .01 && Math.abs(o.position.y - w.position.y) < 1) { const k = ((.58 - d) / .58) * 3.2; this.slip.x += (dx / d) * k; this.slip.z += (dz / d) * k; }
      }
      this.vel.x += this.slip.x; this.vel.z += this.slip.z;
      this.body.setVelocity(this.vel);
      this.body.integrate(h, s, on ? Vector3.Zero() : G);
      this.grounded = on;
    }
    const p = this.body.getPosition(), was = w.position.clone();
    const y = p.y - HALF - .02;
    w.position.set(p.x, Math.abs(y - w.position.y) < .5 ? w.position.y + (y - w.position.y) * ease(18, dt) : y, p.z);
    const real = Math.hypot(w.position.x - was.x, w.position.z - was.z) / Math.max(dt, .001);
    // animation follows the distance really covered
    if (this.active) {
      if (real > .25 && this.speed > .2) { const r = real > 2.5; w.play(r ? 'run' : 'walk', Math.max(.5, Math.min(1.7, real / w.speedOf(r ? 'run' : 'walk')))); } else if (w.base === 'walk' || w.base === 'run') w.play('idle');
    }
    this.recover(dt, real);
    // running into a wall: stop instead of pushing against it
    this.blocked = auto && this.speed > 2 && real < .6 ? this.blocked + dt : 0; if (this.blocked > .5) { input.setRun(false); this.blocked = 0; }
    return real;
  }

  private recover(dt: number, real: number) {
    const p = this.who.position;
    if (p.y < -2.5 || !isFinite(p.x + p.y + p.z)) return this.place(this.safe);
    this.safeT += dt;
    if (this.grounded && this.safeT > 1.5 && real > .6) { this.safe.copyFrom(p); this.safeT = 0; }
    this.stuck = this.speed > 1 && real < .05 && this.air > .6 ? this.stuck + dt : 0;
    if (this.stuck > 1.5) { this.stuck = 0; this.place(this.safe); }
  }
  dispose() { this.body.dispose?.(); }
}

/** `glide`: seconds to fly from wherever the camera is to the start of the shot, instead of cutting. */
export interface Shot { from: Vector3; to?: Vector3; look: Vector3 | (() => Vector3); look2?: Vector3; fov?: number; sec?: number; glide?: number }

/** Follows the player, stays out of walls, and flies the cinematic shots. */
export class Chase {
  yaw = 0; pitch = .16; dist = 3.15;
  private d = 3.15;
  private idle = 9;
  private shot: Shot | null = null;
  private t = 0;
  private done: (() => void) | null = null;
  private look = new Vector3(0, 1.5, 0);
  private eye0 = new Vector3(); private look0 = new Vector3(); private fov0 = .7;
  private back = 1;
  private hit = new PhysicsRaycastResult();
  private ease = new Vector3();
  sway = 0;
  inverted = false;
  sens = 1;
  fov = .86;
  constructor(readonly cam: FreeCamera, private scene: Scene) {}

  get free() { return !this.shot; }
  play(s: Shot): Promise<void> {
    this.done?.();
    return new Promise((ok) => {
      const l = typeof s.look === 'function' ? s.look() : s.look;
      if (s.glide) { // start from the current view, looking the same way at the distance of the new target
        const c = this.cam.position, d = this.cam.getTarget().subtract(c); d.normalize();
        this.eye0.copyFrom(c); this.look0.copyFrom(c.add(d.scale(Math.max(1, Vector3.Distance(c, l))))); this.fov0 = this.cam.fov;
      }
      this.shot = s; this.t = 0; this.back = 0; this.done = ok; this.look.copyFrom(s.glide ? this.look0 : l); this.apply(0);
    });
  }
  release(cut = false) { const d = this.done; this.done = null; this.shot = null; this.back = cut ? 1 : 0; this.ease.copyFrom(this.cam.position); d?.(); }
  behind(p: Person) { this.yaw = p.yaw; this.pitch = .16; this.idle = 9; }

  private aim(eye: Vector3, to: Vector3) {
    this.cam.position.copyFrom(eye);
    this.cam.setTarget(to);
  }

  private apply(dt: number) {
    const s = this.shot!, sec = s.sec ?? 6;
    this.t += dt;
    const k = Math.min(1, this.t / sec), e = k * k * (3 - 2 * k), f = s.to ? Vector3.Lerp(s.from, s.to, e) : s.from.clone();
    f.y += Math.sin(this.t * .7) * .006; f.x += Math.sin(this.t * .53 + 1) * .006;
    const l = typeof s.look === 'function' ? s.look() : s.look2 ? Vector3.Lerp(s.look, s.look2, e) : s.look;
    if (s.glide && this.t < s.glide) { const g = this.t / s.glide, b = g * g * (3 - 2 * g); f.copyFrom(Vector3.Lerp(this.eye0, f, b)); f.y += Math.sin(Math.PI * b) * Math.min(.7, Vector3.Distance(this.eye0, f) * .25); /* rise over heads on the way */ this.look.copyFrom(Vector3.Lerp(this.look0, l, b)); this.cam.fov = this.fov0 + ((s.fov ?? .7) - this.fov0) * b; this.aim(f, this.look); return; }
    Vector3.LerpToRef(this.look, l, dt ? ease(5, dt) : 1, this.look);
    this.cam.fov = s.fov ?? .7;
    this.aim(f, this.look);
    if (k >= 1 && this.done) { const d = this.done; this.done = null; d(); }
  }

  update(dt: number, p: Person, input: Input, moving: number) {
    if (this.shot) return this.apply(dt);
    const [dx, dy] = input.look(), h = Math.max(320, innerHeight);
    if (dx || dy) { this.yaw -= (dx / h) * 3.4 * this.sens; this.pitch = Math.max(-.5, Math.min(1.05, this.pitch + (dy / h) * 2.4 * this.sens * (this.inverted ? -1 : 1))); this.idle = 0; } else this.idle += dt;
    if (input.zoom) { this.dist = Math.max(1.7, Math.min(5, this.dist + input.zoom * .25)); input.zoom = 0; }
    if (moving > .5 && this.idle > 1.6) {
      const d = Math.atan2(Math.sin(p.yaw - this.yaw), Math.cos(p.yaw - this.yaw));
      if (Math.abs(d) < 2.5) this.yaw = turn(this.yaw, p.yaw, ease(1.5 * Math.min(1, Math.abs(d) * 1.4), dt));
      this.pitch += (.16 - this.pitch) * ease(.8, dt);
    }
    const head = p.position.add(new Vector3(0, 1.5, 0)), cp = Math.cos(this.pitch);
    const dir = new Vector3(-Math.sin(this.yaw) * cp, Math.sin(this.pitch), -Math.cos(this.yaw) * cp), right = new Vector3(-Math.cos(this.yaw), 0, Math.sin(this.yaw));
    const at = head.add(right.scale(.32));
    const want = this.ray(head, at.add(dir.scale(this.dist)));
    this.d += (want * this.dist - this.d) * ease(want * this.dist < this.d ? 22 : 3.2, dt);
    const k = Math.max(.35, this.d), off = right.scale(.32 * Math.min(1, k / 1.6));
    const eye = head.add(off).add(dir.scale(k)), look = head.add(off).add(new Vector3(0, .05, 0)).subtract(dir.scale(4));
    this.back = Math.min(1, this.back + dt * 1.25);
    this.cam.fov = this.fov + (moving > 2.6 ? .07 : 0) * Math.min(1, moving / 4);
    if (this.back < 1) { const e = this.back * this.back * (3 - 2 * this.back); Vector3.LerpToRef(this.ease, eye, e, eye); }
    this.aim(eye, look);
    p.show(k > .62);
  }

  /** 0..1 of the way that is free between two points. */
  ray(a: Vector3, b: Vector3) {
    (this.scene.getPhysicsEngine() as unknown as { raycastToRef(a: Vector3, b: Vector3, r: PhysicsRaycastResult): void }).raycastToRef(a, b, this.hit);
    if (!this.hit.hasHit) return 1;
    const l = Vector3.Distance(a, b);
    return Math.max(.08, (Vector3.Distance(a, this.hit.hitPointWorld) - .22) / l);
  }
}

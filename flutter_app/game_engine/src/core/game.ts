import { LoadAssetContainerAsync, Matrix, Vector3, type AbstractMesh, type AssetContainer, type Plane } from './babylon';
import type { Bridge, Profile } from './bridge';
import { at, Campus, type CampusData } from './campus';
import { Input } from './input';
import { MapView } from './map';
import { along, length, Nav, type P2 } from './nav';
import type { Pack } from './pack';
import { tidyPerson } from './join';
import { letGo } from './pictures';
import { Motion, Person, ease } from './people';
import { Chase, Player } from './player';
import { Sound, type Bus } from './audio';
import { Stage, type Quality } from './stage';
import { el, esc, Hud, icon, q, sheet } from './ui';

export interface Line { who: string; ta: string; en: string; anim?: string; face?: string }
export interface Settings { quality: Quality; auto: boolean; subs: 'both' | 'ta' | 'off'; big: boolean; sens: number; invert: boolean; muted: boolean; vol: Record<Bus, number> }
export interface Goal { x: number; y: number; z?: number; label: string; r: number; act?: [string, string]; title?: string }
interface Walk { path: P2[]; i: number; speed: number; run: boolean; yaw?: number; ok: () => void }

/** Plan position of a person, and the yaw that faces a plan direction. */
export const plan = (p: Person): P2 => [p.position.x, -p.position.z];
export const N = Math.PI, SO = 0, EA = Math.PI / 2, WE = -Math.PI / 2;

export abstract class Game {
  stage: Stage; campus!: Campus; nav!: Nav; motion!: Motion; chase!: Chase; player!: Player; input!: Input; hud!: Hud; mapView!: MapView; sound: Sound;
  people = new Set<Person>();
  cast: Record<string, Person> = {};
  lines: Record<string, Line> = {};
  names: Record<string, string> = {};
  female = false;
  time = 0; paused = false; held = false; cinema = false;
  mates: Person[] = [];
  following = false;
  /** Stops the player's physics while a scene moves them. */
  freeze = false;
  settings: Settings;
  goal: (Goal & { ok: () => void; best: number }) | null = null;
  path: P2[] = [];
  private pathFor: object | null = null; private pathN = 0;
  onFrame: ((dt: number) => void) | null = null;
  onFar: ((kind: 'far' | 'way') => void) | null = null;
  maxPeople = 60;
  private boxes = new Map<string, Promise<AssetContainer>>();
  private timers: { t: number; ok: () => void }[] = [];
  private checks: { f: () => boolean; ok: () => void }[] = [];
  private walks = new Map<Person, Walk>();
  private trail: P2[] = [];
  private panel: HTMLElement | null = null;
  private advance: (() => void) | null = null;
  private replay: (() => void) | null = null;
  bars: HTMLElement; private fadeEl: HTMLElement;
  private pathT = 0; private hudT = 0; private stepT = 0; private nagT = 0;
  speaker: Person | null = null;
  labels: Record<string, string> = {};

  constructor(readonly pack: Pack, readonly bridge: Bridge, readonly profile: Profile, canvas: HTMLCanvasElement) {
    this.stage = new Stage(canvas); this.sound = new Sound(pack);
    const d: Settings = { quality: Stage.guess(), auto: true, subs: 'both', big: false, sens: 1, invert: false, muted: false, vol: { ...this.sound.vol } };
    let own: Partial<Settings> = {};
    try { own = JSON.parse(localStorage.getItem('mq.settings') ?? '{}'); } catch { own = {}; }
    this.settings = { ...d, ...own, vol: { ...d.vol, ...own.vol } };
    this.bars = el('<div class="bars" style="inset:0"></div>'); this.fadeEl = el('<div class="fade on"></div>');
  }

  async build(progress: (k: number) => void) {
    const s = this.stage; await s.init();
    this.campus = new Campus(s.scene, this.pack.json<CampusData>('world/campus.json'), this.pack);
    await this.campus.load((id, g, w, h) => this.paint(id, g, w, h)); progress(.6);
    s.light(this.campus); this.nav = new Nav(this.campus.data); this.motion = new Motion(this.pack.bytes('people/motion.bin')); this.pack.drop('people/motion.bin');
    this.chase = new Chase(s.cam, s.scene); this.mapView = new MapView(this.campus.data, this.labels);
    s.canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.pause(true, true); const m = sheet('The picture stopped', `<p>Your device took back its graphics memory. Your progress is saved.</p><div class="stack" style="margin-top:16px"><button class="btn gold" data-r>Load again</button></div>`, () => location.reload()); q('[data-r]', m.el).onclick = () => location.reload(); });
    addEventListener('resize', this.resize);
    document.addEventListener('visibilitychange', this.hide);
  }
  abstract paint(id: string, g: CanvasRenderingContext2D, w: number, h: number): void;
  private resize = () => { this.stage.resize(); this.brandBox = null; this.win = null; this.redraw(); };
  private win: [number, number] | null = null;
  private hide = () => { if (document.hidden) this.sleep(); else this.wake(); };
  private asleep = false;
  /** Another app, a phone call or a locked screen. */
  sleep() { if (this.paused) return; this.asleep = true; this.pause(true); }
  /** Back again: the player decides when the game goes on. */
  wake() { if (!this.asleep) { this.sound.pause(this.paused || this.held); return; } this.asleep = false; this.pause(false); this.woke(); }
  protected woke() {}

  box(kind: string) { let b = this.boxes.get(kind); if (!b) this.boxes.set(kind, (b = this.pack.address(`people/${kind}.glb`).then((u) => LoadAssetContainerAsync(u, this.stage.scene, { pluginExtension: '.glb' })).then((c) => { this.pack.drop(`people/${kind}.glb`); tidyPerson(c, this.stage.scene); letGo(c); return c; }))), b.catch(() => this.boxes.delete(kind)); /* a later try may work */ return b; }
  /** Nobody of this kind is coming back soon: gives the model and its pictures back. It can be asked for again at any time. */
  async unbox(kind: string) { const b = this.boxes.get(kind); if (!b || [...this.people].some((p) => p.kind === kind)) return; this.boxes.delete(kind); (await b).dispose(); }
  boxed(kind: string) { return this.boxes.has(kind); }
  async spawn(kind: string, x: number, y: number, yaw = 0, key?: string) {
    const p = new Person(kind, await this.box(kind), this.motion, this.stage.scene, this.campus);
    p.position.copyFrom(at(x, y, this.nav.height(x, y))); p.yaw = yaw; p.root.rotation.y = yaw; this.people.add(p); if (key) this.cast[key] = p; return p;
  }
  remove(p: Person) { this.walks.delete(p); this.people.delete(p); for (const k of Object.keys(this.cast)) if (this.cast[k] === p) delete this.cast[k]; p.dispose(); }
  put(p: Person, x: number, y: number, yaw?: number, z = this.nav.height(x, y)) {
    this.walks.get(p)?.ok(); this.walks.delete(p);
    if (this.player?.who === p) this.player.place(at(x, y, z), yaw); else { p.position.copyFrom(at(x, y, z)); if (yaw !== undefined) { p.yaw = yaw; p.wantYaw = null; } }
  }

  /* ---------- time ---------- */
  wait(sec: number) { return new Promise<void>((ok) => this.timers.push({ t: this.time + sec, ok })); }
  until(f: () => boolean) { return new Promise<void>((ok) => this.checks.push({ f, ok })); }
  async fade(on: boolean, sec = .7) { this.fadeEl.style.transitionDuration = sec + 's'; this.fadeEl.classList.toggle('on', on); await this.wait(sec + .05); }

  /** Steps follow the screen's own clock, which is steadier than the moment the script happens to run. */
  start() {
    const clock = () => (document.timeline?.currentTime as number | null) ?? performance.now(), touch = matchMedia('(pointer:coarse)').matches; let last = clock();
    this.stage.engine.runRenderLoop(() => {
      const now = clock(); if (touch && now - last < 10) return; // 120 Hz phones: an even 60 pictures a second keeps them cool, and so fast
      const dt = Math.min(.1, (now - last) / 1000); last = now; this.tick(dt);
    });
  }
  /** Prepares every shader and draws everything once while the loading screen is still up, so nothing stutters when it is first seen. */
  protected async warm() {
    const s = this.stage.scene; this.stage.castFrom(new Vector3(), [...this.people].flatMap((p) => p.casters)); await Promise.race([s.whenReadyAsync(), new Promise((ok) => setTimeout(ok, 15000))]);
    const off = s.meshes.filter((m) => m.isEnabled() && !m.alwaysSelectAsActiveMesh); for (const m of off) m.alwaysSelectAsActiveMesh = true;
    s.render(); for (const m of off) m.alwaysSelectAsActiveMesh = false;
  }

  private view?: Plane[];
  private still = 0;
  /** While the game is paused its last picture stays on the screen; only a change (size, quality) is drawn again. */
  redraw(frames = 3) { this.still = Math.max(this.still, frames); }
  private shade: { p: Person; d: number }[] = []; private cast3: AbstractMesh[] = [];
  private tick(real: number) {
    const dt = this.paused ? 0 : real, s = this.stage;
    if (this.paused && this.still-- <= 0) return;
    if (!this.paused) {
      if (!this.held) this.time += dt;
      if (this.timers.some((v) => v.t <= this.time)) for (const t of this.timers.filter((v) => v.t <= this.time)) { this.timers.splice(this.timers.indexOf(t), 1); t.ok(); }
      if (this.checks.length) for (const c of this.checks.filter((v) => v.f())) { this.checks.splice(this.checks.indexOf(c), 1); c.ok(); }
      this.sound.update();
      if (this.speaker) { const o = this.sound.lips(this.speaker.lips); this.speaker.synced = o >= 0; this.speaker.mouth = o >= 0 ? o : this.sound.level; }
      for (const [p, w] of this.walks) this.stepWalk(p, w, dt); // finished walks leave the list themselves
      let v = 0;
      if (this.player) { if (!this.freeze && !this.walks.has(this.player.who)) v = this.player.update(dt, this.input, this.chase.yaw); if (!this.cinema) this.leaveTrail(); if (this.following) this.follow(dt); this.steps(dt, v); }
      this.onFrame?.(dt);
      const eye = s.cam.position;
      const near = s.shadow ? 9 : 2.5; for (const p of this.people) p.update(dt, eye, this.view, near);
      if (this.player && !(this.freeze && this.chase.free)) this.chase.update(dt, this.player.who, this.input, v);
      this.hideBlockers();
      this.view = s.frustum(); for (const p of this.people) p.locate(this.view);
      this.campus.update(dt, eye, s.shadow, this.view);
      if (s.shadow) { // a full class would be drawn twice: only the people close by throw a moving shadow
        const c = this.focus(), far = s.quality === 'medium' ? 7 : 12, most = s.quality === 'medium' ? 8 : 14, l = this.shade, out = this.cast3; let n = 0;
        for (const p of this.people) { const d = p.visible ? Vector3.Distance(p.position, c) : far; if (d < far) { const e = (l[n] ??= { p, d }); e.p = p; e.d = d; n++; } }
        l.length = n; l.sort((x, y) => x.d - y.d); out.length = 0; for (let i = 0; i < n && i < most; i++) out.push(...l[i].p.casters);
        s.castFrom(c, out);
      }
    }
    s.scene.render();
    if (!this.paused) { s.tick(real); this.overlay(real); }
  }
  private focus() { return this.chase.free && this.player ? this.player.who.position : s3(this.stage.cam.position, this.stage.cam.getTarget().subtract(this.stage.cam.position).normalize()); }
  private blocked = new Set<Person>();
  private hideBlockers() {
    const c = this.stage.cam.position, me = this.player?.who.position;
    for (const p of this.people) {
      const flat = Math.hypot(c.x - p.position.x, c.z - p.position.z); let near = flat < (this.chase.free ? .85 : .5) && Math.abs(c.y - p.position.y - 1.2) < 1.2;
      if (!near && me && this.chase.free && p !== this.player.who && flat < 3.4) { const dx = me.x - c.x, dz = me.z - c.z, l = dx * dx + dz * dz, t = ((p.position.x - c.x) * dx + (p.position.z - c.z) * dz) / l; near = t > 0 && t < .8 && Math.hypot(c.x + dx * t - p.position.x, c.z + dz * t - p.position.z) < (this.blocked.has(p) ? .55 : .4); }
      if (p === this.player?.who && this.chase.free) continue;
      if (near && p.visible) { p.show(false); this.blocked.add(p); } else if (!near && this.blocked.has(p)) { p.show(true); this.blocked.delete(p); }
    }
  }
  private steps(dt: number, v: number) {
    if (v < .6 || !this.player.grounded) { this.stepT = .2; return; }
    this.stepT -= dt * (v > 2.5 ? 2.9 : 1.85);
    if (this.stepT <= 0) { this.stepT = 1; const y = -this.player.who.position.z, inside = this.player.who.position.y > .3 || (y < -9.5); void this.sound.play(inside ? 'step_floor' : 'step_dust', 'world', .55, .92 + Math.random() * .16); }
  }

  /* ---------- walking people ---------- */
  go(p: Person, x: number, y: number, o: { run?: boolean; yaw?: number; speed?: number; direct?: boolean } = {}) {
    this.walks.get(p)?.ok();
    const from = plan(p), path = o.direct ? [from, [x, y] as P2] : this.nav.path(from, [x, y]);
    if (path.length < 2) { if (o.yaw !== undefined) p.wantYaw = o.yaw; return Promise.resolve(); }
    return new Promise<void>((ok) => { p.wantYaw = null; this.walks.set(p, { path, i: 1, run: !!o.run, speed: o.speed ?? (o.run ? 3.2 : 1.42), yaw: o.yaw, ok }); });
  }
  walking(p: Person) { return this.walks.has(p); }
  private stepWalk(p: Person, w: Walk, dt: number) {
    const [tx, ty] = w.path[w.i], [x, y] = plan(p), dx = tx - x, dy = ty - y, d = Math.hypot(dx, dy), last = w.i === w.path.length - 1;
    if (d < (last ? .06 : .22)) { if (last) { this.walks.delete(p); p.play('idle'); if (w.yaw !== undefined) p.wantYaw = w.yaw; if (this.player?.who === p) this.player.place(p.position.clone(), p.yaw); w.ok(); } else w.i++; return; }
    const v = Math.min(w.speed, last ? Math.max(.5, d * 2.5) : w.speed), k = Math.min(1, (v * dt) / d);
    this.move(p, x + dx * k, y + dy * k, v, Math.atan2(dx, -dy), dt, w.run);
  }
  private move(p: Person, x: number, y: number, v: number, yaw: number, dt: number, run: boolean) {
    const h = this.nav.height(x, y);
    p.position.set(x, p.position.y + (h - p.position.y) * ease(9, dt), -y);
    const d = Math.atan2(Math.sin(yaw - p.yaw), Math.cos(yaw - p.yaw)); p.yaw += d * ease(7, dt); p.wantYaw = null;
    p.play(run ? 'run' : 'walk', Math.max(.45, v / p.speedOf(run ? 'run' : 'walk')));
  }
  private leaveTrail() { const p = plan(this.player.who), l = this.trail[this.trail.length - 1]; if (!l || Math.hypot(p[0] - l[0], p[1] - l[1]) > .3) { this.trail.push(p); if (this.trail.length > 260) this.trail.shift(); } }
  resetTrail() { this.trail = []; }
  private follow(dt: number) {
    const me = plan(this.player.who);
    this.mates.forEach((m, k) => {
      if (this.walks.has(m)) return;
      // two walk beside the player, two a little behind, so the view ahead stays free
      let need = [.55, .8, 1.9, 2.3][k % 4], spot: P2 | null = null, prev = me; const side = [1.15, -1.15, 1.25, -1.25][k % 4];
      for (let i = this.trail.length - 1; i >= 0 && !spot; i--) {
        const t = this.trail[i], d = Math.hypot(t[0] - prev[0], t[1] - prev[1]);
        if (d < need) { need -= d; prev = t; continue; }
        const nx = -(prev[1] - t[1]) / d, ny = (prev[0] - t[0]) / d; spot = t;
        for (const f of [1, .75, .5, -.5, .3]) { const s: P2 = [t[0] + nx * side * f, t[1] + ny * side * f]; if (this.nav.free(...s) && this.nav.clear(t, s)) { spot = s; break; } }
      }
      const [x, y] = plan(m);
      // give way when the player comes back towards us
      const px = x - me[0], py = y - me[1], pd = Math.hypot(px, py);
      if (pd < .75 && pd > .01) { const s: P2 = [x + (px / pd) * dt * 1.8, y + (py / pd) * dt * 1.8]; if (this.nav.free(...s)) { this.move(m, s[0], s[1], 1, m.yaw, dt, false); m.wantYaw = null; } return; }
      if (!spot) { if (m.base !== 'idle') m.play('idle'); m.lookAt = this.player.who.head(); return; }
      const dx = spot[0] - x, dy = spot[1] - y, d = Math.hypot(dx, dy), on = m.base === 'walk' || m.base === 'run';
      if (d > (on ? .12 : .7)) {
        const v = d > 3 ? 4.3 : Math.min(2.4, .9 + d * .85), kk = Math.min(1, (v * dt) / d), nx = x + dx * kk, ny = y + dy * kk;
        if (d > 6 && !this.nav.clear([x, y], spot)) { void this.go(m, spot[0], spot[1], { run: true, speed: 4.2 }); return; }
        this.move(m, nx, ny, v, Math.atan2(dx, -dy), dt, v > 2.7); m.lookAt = null;
      } else if (on) m.play('idle'); else m.lookAt = this.player.who.head();
    });
    this.nagT -= dt;
    if (this.goal && this.nagT <= 0 && !this.cinema) {
      const far = Math.min(...this.mates.map((m) => Math.hypot(m.position.x - me[0], -m.position.z - me[1]))), left = length(this.path);
      if (far > 11) { this.nagT = 22; this.onFar?.('far'); } else if (left > this.goal.best + 13) { this.nagT = 26; this.goal.best = left; this.onFar?.('way'); }
    }
  }

  /* ---------- goals ---------- */
  reach(g: Goal) { return new Promise<void>((ok) => { this.goal = { ...g, ok, best: 1e9 }; this.pathT = 0; }); }
  private wasNear = false;
  act = () => { const g = this.goal; if (g?.act && this.inReach() && !this.cinema && !this.paused) { this.goal = null; this.hud.action(null); g.ok(); } };
  private inReach() { const g = this.goal!, p = plan(this.player.who); return Math.hypot(g.x - p[0], g.y - p[1]) < g.r; }

  private namePos = [0, 0]; private brandBox: DOMRect | null = null;
  private edge: boolean | null = null; private markText: [HTMLElement, HTMLElement] | null = null;
  private overlay(dt: number) {
    if (!this.player || !this.hud) return;
    const me = plan(this.player.who), [w, h] = (this.win ??= [innerWidth, innerHeight]), cam = this.stage.cam, eng = this.stage.engine;
    const proj = (v: Vector3) => { const p = Vector3.Project(v, Matrix.IdentityReadOnly, this.stage.scene.getTransformMatrix(), cam.viewport.toGlobal(eng.getRenderWidth(), eng.getRenderHeight())); return [(p.x / eng.getRenderWidth()) * w, (p.y / eng.getRenderHeight()) * h, p.z]; };
    const n = this.hud.name, show = !this.cinema && !this.paused && this.player.who.visible;
    if (n.hidden === show) n.hidden = !show;
    if (show) { const p = proj(this.player.who.head().add(new Vector3(0, .34, 0))), k = Math.max(.75, Math.min(1.1, 3 / Vector3.Distance(cam.position, this.player.who.position))); this.namePos = [p[0], p[1]]; n.style.transform = `translate(${p[0].toFixed(1)}px,${p[1].toFixed(1)}px) translate(-50%,-100%) scale(${k.toFixed(2)})`; }
    const g = this.goal;
    if (g && !this.cinema) {
      this.pathT -= dt;
      if (this.pathT <= 0) { // twice a second the route follows the player; the whole campus is searched only after leaving it, and now and then
        this.pathT = .6; const known = this.pathFor === g && this.pathN++ < 8 ? along(this.nav, this.path, me) : null; if (!known) { this.pathFor = g; this.pathN = 0; }
        this.path = known ?? this.nav.path(me, [g.x, g.y]); g.best = Math.min(g.best, length(this.path));
      }
      const near = this.inReach();
      if (near && !this.wasNear && this.input.run) this.input.setRun(false); // just arrived: stop running
      this.wasNear = near;
      if (near && !g.act) { this.goal = null; g.ok(); return; }
      this.hud.action(near && g.act ? g.act[0] : null, g.act?.[1]);
      const p = proj(at(g.x, g.y, g.z ?? this.nav.height(g.x, g.y) + 2.25)), m = this.hud.mark; let [x, y] = p; const behind = p[2] > 1 || p[2] < 0;
      if (behind) { x = w - x; y = h * .75; } const off = behind || x < 40 || x > w - 40 || y < 40 || y > h - 60; x = Math.max(44, Math.min(w - 44, x)); y = Math.max(h * .3, Math.min(h * .72, y));
      if (show) { const [nx, ny] = this.namePos; if (Math.abs(x - nx) < 80 && y > ny - 78 && y < ny + 50) y = Math.max(h * .12, ny - 78); }
      { const r = this.brandBox ??= this.hud.root.querySelector('.brand')!.getBoundingClientRect(); if (r.width && y < r.bottom + 48 && x < r.right + 78) x = r.right + 78; } // never over the title
      if (m.hidden) m.hidden = false; if (off !== this.edge) { this.edge = off; m.classList.toggle('edge', off); } m.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px) translate(-50%,-50%)`;
      const d = length(this.path); const s = `${Math.max(1, Math.round(d))} m`; const c = (this.markText ??= [q('span', m), q('em', m)]); if (c[0].textContent !== s) c[0].textContent = s; const t = c[1]; if (t.textContent !== (g.title ?? '')) t.textContent = g.title ?? ''; this.hud.far(d);
    } else { if (!this.hud.mark.hidden) this.hud.mark.hidden = true; if (!g) { this.path = []; this.hud.far(null); } }
    this.hudT -= dt;
    if (!this.hud.root.hidden && this.hudT <= 0) { this.hudT = .066; this.mapView.small(this.hud.map, me[0], me[1], this.player.who.yaw, this.path, g ? [g.x, g.y] : null, this.mates.filter((m) => m.visible).map(plan), this.time); }
  }
  openMap() { this.pause(true); const m = sheet('Campus map', '<canvas style="max-width:100%;max-height:calc(100vh - 118*var(--u));height:auto;border-radius:14px;display:block;margin:0 auto"></canvas>', () => this.pause(false), true); this.mapView.large(q('canvas', m.el), ...plan(this.player.who), this.player.who.yaw, this.path, this.goal ? [this.goal.x, this.goal.y] : null, this.mates.map(plan)); }

  /* ---------- cinema and conversation ---------- */
  enter() { this.cinema = true; this.player && (this.player.active = false); this.input?.reset(); if (this.input) this.input.enabled = false; this.hud?.show(false); this.hud?.action(null); this.bars.classList.add('on'); if (this.player && !this.walks.has(this.player.who)) this.player.who.play('idle'); }
  leave(cut = false) { this.closeTalk(); this.cinema = false; this.bars.classList.remove('on'); this.chase.release(cut); for (const p of this.people) { p.lookAt = null; p.stopGesture(); if (p.face !== 'neutral') p.face = 'neutral'; } if (this.player) { this.player.active = true; this.input.enabled = true; this.hud.show(true); } }

  /** Portrait shot of one person, seen from the side of whoever they talk to. */
  shoot(p: Person, to?: Person, o: { dist?: number; side?: number; sec?: number; glide?: number } = {}) {
    const h = p.head(), a = to && to !== p ? Math.atan2(to.position.x - p.position.x, to.position.z - p.position.z) : p.yaw, dist = o.dist ?? 1.75;
    // try angles round the speaker: walls shorten a shot, and a person between camera and face spoils it
    const sd = o.side ?? 1, blocks = (v: Vector3) => [...this.people].some((x) => x !== p && x.visible && [x.head(), x.position.add(new Vector3(0, 1.1, 0))].some((q) => { const d = h.subtract(v), t = Math.max(0, Math.min(1, Vector3.Dot(q.subtract(v), d) / d.lengthSquared())); return t > .03 && t < .97 && Vector3.Distance(q, v.add(d.scale(t))) < .34; }));
    let best = { k: -2, v: new Vector3() };
    for (const off of [.42 * sd, -.42 * sd, .8 * sd, -.8 * sd, .12 * sd, -.12 * sd, 1.15 * sd, -1.15 * sd]) {
      const b = a + off, v0 = new Vector3(h.x + Math.sin(b) * dist, h.y + .04, h.z + Math.cos(b) * dist), k = this.chase.ray(h, v0), v = Vector3.Lerp(h, v0, Math.min(1, k)), score = Math.min(1, k) - (blocks(v) ? 1 : 0);
      if (score > best.k + .05) best = { k: score, v }; if (score >= .97) break;
    }
    const look = h.add(new Vector3(0, -.16, 0)), to2 = Vector3.Lerp(best.v, look, .09);
    void this.chase.play({ from: best.v, to: to2, look, fov: .6, sec: o.sec ?? 9, glide: o.glide });
  }
  shot(from: [number, number, number], look: [number, number, number], o: { to?: [number, number, number]; look2?: [number, number, number]; sec?: number; fov?: number } = {}) { return this.chase.play({ from: at(...from), look: at(...look), to: o.to && at(...o.to), look2: o.look2 && at(...o.look2), sec: o.sec ?? 5, fov: o.fov ?? .75 }); }

  private talkPanel() {
    if (this.panel) return this.panel;
    const p = (this.panel = el(`<section class="talk glass" aria-live="polite"><header><span></span><nav><button data-p aria-label="Hear it again">${icon('replay')}</button><button data-h aria-label="Pause the voice">${icon('pause')}</button><button data-n aria-label="Next">${icon('skip')}</button></nav></header><p></p><small></small></section>`));
    q('[data-n]', p).onclick = () => { this.hold(false); this.advance?.(); }; q('[data-p]', p).onclick = () => { this.hold(false); this.replay?.(); }; q('[data-h]', p).onclick = () => this.hold(!this.held);
    return p;
  }
  hold(on: boolean) { this.held = on; this.sound.pause(on); const b = this.panel && q('[data-h]', this.panel); if (b) { b.innerHTML = icon(on ? 'play' : 'pause'); b.setAttribute('aria-label', on ? 'Continue the voice' : 'Pause the voice'); } }
  closeTalk() { this.panel?.remove(); this.panel = null; if (this.held) this.hold(false); }
  voiceKey(id: string, who: string) { return id.replace('~', '_') + (who === 'player' ? (this.female ? '-f' : '-m') : ''); }
  line(id: string) { const k = this.female && this.lines[id + '~f'] ? id + '~f' : id; return { key: k, line: this.lines[k] ?? { who: '', ta: '…', en: '' } }; }

  private order: string[] | null = null; private lineN = 0;
  /** One spoken line: voice, lips, gesture, camera and subtitles. Continues by itself when the voice is missing. Resolves true when it was heard to the end. */
  async say(id: string, o: { to?: Person; cam?: boolean; who?: Person; muffled?: boolean; quiet?: boolean; still?: boolean; glide?: number; next?: string } = {}): Promise<boolean> {
    const { key, line } = this.line(id), p = o.who ?? (line.who === 'player' ? this.player?.who : this.cast[line.who]);
    if (p && !o.quiet) { if (line.face) p.face = line.face; if (line.anim && !o.still) { if (p.seated) void p.once(line.anim.replace('sit.', '')); else if (line.anim !== 'stand') void p.once(line.anim); } }
    const ears = p?.head(); for (const x of this.people) if (x !== p && ears && Vector3.Distance(x.position, p!.position) < 12 && (this.cinema || x === this.player?.who)) x.lookAt = ears; if (p && o.to) p.lookAt = o.to.head();
    if (p && this.cinema && o.cam !== false) this.shoot(p, o.to, { glide: o.glide });
    const box = this.talkPanel(), n = this.settings.subs; q('header span', box).textContent = line.who === 'narrator' ? '' : line.who === 'player' ? this.profile.name : this.names[line.who] ?? ''; q('p', box).textContent = n === 'off' ? '' : line.ta; q('small', box).textContent = n === 'both' ? line.en : ''; box.hidden = n === 'off' && !this.cinema;
    this.speaker = p ?? null; const mine = ++this.lineN; let skipped = false, again = true, voice = 0;
    this.order ??= Object.keys(this.lines).filter((k) => !k.includes('~')); const at0 = this.order.indexOf(id);
    this.sound.ahead([o.next, this.order[at0 + 1], this.order[at0 + 2]].filter((k, i, a): k is string => !!k && at0 >= 0 && a.indexOf(k) === i).slice(0, 2).map((k) => { const l = this.line(k); return this.voiceKey(l.key, l.line.who); }));
    while (again) {
      again = false;
      await new Promise<void>((ok) => {
        let over = false; const end = () => { if (!over) { over = true; ok(); } };
        this.advance = () => { skipped = true; end(); }; this.replay = () => { again = true; end(); };
        const heard = this.sound.say(this.voiceKey(key, line.who), 1, o.muffled); voice = this.sound.now; void heard.then(async (heard) => { if (over) return; await this.wait(heard ? .28 : Math.max(1.1, Math.min(9, line.ta.length * .062))); end(); });
      });
      this.sound.hush(voice);
    }
    if (p) { p.mouth = 0; p.synced = false; }
    if (mine === this.lineN) { this.advance = this.replay = null; this.speaker = null; if (!this.cinema) this.closeTalk(); } // otherwise a newer line is on the screen already
    return !skipped;
  }
  async talk(ids: string[], to?: Record<string, Person | undefined>) { for (const [i, id] of ids.entries()) await this.say(id, { next: ids[i + 1], to: to?.[this.line(id).line.who] }); this.closeTalk(); }

  /** Choices in the lower centre. Returns the index. */
  ask(title: string, options: string[], tried: Set<number> = new Set()): Promise<number> {
    this.closeTalk();
    return new Promise((ok) => {
      const b = el(`<div class="ask" role="group" aria-label="Choose what to say">${title ? `<h3 class="glass">${esc(title)}</h3>` : ''}${options.map((t, i) => `<button class="glass ${tried.has(i) ? 'tried' : ''}" data-i="${i}" style="animation-delay:${.08 + i * .07}s"><b>${'ABC'[i]}</b><span>${esc(t)}</span></button>`).join('')}</div>`);
      const key = (e: KeyboardEvent) => { const i = +e.key - 1; if (i >= 0 && i < options.length) pick(i); };
      const pick = (i: number) => { removeEventListener('keydown', key); b.remove(); void this.sound.play('tap', 'ui'); ok(i); };
      b.onclick = (e) => { const t = (e.target as HTMLElement).closest<HTMLElement>('[data-i]'); if (t) pick(+t.dataset.i!); }; addEventListener('keydown', key);
      q('button', b).focus({ preventScroll: true });
    });
  }

  /* ---------- settings and pause ---------- */
  applySettings(save = true) {
    const s = this.settings; this.sound.vol = { ...s.vol }; this.sound.muted = s.muted; this.sound.apply(); if (this.stage.scene) { this.stage.auto = s.auto; if (this.stage.quality !== s.quality || !this.ready) { this.stage.set(s.quality, this.campus); for (const p of this.people) p.thaw(); this.redraw(90); /* the new look is shown behind the settings */ } this.ready = true; }
    if (this.chase) { this.chase.sens = s.sens; this.chase.inverted = s.invert; } document.body.classList.toggle('bigtext', s.big); this.hud?.mute(s.muted);
    if (save) { localStorage.setItem('mq.settings', JSON.stringify(s)); this.bridge.send({ type: 'settings', settings: { ...s } as unknown as Record<string, unknown> }); }
  }
  private ready = false;
  openSettings(done?: () => void) {
    const s = this.settings, seg = (k: string, v: string, o: [string, string][]) => `<div class="seg" data-g="${k}" role="group">${o.map(([a, t]) => `<button data-v="${a}" aria-pressed="${a === v}">${t}</button>`).join('')}</div>`;
    const vol = (k: Bus, t: string) => `<div class="row"><label for="v-${k}">${t}</label><input id="v-${k}" type="range" min="0" max="1" step=".05" value="${s.vol[k]}" data-vol="${k}"></div>`;
    const m = sheet('Settings', `<div class="row"><span>Graphics</span>${seg('quality', s.quality, [['low', 'Low'], ['medium', 'Medium'], ['high', 'High'], ['ultra', 'Ultra']])}</div><div class="row"><span>Keep it smooth automatically</span>${seg('auto', String(s.auto), [['true', 'On'], ['false', 'Off']])}</div><div class="row"><span>Subtitles</span>${seg('subs', s.subs, [['both', 'Tamil + English'], ['ta', 'Tamil'], ['off', 'Off']])}</div><div class="row"><span>Text size</span>${seg('big', String(s.big), [['false', 'Normal'], ['true', 'Large']])}</div><div class="row"><span>Sound</span>${seg('muted', String(s.muted), [['false', 'On'], ['true', 'Off']])}</div>${vol('master', 'All sound')}${vol('voice', 'Voices')}${vol('music', 'Music')}${vol('world', 'School sounds')}${vol('ui', 'Buttons')}<div class="row"><label for="v-sens">Camera speed</label><input id="v-sens" type="range" min=".4" max="2" step=".1" value="${s.sens}"></div><div class="row"><span>Camera up and down</span>${seg('invert', String(s.invert), [['false', 'Normal'], ['true', 'Reversed']])}</div><p class="credit">Voices made with ElevenLabs. 3D by Babylon.js and Havok.</p>`, () => { this.applySettings(); done?.(); });
    m.el.addEventListener('click', (e) => { const b = (e.target as HTMLElement).closest<HTMLElement>('[data-v]'); if (!b) return; const g = b.parentElement!.dataset.g!, v = b.dataset.v!; (s as any)[g] = v === 'true' ? true : v === 'false' ? false : v; b.parentElement!.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', String(x === b))); this.applySettings(false); });
    m.el.addEventListener('input', (e) => { const t = e.target as HTMLInputElement; if (t.dataset.vol) s.vol[t.dataset.vol as Bus] = +t.value; else if (t.id === 'v-sens') s.sens = +t.value; this.applySettings(false); });
  }
  pause(on: boolean, silent = false) { if (on === this.paused) return; this.paused = on; this.redraw(); this.input?.reset(); this.sound.pause(on || this.held); if (!silent) this.bridge.send({ type: on ? 'paused' : 'resumed' }); }
  dispose() { removeEventListener('resize', this.resize); document.removeEventListener('visibilitychange', this.hide); this.stage.engine.stopRenderLoop(); this.input?.dispose(); this.sound.dispose(); for (const p of [...this.people]) this.remove(p); this.stage.scene?.dispose(); this.stage.engine.dispose(); this.pack.dispose(); }
}
const s3 = (p: Vector3, d: Vector3) => new Vector3(p.x + d.x * 4, 0, p.z + d.z * 4);

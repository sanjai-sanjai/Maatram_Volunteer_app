import { Matrix, Vector3 } from '../../core/babylon';
import type { PassInfo } from '../../core/bridge';
import { at } from '../../core/campus';
import { EA, Game, N, plan, SO, WE, type Script } from './deps';
import { Input } from '../../core/input';
import { ease, type Person } from '../../core/people';
import { Player } from '../../core/player';
import { newest, OBJECTIVES, Quest, rank, restore, fresh, score, SLIDES, type Character, type Save, type State } from '../../core/quest';
import { el, emblem, esc, Hud, icon, q, sheet, toast } from '../../core/ui';
import { art, bootScreen, drawSlide, paintSign, type Slide } from './paint';
import { halo, paper, pendrive } from './props';

const GAME = 'school_visit', LAND: [number, number] = [14, -10.6], TEAM: [number, number] = [-1.2, -4.2];
const HM_OUT: [number, number] = [-9.25, 47.75], B_OUT: [number, number] = [16.55, 47.75];
const INTRO = ['You are not just entering a school. You are entering a place filled with dreams, talent and untapped potential.', 'Through one meaningful conversation, you could help a student discover a future they never thought was possible.', 'Experience a Maatram School Visit, learn its responsibilities and discover the impact a volunteer can create.'];
const DONE: Record<(typeof OBJECTIVES)[number], string> = { team: 'Met the Maatram team', pendrive: 'Collected presentation materials', headmaster: 'Obtained Headmaster permission', teacher: 'Coordinated with the Class Teacher', slides: 'Delivered the awareness presentation', questions: 'Answered student questions', visit: 'Completed the School Visit professionally' };

export class SchoolVisit extends Game {
  quest!: Quest; slides: Slide[] = []; class: Person[] = []; private seat = new Map<Person, [number, number, number]>(); private walkers: Person[] = [];
  private drive!: ReturnType<typeof pendrive>; private inHand: Person | null = null; private frames = new Set<(dt: number) => void | boolean>(); private passWait: ((p: PassInfo) => void) | null = null; pass: PassInfo | null = null; private saveT = 0;
  labels = { library: 'Library', staff: 'Staff room', hm: 'Head-|master', office: 'Office', c12a: '12-A', c12b: '12-B', lab: 'Lab', c11a: '11-A', c11b: '11-B', complab: 'Computer lab', c10a: '10-A', c10b: '10-B', c9a: '9-A', c9b: '9-B', sci: 'Science lab', c8a: '8-A', c8b: '8-B' };
  names = { leader: 'Maatram Team Leader', member1: 'Maatram Team Member', member2: 'Maatram Team Member', member3: 'Maatram Team Member', hm: 'Headmaster', teacher: 'Class Teacher', girl: 'Student', girl2: 'Student', girl3: 'Student', boy: 'Student', boy2: 'Student', class: 'Students' };
  paint(id: string, g: CanvasRenderingContext2D, w: number, h: number) { paintSign(id, g, w, h); }
  get s() { return this.quest.save; }
  private get key() { return `mq.${GAME}.${this.profile.key}`; }

  /* ---------- loading ---------- */
  async boot(progress: (k: number) => void) {
    const img = async (k: string, p: string) => { if (!this.pack.has(p)) return; const i = new Image(); i.src = this.pack.url(p); await i.decode().catch(() => undefined); if (i.width) art[k] = i; };
    await Promise.all(['MuktaMalar 600', 'x'].map(() => document.fonts.ready)); await Promise.all(['400 20px Mukta', '600 20px Mukta', '800 20px Mukta', '400 20px Pop', '500 20px Pop', '600 20px Pop', '700 20px Pop'].map((f) => document.fonts.load(f, 'அA')));
    this.slides = this.pack.json<{ slides: Slide[] }>('slides.json').slides;
    this.lines = this.pack.has('script.json') ? this.pack.json<Script>('script.json').lines : {};
    await Promise.all([img('logo', 'ui/logo.png'), img('logoLight', 'ui/logo_light.png'), ...this.slides.filter((s) => s.image).map((s) => img(s.image!, `slides/${s.image}.webp`))]); progress(.1);
    await this.build((k) => progress(.1 + k * .5));
    const sc = this.stage.scene, d = this.campus.data.places; this.campus.setHmDoor(0); this.drive = pendrive(sc);
    const old = this.stored(), me = old && rank(old.state) > 0 ? [old.char === 'female' ? 'player_f' : 'player_m'] : ['player_m', 'player_f']; // a saved game needs only the volunteer who was chosen
    await Promise.all([...me, 'leader', 'member1', 'member2', 'member3', 'hm', 'teacher', 'boy1', 'boy2', 'boy3', 'girl1', 'girl2', 'girl3'].map((k) => this.box(k))); progress(.85);
    for (const [k, i] of [['leader', 0], ['member1', 1], ['member2', 2], ['member3', 3]] as const) { const a = -1.15 + i * .75; await this.spawn(k, TEAM[0] + Math.sin(a) * 1.15 - .3, TEAM[1] + Math.cos(a) * .75, EA, k); }
    this.mates = ['leader', 'member1', 'member2', 'member3'].map((k) => this.cast[k]);
    const hm = await this.spawn('hm', d.hmseat[0], d.hmseat[1], SO, 'hm'); hm.seated = true; hm.play('sit'); await this.spawn('teacher', d.teacher[0], d.teacher[1], EA, 'teacher');
    await this.fillClass(); await this.life();
    this.onFrame = (dt) => { this.frames.forEach((f) => { if (f(dt) === false) this.frames.delete(f); }); if (this.inHand) { const h = this.inHand.hand('R'); this.drive.position.copyFrom(h); this.drive.rotation.set(.2, this.inHand.yaw + 1.2, .3); } this.cull(); this.saveT += dt; if (this.saveT > 8 && !this.cinema && this.player && this.quest) { this.saveT = 0; this.keepPlace(); } };
    this.onFar = (k) => { void this.aside(k === 'far' ? 'follow.far' : 'follow.way'); };
    this.bridge.on = (m) => { if (m.type === 'pause') this.sleep(); else if (m.type === 'resume') this.wake(); else if (m.type === 'back') this.back(); else if (m.type === 'pass') { this.pass = m.pass; this.passWait?.(m.pass); } else if (m.type === 'dispose') this.dispose(); };
    this.pass = this.profile.pass ?? null; progress(1);
  }
  private async fillClass() {
    const seats = this.campus.data.places.seats as [number, number, number][], named: Record<number, string> = { 1: 'girl', 6: 'boy', 4: 'girl2', 9: 'boy2', 3: 'girl3' }, kind: Record<string, string> = { girl: 'girl1', boy: 'boy1', girl2: 'girl2', boy2: 'boy2', girl3: 'girl3' };
    const n = Math.max(9, Math.round(seats.length * this.stageCrowd())), order = [1, 6, 4, 9, 3, ...seats.map((_, i) => i).filter((i) => !named[i])].slice(0, n), other = ['boy3', 'girl1', 'boy1', 'girl3', 'boy2', 'girl2'];
    for (const [j, i] of order.entries()) { const [x, y, z] = seats[i], p = await this.spawn(named[i] ? kind[named[i]] : other[j % 6], x, y, WE, named[i]); p.position.y = z; p.seated = true; p.rate = .85 + (j * .07) % .3; p.play(['sit', 'sit.look', 'sit', 'sit.relax'][j % 4]); this.seat.set(p, seats[i]); this.class.push(p); }
  }
  private stageCrowd() { return { low: .75, medium: .85, high: 1, ultra: 1 }[this.settings.quality]; }
  /** Pupils who walk, talk and sit around the campus. */
  private async life() {
    const W: [number, number, number][][] = [[[-5, 9, 0], [-14, 30, 4], [-29, 44, 0], [-20, 47.6, 3]], [[9, 10, 2], [7, 36, 0], [26, 47.6, 3], [12, 41, 0]], [[-22, 10, 2], [-31.4, 20, 2], [-31.4, 40, 0]], [[31.4, 12, 3], [31.4, 42, 2], [14, 43, 0]], [[-6, 44.5, 5], [6, 44.5, 2], [1.5, 30, 0]], [[22, 12, 2], [12, 20, 4], [24, 34, 2]]];
    const kinds = ['boy1', 'girl2', 'boy3', 'girl1', 'boy2', 'girl3'], n = this.settings.quality === 'low' ? 3 : 6;
    for (let i = 0; i < n; i++) { const r = W[i], p = await this.spawn(kinds[i], r[0][0], r[0][1]); this.walkers.push(p); void (async () => { for (let k = 1; ; k++) { const [x, y, t] = r[k % r.length]; await this.go(p, x, y, { speed: 1.15 + i * .06 }); p.play(i % 2 ? 'idle' : 'look'); await this.wait(.4 + t); } })(); }
    const ring = this.campus.data.places.ring as number[]; for (const [i, a] of [3.6, 4.15, 2.2].entries()) { const p = await this.spawn(['girl2', 'girl3', 'boy1'][i], 0, 0), yaw = Math.atan2(Math.cos(a), -Math.sin(a)); p.seated = true; p.play(['sit', 'sit.relax', 'sit.look'][i]); p.position.copyFrom(at(ring[0] + Math.cos(a) * (ring[2] - .22), ring[1] + Math.sin(a) * (ring[2] - .22), ring[3] - .47)); p.yaw = yaw; this.walkers.push(p); if (i < 2) { const o = i ? -1 : 1; p.yaw += o * .25; } }
  }
  private hiddenAll = false;
  private cull() { const c = this.stage.cam.position, inR = !this.hiddenAll && Math.hypot(c.x - 20, -c.z - 52) < 26; for (const p of this.class) if (p.visible !== inR && !this.yearShow.has(p)) p.show(inR); const hm = this.cast.hm, hv = !this.hiddenAll && Math.hypot(c.x + 11, -c.z - 52) < 20; if (hm && hm.visible !== hv && !this.yearShow.has(hm)) hm.show(hv); const t = this.cast.teacher; if (t && t.visible !== inR && !this.yearShow.has(t)) t.show(inR); }
  private yearShow = new Set<Person>();

  /* ---------- menu ---------- */
  private save = (s: Save) => { try { localStorage.setItem(this.key, JSON.stringify(s)); } catch (e) { console.warn('Progress could not be kept on this device', e); } this.bridge.send({ type: 'checkpoint', save: s, score: score(s) }); };
  private keepPlace() { const p = plan(this.player.who); this.s.pos = [p[0], p[1], this.player.who.yaw, 0]; try { localStorage.setItem(this.key, JSON.stringify(this.s)); } catch { /* the next checkpoint tries again */ } }
  private stored() { let l: unknown = null; try { l = JSON.parse(localStorage.getItem(this.key) ?? 'null'); } catch { l = null; } return newest(restore(l, GAME), restore(this.profile.save, GAME)); }

  async menu() {
    const old = this.stored(), can = old && rank(old.state) > 0; this.hiddenAll = false; let alive = true;
    this.applySettings(false); await this.warm(); this.start(); void this.fade(false, 1.2);
    const cam = this.stage.cam; let t = 0; const orbit = (dt: number) => { if (!alive) return false; t += dt; const k = Math.sin(t * .045); cam.fov = .82; cam.position.copyFrom(at(3.4 + k * 2.6, -11.6 + Math.cos(t * .03) * 1.1, 2.15 + Math.sin(t * .07) * .3)); cam.setTarget(at(-2.6 + k * .9, 8, 2.75)); return true; }; this.frames.add(orbit);
    const m = el(`<section class="menu"><div><small class="k">MAATRAM VOLUNTEER ADVENTURES</small><h1>School Visit</h1><h2>THE JOURNEY OF HOPE</h2><p class="tag">One Visit. One Conversation. A Lifetime of Possibilities.</p><blockquote></blockquote><nav>${can ? `<button class="btn gold" data-go="continue">${icon('play')}Continue Adventure</button><button class="btn line" data-go="new">${icon('replay')}Start again</button>` : `<button class="btn gold" data-go="new">${icon('play')}Start Adventure</button>`}<span class="dur">${icon('clock')}About 20 minutes</span></nav></div></section>`);
    const c = el(`<div class="corner"><button class="round" data-a="sound" aria-label="Sound">${icon(this.settings.muted ? 'mute' : 'sound')}</button><button class="round" data-a="gear" aria-label="Settings">${icon('gear')}</button><button class="round" data-a="close" aria-label="Back to the app">${icon('close')}</button></div>`);
    const b = q('blockquote', m); let i = 0; const turn = () => { b.textContent = INTRO[i++ % 3]; b.style.animation = 'none'; void b.offsetWidth; b.style.animation = ''; }; turn(); const iv = setInterval(turn, 7000);
    const wake = () => { this.sound.start(); this.sound.apply(); void this.sound.loop('music', 'm_hope', .9); void this.sound.loop('air', 'a_school', .7); }; m.addEventListener('pointerdown', wake, { once: true }); c.addEventListener('pointerdown', wake, { once: true });
    q('[data-a=gear]', c).onclick = () => this.openSettings(() => { q('[data-a=sound]', c).innerHTML = icon(this.settings.muted ? 'mute' : 'sound'); }); q('[data-a=close]', c).onclick = () => this.exit(); q('[data-a=sound]', c).onclick = (e) => { this.settings.muted = !this.settings.muted; this.applySettings(); (e.currentTarget as HTMLElement).innerHTML = icon(this.settings.muted ? 'mute' : 'sound'); };
    this.onBack = () => this.exit();
    const go = await new Promise<string>((ok) => m.addEventListener('click', (e) => { const g = (e.target as HTMLElement).closest<HTMLElement>('[data-go]')?.dataset.go; if (!g) return; if (g === 'new' && can) { this.confirmRestart(() => ok('new')); return; } ok(g); }));
    wake(); void this.sound.play('tap', 'ui'); clearInterval(iv); alive = false; m.remove(); c.remove(); this.onBack = null;
    this.quest = new Quest(go === 'continue' ? old! : fresh(GAME), this.save);
    if (go === 'new') { await this.pick(); this.quest.to('CHARACTER_SELECTED'); } else await this.fade(true, .4);
    await this.enterWorld(); void this.run();
  }
  private confirmRestart(yes: () => void) { const s = sheet('Start again?', `<p>Your progress in this adventure starts from the beginning. Achievements and your Priority Pass stay as they are.</p><div class="stack" style="margin-top:16px"><button class="btn gold" data-y>Start from the beginning</button><button class="btn line" data-no>Keep my progress</button></div>`); q('[data-y]', s.el).onclick = () => { s.close(); this.bridge.send({ type: 'restart' }); yes(); }; q('[data-no]', s.el).onclick = s.close; }

  private async pick() {
    const wait = !this.boxed('player_m') || !this.boxed('player_f'); if (wait) await this.fade(true, .25);
    const X = [-1.02, 1.02], y = -5.2, ppl = [await this.spawn('player_m', X[0], y, SO), await this.spawn('player_f', X[1], y, SO)], ring = halo(this.stage.scene); if (wait) void this.fade(false, .5); let sel: Character = 'male', alive = true; const spin = [0, 0]; this.mates.forEach((m) => m.show(false));
    const u = el(`<section class="pick" role="radiogroup" aria-label="Choose your character"><header><h1>CHOOSE YOUR CHARACTER</h1><p>Select the volunteer you want to play as during this School Visit adventure.</p></header><div class="opt m" role="radio" tabindex="0" aria-checked="true" data-c="male"><span>Male Volunteer</span></div><div class="opt f" role="radio" tabindex="0" aria-checked="false" data-c="female"><span>Female Volunteer</span></div><footer><button class="btn gold" data-ok>Continue</button></footer></section>`);
    const cam = this.stage.cam; let k = 0; this.frames.add((dt) => { if (!alive) return false; k += (((sel === 'male' ? -1 : 1) * .16) - k) * ease(4, dt); cam.fov = .52; cam.position.copyFrom(at(k, y - 4.9, 1.2)); cam.setTarget(at(k * .6, y, .98)); ppl.forEach((p, i) => { p.yaw = SO + spin[i]; p.lookAt = Math.abs(spin[i]) < .7 ? cam.position : null; }); const a = ppl[sel === 'male' ? 0 : 1]; const en = this.stage.engine, W = en.getRenderWidth(); ppl.forEach((p, i) => { const o = u.children[i + 1] as HTMLElement, x = Vector3.Project(p.position.add(new Vector3(0, .9, 0)), Matrix.IdentityReadOnly, this.stage.scene.getTransformMatrix(), cam.viewport.toGlobal(W, en.getRenderHeight())).x / W; o.style.left = `${(x * 100).toFixed(2)}%`; }); ring.position.set(a.position.x, a.position.y + .03, a.position.z); ring.scaling.setAll(1 + Math.sin(this.time * 3) * .03); return true; });
    const set = (c: Character) => { if (c !== sel) void this.sound.play('tap', 'ui'); sel = c; u.querySelectorAll('.opt').forEach((o) => o.setAttribute('aria-checked', String((o as HTMLElement).dataset.c === c))); void ppl[c === 'male' ? 0 : 1].once('wave'); };
    u.querySelectorAll<HTMLElement>('.opt').forEach((o, i) => { let x = 0, down = false, moved = 0; o.onpointerdown = (e) => { down = true; moved = 0; x = e.clientX; o.setPointerCapture(e.pointerId); }; o.onpointermove = (e) => { if (down) { spin[i] += (e.clientX - x) * .012; moved += Math.abs(e.clientX - x); x = e.clientX; } }; o.onpointerup = () => { down = false; if (moved < 8) set(o.dataset.c as Character); }; o.onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') set(o.dataset.c as Character); if (e.key === 'ArrowRight') spin[i] += .4; if (e.key === 'ArrowLeft') spin[i] -= .4; }; });
    await new Promise<void>((ok) => { q('[data-ok]', u).onclick = () => ok(); }); void this.sound.play('select', 'ui'); this.s.char = sel; this.bridge.send({ type: 'character', value: sel }); await this.fade(true); alive = false; u.remove(); ring.dispose(); ppl.forEach((p) => this.remove(p)); void this.unbox(sel === 'male' ? 'player_f' : 'player_m'); this.mates.forEach((m) => m.show(true));
  }

  private async enterWorld() {
    this.female = this.s.char === 'female'; const who = await this.spawn(this.female ? 'player_f' : 'player_m', ...LAND, WE, 'player'), face = this.profile.photo ?? (this.pack.has(`ui/face_${this.s.char}.webp`) ? this.pack.url(`ui/face_${this.s.char}.webp`) : '');
    this.hud = new Hud('School Visit', this.profile.name, face); this.input = new Input(this.stage.canvas, this.hud.stick, this.hud.knob, this.hud.run); this.input.onAction = () => this.act(); this.input.onPause = () => this.pauseMenu();
    this.player = new Player(who, this.stage.scene, at(...LAND, .12), () => [...this.people].filter((p) => p !== who && p.visible && !p.seated)); this.player.onLand = (t) => { if (t > .4) void this.sound.play('land', 'world', .6); };
    this.hud.on = { act: () => this.act(), map: () => this.openMap(), bag: () => this.bag(), list: () => this.missionSheet(), gear: () => { this.pause(true); this.openSettings(() => this.pause(false)); }, pause: () => this.pauseMenu(), sound: () => { this.settings.muted = !this.settings.muted; this.applySettings(); } };
    this.hud.mute(this.settings.muted); this.onBack = () => this.pauseMenu();
  }

  /* ---------- pause, bag, mission ---------- */
  private onBack: (() => void) | null = null;
  private back() { const s = document.querySelector<HTMLElement>('.sheet:last-of-type [data-x]'); if (s) s.click(); else if (this.onBack) this.onBack(); else this.exit(); }
  exit() { this.bridge.send({ type: 'exit' }); if (!this.bridge.embedded) { if (history.length > 1) history.back(); else location.reload(); } }
  protected woke() { if (this.player && this.quest && this.s.state !== 'MISSION_COMPLETED' && this.s.state !== 'PRIORITY_PASS_REQUESTED') this.pauseMenu(); }
  private pauseMenu() {
    if (this.paused || document.querySelector('.sheet')) return; this.pause(true); let again = true;
    const m = sheet('Paused', `<div class="stack"><button class="btn gold" data-k="go">${icon('play')}Continue</button><button class="btn line" data-k="set">${icon('gear')}Settings</button><button class="btn line" data-k="new">${icon('replay')}Restart adventure</button><button class="btn line" data-k="out">${icon('door')}Save and leave</button></div><p style="color:var(--mut);margin-top:14px;font-size:.9em">Your progress is saved at every step.</p>`, () => { if (again) this.pause(false); });
    m.el.addEventListener('click', (e) => { const k = (e.target as HTMLElement).closest<HTMLElement>('[data-k]')?.dataset.k; if (k === 'go') m.close(); if (k === 'set') { again = false; m.close(); this.openSettings(() => this.pause(false)); } if (k === 'new') this.confirmRestart(() => { localStorage.setItem(this.key, JSON.stringify(fresh(GAME))); location.reload(); }); if (k === 'out') this.exit(); });
  }
  private bag() { this.pause(true); const has = this.s.bag.includes('pendrive'); sheet('Your bag', has ? `<div class="row"><span style="font-size:2.4em;color:#ffd667">${icon('usb')}</span><div style="flex:1"><b>Maatram presentation pendrive</b><p style="color:var(--mut)">Connect it to the smart screen in Class 12-B.</p></div></div>` : `<p>${this.s.plugged ? 'The pendrive is connected to the smart screen.' : 'Your bag is empty. The team will give you the presentation pendrive.'}</p>`, () => this.pause(false)); }
  private missionSheet() { this.pause(true); sheet('Your mission', `<ul style="list-style:none;padding:0" class="stack">${OBJECTIVES.map((o) => { const d = this.s.done.includes(o); return `<li style="display:flex;gap:10px;align-items:center;${d ? '' : 'opacity:.6'}"><span style="color:#ffd667;font-size:1.3em">${icon(d ? 'check' : 'star')}</span>${DONE[o]}</li>`; }).join('')}</ul>`, () => this.pause(false)); this.hud.again(); }
  private async aside(id: string) { if (this.cinema || !this.lines[id]) return; await this.say(id, { cam: false }); }
  private tell(id: string) { if (this.lines[id]) void this.say(id, { cam: false }); }

  /* ---------- the story ---------- */
  async run() {
    await this.setup(this.s.state);
    const step: Partial<Record<State, () => Promise<void>>> = { CHARACTER_SELECTED: () => this.sky(), INTRO_COMPLETED: () => this.findTeam(), TEAM_LOCATED: () => this.team(), TEAM_DIALOGUE_COMPLETED: () => this.handover(), PENDRIVE_COLLECTED: () => this.enterSchool(), SCHOOL_ENTERED: () => this.findHm(), HEADMASTER_LOCATED: () => this.headmaster(), HEADMASTER_PERMISSION_GRANTED: () => this.findClass(), CLASSROOM_LOCATED: () => this.teacher(), TEACHER_PERMISSION_GRANTED: () => this.toStage(), PRESENTATION_SETUP: () => this.plugIn(), PENDRIVE_CONNECTED: () => this.openDeck(), PRESENTATION_IN_PROGRESS: () => this.present(), PRESENTATION_COMPLETED: () => this.questions(), STUDENT_QA_COMPLETED: () => this.collect(), PENDRIVE_RECOLLECTED: () => this.thank(), SCHOOL_VISIT_COMPLETED: () => this.leaveSchool(), SCHOOL_EXITED: () => this.yearLater(), IMPACT_CINEMATIC_COMPLETED: async () => { this.quest.finish('visit'); this.s.completed ??= new Date().toISOString(); this.quest.to('MISSION_COMPLETED'); } };
    for (;;) { const f = step[this.s.state]; if (!f) break; const was = this.s.state; await f(); if (this.s.state === was) throw new Error('The mission stopped at ' + was); }
    await this.finale();
  }

  /** Puts everybody where this part of the story begins, so a saved game continues cleanly. */
  private async setup(s: State) {
    const r = rank(s), R = (x: State) => rank(x), p = this.player, line = (x: number, y: number, dx: number, dy: number) => this.mates.forEach((m, i) => this.put(m, x + dx * i, y + dy * i, N)); this.campus.setHmDoor(r >= R('HEADMASTER_LOCATED') ? 1 : 0);
    const roam = (x: number, y: number, yaw: number) => { const o = this.s.pos, ok = o && this.nav.free(o[0], o[1]) && Math.hypot(o[0] - x, o[1] - y) < 90; this.put(p.who, ok ? o![0] : x, ok ? o![1] : y, ok ? o![2] : yaw); };
    void this.sound.loop('air', 'a_school', .8); if (r <= R('CHARACTER_SELECTED')) return;
    if (r < R('SCHOOL_ENTERED')) { if (r > R('INTRO_COMPLETED')) this.put(p.who, TEAM[0] + 1.6, TEAM[1] - .3, WE); else roam(...LAND, WE); }
    else if (r === R('SCHOOL_ENTERED')) { roam(0, 7, N); const [x, y] = plan(p.who); line(x - .9, y, -.1, -.9); this.settle(); }
    else if (r === R('HEADMASTER_LOCATED')) { this.put(p.who, -12, 51.2, N); this.hmSpots(true); }
    else if (r === R('HEADMASTER_PERMISSION_GRANTED')) { roam(-8, 47.4, EA); const [x, y] = plan(p.who); line(x - 1, y, -.9, 0); this.settle(); }
    else if (r === R('CLASSROOM_LOCATED')) { this.put(p.who, 16.6, 47.6, N); line(15.2, 47.5, -.9, 0); this.settle(); }
    else if (r < R('SCHOOL_EXITED')) { this.put(p.who, 18.15, 50.1, N); this.classSpots(); if (r === R('SCHOOL_VISIT_COMPLETED')) this.settle(); if (this.s.plugged) this.showSlide(this.s.slide); }
    else { this.put(p.who, 0, -6, N); this.mates.forEach((m, i) => this.put(m, -1.5 + i, -7, N)); }
    this.resetTrail(); this.following = r >= R('SCHOOL_ENTERED') && (r <= R('SCHOOL_ENTERED') || r === R('HEADMASTER_PERMISSION_GRANTED') || r === R('SCHOOL_VISIT_COMPLETED')); this.chase.behind(p.who); this.leave(true); this.music(r); await this.fade(false);
  }
  private settle() { this.mates.forEach((m) => { const [x, y] = this.nav.near(...plan(m)); this.put(m, x, y); }); }
  private music(r: number) { void this.sound.loop('music', r < rank('SCHOOL_ENTERED') ? 'm_hope' : r >= rank('PRESENTATION_IN_PROGRESS') && r < rank('PENDRIVE_RECOLLECTED') ? 'm_class' : r >= rank('SCHOOL_EXITED') ? 'm_heart' : 'm_walk', r >= rank('CLASSROOM_LOCATED') && r < rank('SCHOOL_VISIT_COMPLETED') ? .45 : .7, 3); }
  private hmSpots(now = false) { const spots: [number, number, number][] = [[-10.2, 51.1, N], [-13.6, 51.2, N - .3], [-10.0, 50.0, N], [-12.9, 50.0, N]]; return Promise.all(this.mates.map((m, i) => { const [x, y, a] = spots[i]; if (now) { this.put(m, x, y, a); return; } return this.go(m, x, y, { yaw: a, speed: 1.5 }); })); }
  private classSpots(now = true) { const s = this.campus.data.places.team12b as [number, number][]; return Promise.all(this.mates.map((m, i) => { if (now) { this.put(m, s[i][0], s[i][1], N); return; } return this.go(m, s[i][0], s[i][1], { yaw: N, speed: 1.5 }); })); }
  private mission(title: string, text: string, ic: string, kicker = 'NEW OBJECTIVE') { this.hud.objective(kicker, title, text, ic); void this.sound.play('objective', 'ui', .8); }

  /** Opening: a drone flies over the school, comes down to the volunteer at the gate road, holds a close-up, then they set off. */
  private async sky() {
    const who = this.player.who, cam = this.stage.cam, [lx, ly] = LAND; this.enter(); this.freeze = true; this.chase.release(true);
    this.put(who, lx, ly, N); who.play('idle'); void this.sound.loop('music', 'm_hope', .9, 1.5); void this.sound.loop('air', 'a_school', .55, 2.5);
    type V3 = [number, number, number]; type Key = [number, V3, V3 | null, number]; // time, eye, target (null: the volunteer's face), fov
    const face = (): V3 => { const h = who.head(); return [h.x, -h.z, h.y - .04]; };
    const keys: Key[] = [
      [0, [-58, -34, 44], [0, 30, 3], .95], [6.5, [44, -28, 30], [2, 34, 4], .9], [11, [30, -22, 11], null, .8],
      [14, [lx + 3.4, ly - 3.2, 2.4], null, .66], [15.8, [lx + .95, ly + 1.4, 1.66], null, .5], [20, [lx + .7, ly + 1.05, 1.62], null, .46],
    ];
    const D = keys[keys.length - 1][0], cr = (a: number, b: number, c: number, d: number, u: number) => .5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u);
    const pose = (t: number) => {
      let i = 0; while (i < keys.length - 2 && t > keys[i + 1][0]) i++;
      const [k0, k1, k2, k3] = [keys[Math.max(0, i - 1)], keys[i], keys[i + 1], keys[Math.min(keys.length - 1, i + 2)]];
      const u = Math.min(1, Math.max(0, (t - k1[0]) / (k2[0] - k1[0]))), e = u * u * (3 - 2 * u), a = k1[2] ?? face(), b = k2[2] ?? face();
      return { eye: [0, 1, 2].map((j) => cr(k0[1][j], k1[1][j], k2[1][j], k3[1][j], u)) as V3, look: [0, 1, 2].map((j) => a[j] + (b[j] - a[j]) * e) as V3, fov: k1[3] + (k2[3] - k1[3]) * e };
    };
    // The flight was timed to the computer voice; a real narrator speaks more slowly. The camera then flies more slowly by the
    // same amount, so it still reaches the volunteer's face as "This journey is yours" begins (sky.3 waits for t > 15.4).
    const told = (await Promise.all(['sky.1', 'sky.2'].map((k) => this.sound.length(this.voiceKey(k, 'narrator'))))).reduce((a, b) => a + b + .28, 1.4);
    let pace = told > 15.4 ? 15.4 / told : 1;
    let t = 0, flying = true; this.frames.add((dt) => { if (!flying) return false; t += dt * pace; const p = pose(Math.min(t, D)); cam.fov = p.fov; cam.position.copyFrom(at(...p.eye)); cam.setTarget(at(...p.look)); return true; });
    void this.fade(false, 1.6); const card = el(`<div class="title" style="background:none;align-content:end;padding-bottom:16vh"><p style="color:#ffd667;letter-spacing:.2em;font-weight:600">MISSION 01</p><h1 style="text-shadow:0 2px 16px #000">THE JOURNEY OF HOPE</h1></div>`);
    const talk = (async () => { await this.wait(1.4); await this.say('sky.1', { cam: false }); await this.say('sky.2', { cam: false }); await this.until(() => t > 15.4); who.face = 'smile'; void who.once('nod'); await this.say('sky.3', { cam: false }); })();
    await this.wait(3.2); card.remove(); await this.until(() => t > 14.2); who.lookAt = at(lx - 2, ly + 22, 2.4); await talk; pace = 1; /* lines skipped: no slow flight without words */ await this.until(() => t > D - 1.6); this.closeTalk();
    // over the shoulder: the school ahead, then the volunteer sets off
    flying = false; who.lookAt = null; who.face = 'neutral';
    // circle round her (never through her) from the face to behind the shoulder
    const c = who.position, e0 = cam.position.clone(), l0 = cam.getTarget().clone(), f0 = cam.fov, e1 = at(lx - .45, ly - 2.5, 1.95), l1 = at(lx - 2.2, ly + 14, 2.2);
    const polar = (v: Vector3) => [Math.atan2(v.z - c.z, v.x - c.x), Math.hypot(v.x - c.x, v.z - c.z), v.y] as const, [a0, r0, h0] = polar(e0), [a1r, r1, h1] = polar(e1);
    let a1 = a1r; while (a1 - a0 > Math.PI) a1 -= 2 * Math.PI; while (a0 - a1 > Math.PI) a1 += 2 * Math.PI;
    await new Promise<void>((ok) => { let g = 0; this.frames.add((dt) => { g = Math.min(1, g + dt / 2.6); const b = g * g * (3 - 2 * g), a = a0 + (a1 - a0) * b, r = Math.max(1.1, r0 + (r1 - r0) * b); cam.position.set(c.x + Math.cos(a) * r, h0 + (h1 - h0) * b, c.z + Math.sin(a) * r); cam.setTarget(Vector3.Lerp(l0, l1, b)); cam.fov = f0 + (.85 - f0) * b; if (g >= 1) { ok(); return false; } return true; }); });
    this.freeze = false; this.chase.behind(who); this.leave(); await this.go(who, lx - 2.3, ly + .8, { speed: 1.4 }); this.chase.behind(who); this.quest.to('INTRO_COMPLETED');
  }
  private async tutorial() {
    const touch = matchMedia('(pointer:coarse)').matches; toast('HOW TO MOVE', touch ? 'Left stick: walk  ·  Drag: look  ·  Tap RUN to run' : 'Arrow keys: walk  ·  Drag: look  ·  Shift: run', 6);
  }
  private async findTeam() { this.mission('Meet the Maatram team', 'Follow the golden marker to meet your teammates.', 'talk', 'CURRENT MISSION'); void this.tutorial(); this.tell('g.team'); const look = (_: number) => { if (this.s.state !== 'INTRO_COMPLETED') return false; const d = Vector3.Distance(this.player.who.position, this.cast.leader.position); this.mates.forEach((m) => { m.lookAt = d < 11 ? this.player.who.head() : null; }); return true; }; this.frames.add(look); await this.reach({ x: TEAM[0], y: TEAM[1], r: 2.9, label: 'team', title: 'MAATRAM TEAM', act: ['Talk', 'talk'] }); this.hud.clear(); this.quest.to('TEAM_LOCATED'); }
  private async gather() { const L = this.cast.leader; this.enter(); const [x, y] = plan(L); await this.go(this.player.who, x + 1.35, y - .25, { yaw: WE }); this.player.who.faceTo(L.position); this.mates.forEach((m) => m.faceTo(this.player.who.position)); await this.wait(.3); }

  private async team() {
    const p = this.player.who, L = this.cast.leader; await this.gather(); await this.say('team.hi', { to: p }); this.shoot(p, L, { sec: 30 }); const a = await this.choose('', ['team.yes', 'team.no']);
    if (a === 0) { await this.say('team.yes', { to: L }); await this.say('team.yes.r', { to: p }); } else { await this.say('team.no', { to: L }); await this.say('team.no.r', { to: p }); await this.say('team.no.m', { to: p }); }
    await this.say('team.why', { to: p }); await this.say('team.why.m', { to: p }); await this.say('team.why.p', { to: L }); this.quest.finish('team'); this.quest.to('TEAM_DIALOGUE_COMPLETED');
  }
  /** After a wrong answer: the teammate who explains turns to the player and the camera glides over to them. */
  private async correct(id: string) {
    const p = this.player.who, m = this.cast[this.line(id).line.who];
    if (m && m !== p) m.faceTo(p.position);
    await this.say(id, { to: p, glide: 1.2 });
  }
  choose(title: string, ids: string[], tried?: Set<number>) { return this.ask(title, ids.map((i) => this.line(i).line.ta), tried); }

  private async handover() {
    const p = this.player.who, L = this.cast.leader; if (!this.cinema) await this.gather(); this.drive.setEnabled(true); this.inHand = L; await this.say('pen.give', { to: p }); void L.once('give'); void p.once('give'); const mid = Vector3.Lerp(L.position, p.position, .5); void this.chase.play({ from: mid.add(new Vector3(.5, 1.35, 1.15)), to: mid.add(new Vector3(.35, 1.3, .9)), look: mid.add(new Vector3(0, 1.08, 0)), fov: .55, sec: 2.4 }); await this.wait(1.2); this.inHand = p; void this.sound.play('item', 'ui'); await this.wait(1);
    if (this.quest.take('pendrive')) await this.showItem(); this.drive.setEnabled(false); this.inHand = null;
    this.shoot(p, L, { sec: 30 }); const a = await this.choose('', ['pen.thanks', 'pen.how']); if (a === 0) { await this.say('pen.thanks', { to: L }); await this.say('pen.thanks.r', { to: p }); } else { await this.say('pen.how', { to: L }); await this.say('pen.how.r', { to: p }); await this.say('pen.how.m', { to: p }); }
    this.quest.finish('pendrive'); this.quest.to('PENDRIVE_COLLECTED');
  }
  private async showItem() {
    const cam = this.stage.cam, d = this.drive; this.inHand = null; let on = true, t = 0; this.closeTalk(); this.frames.add((dt) => { if (!on) return false; t += dt; const f = cam.getTarget().subtract(cam.position).normalize(), k = Math.min(1, t * 2.4), up = new Vector3(0, 1, 0), s = Vector3.Cross(f, up).normalize(), u = Vector3.Cross(s, f); d.position.copyFrom(cam.position.add(f.scale(.2)).add(u.scale(-.004))); d.scaling.setAll(.25 + .75 * k); d.rotation.set(.45, t * 1.1, .12); return true; });
    const e = el(`<div class="sheet" style="background:radial-gradient(circle,rgba(0,0,0,.05) 18%,rgba(5,4,2,.72) 60%);backdrop-filter:none;align-content:space-between;justify-items:center"><div class="lift" style="text-align:center;margin-top:7vh"><small style="color:#ffd667;letter-spacing:.2em;font-weight:600">ITEM RECEIVED</small><h2 style="font-size:calc(22*var(--u))">MAATRAM PRESENTATION PENDRIVE</h2></div><button class="btn gold" style="margin-bottom:6vh">Put it in my bag</button></div>`); const b = q('button', e); b.focus(); await new Promise<void>((ok) => { b.onclick = () => ok(); }); e.remove(); on = false; d.scaling.setAll(1); d.rotation.setAll(0);
  }

  private async enterSchool() {
    const p = this.player.who, L = this.cast.leader; if (!this.cinema) await this.gather();
    for (;;) { await this.say('go.ask', { to: p }); this.shoot(p, L, { sec: 30 }); const a = await this.choose('', ['go.yes', 'go.wait']); if (a === 0) { await this.say('go.yes', { to: L }); break; } await this.say('go.wait', { to: L }); await this.say('go.wait.r', { to: p }); this.leave(); this.mission('Take your time', 'Talk to your team leader when you are ready to go in.', 'talk', 'WHEN YOU ARE READY'); await this.reach({ x: plan(L)[0], y: plan(L)[1], r: 2.4, label: 'team', title: 'MAATRAM TEAM', act: ['Talk', 'talk'] }); await this.gather(); }
    this.closeTalk(); await this.fade(true, .4); this.put(p, .5, -5.4, N); const o: [number, number][] = [[-.6, -5.6], [1.6, -6.2], [-1.6, -6.5], [.4, -7.1]]; this.mates.forEach((m, i) => this.put(m, ...o[i], N)); void this.sound.play('bell', 'world', .6);
    const walk = Promise.all([this.go(p, .5, 9.6, { speed: 1.4, direct: true }), ...this.mates.map((m, i) => this.go(m, o[i][0], o[i][1] + 14.4, { speed: 1.4, direct: true }))]); void this.fade(false, .6);
    await this.shot([2.9, 2.6, .75], [0, -4, 1.5], { to: [2.4, 4, 1.3], look2: [0, -.8, 1.5], sec: 4.2, fov: .72 }); await this.shot([-3.2, -6.5, 3.4], [.4, 4, 1.5], { to: [-2.2, -1.5, 3.2], look2: [.4, 14, 2], sec: 4, fov: .8 }); await this.shot([0, 15, 1.6], [.2, 5, 1.35], { to: [-.6, 14.5, 2.1], look2: [.2, 8.6, 1.4], sec: 3.4, fov: .6 }); await walk; this.resetTrail(); this.chase.behind(p); this.following = true; this.leave(true); this.quest.to('SCHOOL_ENTERED'); this.music(rank('SCHOOL_ENTERED'));
  }

  private async findHm() {
    this.mission("Find the Headmaster's office", 'Meet the Headmaster and obtain permission for the awareness session.', 'door'); this.tell('g.hm'); await this.reach({ x: HM_OUT[0], y: HM_OUT[1], r: 1.5, label: 'hm', title: "HEADMASTER'S OFFICE", act: ['Knock', 'hand'] }); this.hud.clear(); const p = this.player.who; this.enter(); this.following = false; await this.go(p, -9.25, 48.1, { yaw: N }); void this.chase.play({ from: at(-7.7, 46.75, 2.0), to: at(-7.9, 47.0, 1.95), look: at(-9.2, 48.6, 1.75), fov: .75, sec: 8 }); await this.wait(.5); void this.sound.play('knock', 'world'); await p.once('knock', 1.6); await this.say('hm.knock', { cam: false, still: true }); await this.say('hm.come', { cam: false, quiet: true, muffled: true }); this.closeTalk(); void this.sound.play('door', 'world'); void p.once('open', 1.4); await this.swing(); await this.go(p, -9.3, 50.2); this.quest.to('HEADMASTER_LOCATED');
  }
  private swing() { let t = 0; return new Promise<void>((ok) => this.frames.add((dt) => { t += dt; const k = Math.min(1, t / 1.1); this.campus.setHmDoor(k * k * (3 - 2 * k)); if (k >= 1) { ok(); return false; } return true; })); }

  private async headmaster() {
    const p = this.player.who, hm = this.cast.hm, L = this.cast.leader; if (!this.cinema) this.enter(); void this.chase.play({ from: at(-8.2, 50.0, 2.35), to: at(-8.6, 50.3, 2.2), look: at(-12.2, 53.6, 1.35), fov: .85, sec: 5 }); const inn = this.hmSpots(); await this.go(p, -12, 51.25, { yaw: N }); await Promise.race([inn, this.wait(4)]); this.mates.forEach((m) => m.faceTo(hm.position)); await this.say('hm.hi', { to: p });
    const tried = new Set<number>(); let tries = 0; for (;;) { tries++; const i = await this.ask('', [this.line('hm.a1').line.ta, this.line('hm.b').line.ta, this.line('hm.c').line.ta], tried); if (i === 0) break; tried.add(i); if (i === 1) { await this.say('hm.b', { to: hm }); await this.say('hm.b.r', { to: p }); await this.correct('hm.b.m'); } else { await this.say('hm.c', { to: L }); await this.correct('hm.c.r'); } p.faceTo(hm.position); this.shoot(p, hm, { sec: 30, glide: 1.1 }); }
    this.s.intro ||= tries; await this.say('hm.a1', { to: hm }); await this.say('hm.a2', { to: hm }); await this.say('hm.p1', { to: p }); await this.say('hm.p2', { to: hm }); await this.say('hm.p3', { to: p }); await this.say('hm.ok', { to: p }); await this.say('hm.ty', { to: hm }); await this.say('hm.best', { to: p }); this.closeTalk(); void p.once('nod'); void hm.once('nod'); this.quest.permit('headmaster'); this.quest.finish('headmaster'); toast('MISSION UPDATED', 'PERMISSION GRANTED', 3); void this.sound.play('success', 'ui'); await this.wait(1.6);
    await this.fade(true, .4); this.put(p, -8.6, 47.5, EA); this.mates.forEach((m, i) => this.put(m, -9.9 - i * .85, 47.5 + (i % 2 ? .35 : -.35), EA)); this.resetTrail(); this.following = true; this.chase.behind(p); this.leave(true); void this.fade(false, .5); this.quest.to('HEADMASTER_PERMISSION_GRANTED');
  }
  private async findClass() { this.mission('Reach Class 12-B', 'Walk along the corridor. Your team is with you.', 'school', 'CURRENT OBJECTIVE'); this.tell('g.class'); await this.reach({ x: B_OUT[0], y: B_OUT[1], r: 1.5, label: '12-B', title: 'CLASS 12-B', act: ['Ask to enter', 'hand'] }); this.hud.clear(); this.following = false; this.quest.to('CLASSROOM_LOCATED'); }

  private async teacher() {
    const p = this.player.who, T = this.cast.teacher, d = this.campus.data.places; this.enter(); this.music(rank('CLASSROOM_LOCATED')); void this.sound.loop('room', 'a_class', .35); await this.go(p, 16.55, 48.35, { yaw: N }); void this.go(T, 16.9, 50.55, { yaw: SO }); await this.say('te.ask', { to: T }); await this.say('te.come', { to: p });
    void this.chase.play({ from: at(23.6, 49.8, 2.3), to: at(22.6, 50, 2.1), look: at(17, 51.6, 1.3), fov: .85, sec: 6 }); const go = Promise.all([this.go(p, 17.95, 50.15, { yaw: WE }), this.wait(1.2).then(() => this.classSpots(false))]); await this.wait(.6); this.mates.forEach((m) => { m.lookAt = null; }); await Promise.race([go, this.wait(7)]); T.faceTo(p.position); await this.say('te.a1', { to: T }); await this.say('te.a2', { to: T }); await this.say('te.ok', { to: p });
    await this.go(T, 17.0, 51.5, { yaw: EA }); await this.say('te.class', { cam: true }); this.class.forEach((c, i) => { c.lookAt = p.eyes; c.face = 'smile'; if (i % 3 === 0) void c.once('wave', 2); }); void this.chase.play({ from: at(17.3, 53.4, 2.1), to: at(17.6, 53.2, 2), look: at(21.6, 52.6, 1.2), fov: .95, sec: 5 }); await this.say('te.gm', { cam: false }); await this.say('te.gm.p', {}); await this.say('te.start', { to: p }); await this.say('te.ty', { to: T }); this.closeTalk(); this.quest.permit('teacher'); this.quest.finish('teacher'); toast('PERMISSION GRANTED', 'PREPARE FOR THE PRESENTATION', 3); void this.sound.play('success', 'ui'); await this.go(T, 15.8, 49.75 + .35, { yaw: EA }).catch(() => undefined); this.chase.behind(p); this.leave(); this.quest.to('TEACHER_PERMISSION_GRANTED'); void d;
  }
  private async toStage() { this.mission('Move to the classroom stage', 'Walk to the smart screen and connect the presentation pendrive.', 'screen'); this.tell('g.stage'); await this.reach({ x: 16.75, y: 52.2, z: 2.75, r: 1.35, label: 'stage', title: 'SMART SCREEN', act: ['Insert pendrive', 'usb'] }); this.hud.clear(); this.quest.to('PRESENTATION_SETUP'); }

  private async plugIn() {
    if (!this.s.bag.includes('pendrive')) { toast('PRESENTATION PENDRIVE IS MISSING', 'Your team leader has a spare copy for you.', 4); await this.reach({ x: plan(this.cast.leader)[0], y: plan(this.cast.leader)[1], r: 1.8, label: 'leader', title: 'TEAM LEADER', act: ['Ask', 'talk'] }); this.quest.take('pendrive'); void this.sound.play('item', 'ui'); await this.reach({ x: 16.75, y: 52.2, r: 1.35, label: 'stage', title: 'SMART SCREEN', act: ['Insert pendrive', 'usb'] }); }
    const p = this.player.who, u = this.campus.data.places.screen.usb as number[]; this.enter(); await this.go(p, 15.95, 52.15, { yaw: WE }); this.drive.setEnabled(true); const end = at(u[0] + .045, u[1], u[2]), start = p.hand('R'); let t = 0; void p.once('give', 2.6); void this.chase.play({ from: at(16.0, 52.95, 1.93), to: at(15.62, 52.62, 1.8), look: at(u[0] + .03, u[1], u[2]), fov: .5, sec: 2.4 });
    await new Promise<void>((ok) => this.frames.add((dt) => { t += dt; const k = Math.max(0, Math.min(1, (t - .5) / 1.6)), e = k * k * (3 - 2 * k); this.drive.position.copyFrom(Vector3.Lerp(start, end.add(new Vector3(.12 * (1 - e), 0, 0)), Math.min(1, e * 1.25))); if (e >= .8) this.drive.position.copyFrom(Vector3.Lerp(end.add(new Vector3(.03, 0, 0)), end, (e - .8) / .2)); this.drive.rotation.set(0, Math.PI, 0); if (k >= 1) { ok(); return false; } return true; })); void this.sound.play('usb', 'world'); this.quest.plug(); await this.wait(.5); this.quest.to('PENDRIVE_CONNECTED');
  }
  private async openDeck() {
    if (!this.cinema) this.enter(); this.drive.setEnabled(true); const u = this.campus.data.places.screen.usb as number[]; this.drive.position.copyFrom(at(u[0] + .045, u[1], u[2])); this.drive.rotation.set(0, Math.PI, 0); this.campus.glow('screen', 1.15); void this.chase.play({ from: at(18.2, 53.2, 2.05), to: at(17.4, 53.6, 2.15), look: at(15.2, 53.65, 2.2), fov: .75, sec: 3.4 }); void this.sound.play('boot', 'world', .8);
    let t = 0; await new Promise<void>((ok) => this.frames.add((dt) => { t += dt; this.campus.sign('screen', (_, g, w, h) => bootScreen(g, w, h, Math.min(1, t / 2.8))); if (t > 3) { ok(); return false; } return true; })); this.showSlide(0); toast('PRESENTATION READY', "LET'S INSPIRE THE STUDENTS", 2.6); await this.wait(1.4); this.quest.to('PRESENTATION_IN_PROGRESS');
  }
  private wide: HTMLCanvasElement | null = null;
  showSlide(i: number) { const s = this.slides[i]; this.campus.sign('screen', (_, g, w, h) => drawSlide(g, w, h, s, this.slides.length)); this.campus.glow('screen', 1.2); if (this.wide) { const g = this.wide.getContext('2d')!; drawSlide(g, this.wide.width, this.wide.height, s, this.slides.length); } }

  /** Ten slides on the real screen. The volunteer explains each one; the player decides when to go on. */
  private async present() {
    const p = this.player.who; if (!this.cinema) this.enter(); this.music(rank('PRESENTATION_IN_PROGRESS')); await this.go(p, 16.55, 52.0, { yaw: EA }); p.yaw = EA - .25; this.class.forEach((c) => { c.face = 'neutral'; }); this.s.slides ||= [];
    const deck = el(`<nav class="deck glass" aria-label="Slides"><button class="round" data-d="prev" aria-label="Previous slide">${icon('prev')}</button><b></b><button class="round" data-d="next" aria-label="Next slide">${icon('next')}</button><button class="round" data-d="wide" aria-label="Show the slide on the whole screen">${icon('wide')}</button></nav>`); deck.style.cssText = 'right:auto;left:50%;bottom:auto;top:calc(var(--t) + 2px);transform:translateX(-50%);z-index:3';
    let i = this.s.slide, jump: number | null = null; const go = (d: number) => { const n = i + d; if (n < 0 || (n >= SLIDES && !this.finishedAll(i))) return; jump = n; this.hold(false); this.skipLine(); wake?.(); }; let wake: (() => void) | null = null;
    const full = () => { if (this.wide) { this.wide.parentElement!.remove(); this.wide = null; return; } const w = el(`<div class="wide"><canvas width="1600" height="900"></canvas></div>`); document.getElementById('ui')!.prepend(w); this.wide = q<HTMLCanvasElement>('canvas', w); this.showSlide(i); w.onclick = full; };
    deck.onclick = (e) => { const k = (e.target as HTMLElement).closest<HTMLElement>('[data-d]')?.dataset.d; if (k === 'prev') go(-1); if (k === 'next') go(1); if (k === 'wide') full(); }; const keys = (e: KeyboardEvent) => { if (e.key === 'ArrowRight') go(1); if (e.key === 'ArrowLeft') go(-1); }; addEventListener('keydown', keys);
    while (i < SLIDES) {
      jump = null; this.s.slide = i; this.showSlide(i); void this.sound.play('slide', 'ui', .6); q('b', deck).textContent = `${i + 1} / ${SLIDES}`; q('[data-d=prev]', deck).toggleAttribute('disabled', i === 0); const s = this.slides[i]; let whole = true;
      for (const [n, id] of s.voice.entries()) { if (jump !== null) break; this.angle(i, n); if (n === 1 && i % 2) this.class.forEach((c, k) => { if ((k + i) % 4 === 0) void c.once('nod'); }); if (!(await this.say(id, { cam: false }))) whole = false; }
      if (!this.s.slides.includes(i)) this.s.slides.push(i); if (whole && jump === null && !this.s.heard.includes(i)) this.s.heard.push(i); this.quest.touch();
      if (jump === null) { q('[data-d=next]', deck).style.animation = 'pulse 1.5s infinite'; await new Promise<void>((ok) => { wake = ok; }); wake = null; q('[data-d=next]', deck).style.animation = ''; } i = jump ?? i + 1;
    }
    removeEventListener('keydown', keys); deck.remove(); if (this.wide) full(); this.closeTalk(); this.quest.finish('slides'); this.quest.to('PRESENTATION_COMPLETED');
  }
  private finishedAll(i: number) { return new Set([...this.s.slides, i]).size >= SLIDES; }
  private skipLine() { document.querySelector<HTMLElement>('.talk [data-n]')?.click(); }
  private angle(i: number, n: number) { const A: [[number, number, number], [number, number, number], [number, number, number], number][] = [[[19.6, 52.9, 2.0], [15.6, 53.15, 1.95], [18.7, 52.9, 1.95], .72], [[18.1, 53.4, 2.15], [15.2, 53.6, 2.2], [17.7, 53.5, 2.15], .78], [[16.0, 54.9, 2.3], [20.6, 51.9, 1.15], [16.1, 54.5, 2.2], .95], [[18.35, 51.2, 1.75], [16.55, 52.05, 1.92], [18.2, 51.5, 1.75], .62], [[23.9, 54.8, 2.3], [16.2, 52.9, 1.6], [23.0, 54.4, 2.2], .72]]; const v = A[n === 0 ? [0, 1][i % 2] : [3, 2, 4][(i + n) % 3]]; void this.chase.play({ from: at(...v[0]), to: at(...v[2]), look: at(...v[1]), fov: v[3], sec: 9 }); }

  private async questions() {
    const p = this.player.who; if (!this.cinema) this.enter(); this.mission('Answer the students', 'Be respectful, correct and encouraging.', 'talk'); const hint = this.lines['g.qa'] ? this.say('g.qa', { cam: false }) : null; await this.wait(.4); this.class.forEach((c, i) => { if (i < 5) void c.once('wave', 2.4); }); await this.shot([16.6, 54.6, 2.3], [20.6, 52, 1.2], { to: [16.9, 54, 2.1], sec: 2.6, fov: .95 });
    const Q: [string, string[], string][] = [['q1', ['a', 'b', 'c'], 'q.good'], ['q2', ['a', 'b', 'c'], 'q.good2'], ['q3', ['a', 'b'], 'q.good'], ['q4', ['a', 'b'], 'q.good2'], ['q5', [], 'q.good3']], who: Record<string, string> = { q1: 'girl', q2: 'boy', q3: 'girl2', q4: 'boy2', q5: 'girl3' };
    await hint; // the first student waits until the narrator has said how to answer
    for (const [id, opts, ty] of Q) {
      if (this.s.answers[id]) continue; const S = this.cast[who[id]], seat = this.seat.get(S)!; S.seated = false; S.play('idle'); this.put(S, seat[0] + .02, seat[1] + .5, WE, seat[2]); p.faceTo(S.position); await this.say(id, { who: S, to: p }); this.shoot(p, S, { sec: 30 }); let tries = 0; const tried = new Set<number>(), order = opts.map((_, i) => (i + id.charCodeAt(1)) % opts.length);
      for (;;) { tries++; if (!opts.length) { await this.ask('', [this.line('q5.a1').line.ta]); await this.say('q5.a1', { to: S }); await this.say('q5.a2', { to: S }); break; } const k = await this.ask(this.line(id).line.ta, order.map((o) => this.line(`${id}.${opts[o]}`).line.ta), tried), o = opts[order[k]]; await this.say(`${id}.${o}`, { to: S }); if (o === 'a') break; tried.add(k); S.face = 'worry'; await this.correct(`${id}.${o}.r`); this.shoot(p, S, { sec: 30, glide: 1.1 }); }
      this.s.answers[id] = { tries }; this.quest.touch(); void this.sound.play('success', 'ui', .6); const t = this.lines[ty]; if (t) { S.face = 'smile'; await this.say(ty, { who: S, to: p }); } else await this.wait(.4); S.seated = true; this.put(S, seat[0], seat[1], WE, seat[2]); S.play('sit');
    }
    this.closeTalk(); this.class.forEach((c, i) => { c.face = 'smile'; void this.wait((i % 5) * .12).then(() => c.once('clap', 6)); }); this.mates.forEach((m) => void m.once('clap', 5.5)); void this.cast.teacher.once('clap', 5); void this.sound.play('applause', 'world', 1); await this.shot([15.9, 53.9, 2.4], [21, 52.3, 1.1], { to: [16.5, 52.8, 2.2], sec: 3.2, fov: 1 }); await this.shot([19.4, 52.9, 1.5], [16.5, 52, 1.75], { to: [18.9, 52.6, 1.55], sec: 2.6, fov: .6 });
    await this.say('end.te', { to: p }); await this.say('end.p', { to: this.cast.teacher }); await this.say('end.l', { to: p }); await this.say('end.m', { to: p }); this.closeTalk(); this.quest.finish('questions'); toast('WELL DONE', 'SESSION COMPLETED', 3); void this.sound.play('success', 'ui'); this.chase.behind(p); this.leave(); this.quest.to('STUDENT_QA_COMPLETED');
  }
  private async collect() { this.mission('Collect the pendrive', 'Take the pendrive from the smart screen, then thank the teacher.', 'usb'); this.tell('g.pen'); this.drive.setEnabled(true); const u = this.campus.data.places.screen.usb as number[]; this.drive.position.copyFrom(at(u[0] + .045, u[1], u[2])); this.drive.rotation.set(0, Math.PI, 0); await this.reach({ x: 16.4, y: 52.2, z: 2.75, r: 1.5, label: 'usb', title: 'PENDRIVE', act: ['Remove pendrive', 'usb'] }); this.enter(); const p = this.player.who; await this.go(p, 15.95, 52.15, { yaw: WE }); void p.once('give', 2); void this.chase.play({ from: at(16.2, 53.1, 1.95), look: at(u[0], u[1], u[2]), fov: .55, sec: 2 }); await this.wait(.9); this.inHand = p; void this.sound.play('usb', 'world', .7, 1.2); this.campus.sign('screen', (_, g, w, h) => { g.fillStyle = '#07090d'; g.fillRect(0, 0, w, h); }); this.campus.glow('screen', 0); await this.wait(1); this.inHand = null; this.drive.setEnabled(false); if (this.quest.unplug()) { toast('ITEM RECEIVED', 'MAATRAM PRESENTATION PENDRIVE'); void this.sound.play('item', 'ui'); } this.leave(); this.quest.to('PENDRIVE_RECOLLECTED'); }
  private async thank() { const T = this.cast.teacher, [x, y] = plan(T); this.mission('Thank the class teacher', 'A good visit ends with a thank you.', 'talk'); await this.reach({ x, y, r: 1.9, label: 'teacher', title: 'CLASS TEACHER', act: ['Say thanks', 'talk'] }); this.enter(); const p = this.player.who; p.faceTo(T.position); T.faceTo(p.position); await this.say('te.ty', { to: T }); void T.once('nod'); this.closeTalk(); this.class.forEach((c, i) => { c.face = 'smile'; if (i % 2 === 0) void c.once('wave', 3); }); await this.shot([17, 53, 2.2], [21, 52, 1.2], { to: [17.4, 52.4, 2.1], sec: 2.8, fov: .95 }); this.leave(); this.quest.to('SCHOOL_VISIT_COMPLETED'); this.music(rank('SCHOOL_VISIT_COMPLETED')); void this.sound.loop('room', '', 0); }

  private async leaveSchool() {
    this.resetTrail(); this.following = true; this.mission('Return to the school entrance', 'Walk back to the gate with your team.', 'school'); this.tell('g.exit'); await this.reach({ x: 0, y: 3.2, r: 2.6, label: 'gate', title: 'SCHOOL GATE' }); this.hud.clear(); this.following = false; this.enter(); await this.fade(true, .5); void this.sound.loop('music', 'm_heart', .8, 2); const p = this.player.who, o: [number, number][] = [[-.8, 3.2], [1.6, 3.9], [-1.8, 4.2], [.6, 5]]; this.put(p, .4, 2.8, SO); this.mates.forEach((m, i) => this.put(m, ...o[i], SO)); const wave = this.walkers.slice(0, 5); wave.forEach((w, i) => { this.put(w, -2.4 + i * 1.2, 9.5 + (i % 2) * .7, SO); w.play('idle'); }); const wv = (dt: number) => { if (this.s.state !== 'SCHOOL_VISIT_COMPLETED') return false; wave.forEach((w, i) => { if (Math.random() < .72 * dt) void w.once('wave', 2.4); w.face = 'smile'; w.yaw = SO; void i; }); return true; }; this.frames.add(wv);
    const walk = Promise.all([this.go(p, .4, -7.2, { speed: 1.25, direct: true }), ...this.mates.map((m, i) => this.go(m, o[i][0], o[i][1] - 10.4, { speed: 1.25, direct: true }))]); void this.fade(false, .7); await this.shot([-3, -8.4, 1.2], [.2, 2, 1.5], { to: [-2.4, -9.4, 1.4], look2: [.2, -4, 1.5], sec: 5, fov: .8 }); await this.shot([.2, 1.2, 2.6], [.2, 9.5, 1.3], { to: [.2, 2.6, 2.1], sec: 3.6, fov: .75 }); await walk; this.mates.forEach((m) => m.faceTo(p.position)); p.faceTo(this.cast.leader.position); await this.say('out.l', { to: p }); await this.say('out.p', { to: this.cast.leader }); await this.say('out.l2', { to: p }); this.closeTalk(); await this.shot([0, -12, 2.2], [0, 20, 3.4], { to: [0, -19, 7.5], look2: [0, 30, 3], sec: 5.5, fov: .85 }); await this.fade(true, 1.6); this.quest.to('SCHOOL_EXITED');
  }

  /** A fictional student, one year on: ten short scenes with the same girl who asked the first question. */
  private async yearLater() {
    this.enter(); await this.fade(true, .1); for (const k of ['grad', 'mother', 'father']) void this.box(k).catch(() => undefined); /* they arrive while the title is read */ void this.sound.loop('music', 'm_heart', 1, 2); void this.sound.loop('air', '', 0); const u = document.getElementById('ui')!, t = el(`<div class="title" style="background:#000"><h1>ONE YEAR LATER...</h1><p>A fictional story that shows what one visit can make possible.</p></div>`); this.player.who.show(false); this.freeze = true; await this.wait(4.2); t.style.transition = 'opacity 1s'; t.style.opacity = '0';
    const [hx, hy] = this.campus.data.places.home as number[], [cx, cy] = this.campus.data.places.college as number[], G = this.cast.girl, seat = this.seat.get(G)!; const [grad, mum, dad] = await Promise.all([this.spawn('grad', hx, hy, N, 'grad'), this.spawn('mother', hx, hy, N, 'mother'), this.spawn('father', hx, hy, N, 'father')]); const extra = [grad, mum, dad]; extra.forEach((e) => { this.yearShow.add(e); e.show(false); }); this.yearShow.add(G); this.yearShow.add(this.cast.teacher); this.mates.forEach((m) => m.show(false));
    const note = el('<div class="note">Fictional illustration</div>'), show = (...p: Person[]) => { extra.concat(G, ...this.mates, this.cast.teacher).forEach((x) => x.show(p.includes(x))); }, sit = (p: Person, x: number, y: number, yaw: number, z: number) => { p.seated = true; p.play('sit'); this.put(p, x, y, yaw, z); }, stand = (p: Person, x: number, y: number, yaw: number, z = this.nav.height(x, y)) => { p.seated = false; p.play('idle'); this.put(p, x, y, yaw, z); };
    const say = (id: string) => this.say(id, { cam: false }), cut = async (f: () => void) => { await this.fade(true, .45); this.closeTalk(); f(); void this.fade(false, .5); }, form = paper(this.stage.scene, 'APPLICATION', ['Name', 'School', 'Marks', 'Family details', 'Course interest']), letter = paper(this.stage.scene, 'CONGRATULATIONS', ['You have been selected', 'for higher education', 'support.', '', 'Best wishes!']); form.setEnabled(false); letter.setEnabled(false);
    // 1 remembering the session
    this.showSlide(9); show(G); sit(G, seat[0], seat[1], WE, seat[2]); G.face = 'neutral'; void this.shot([seat[0] - 1.5, seat[1] + 1.0, 1.75], [seat[0] - .1, seat[1], 1.55], { to: [seat[0] - 1.1, seat[1] + .75, 1.7], sec: 12, fov: .6 }); void this.fade(false, 1); await say('yr.1'); await this.wait(.4);
    // 2 talking it over at home
    await cut(() => { show(G, mum, dad); sit(dad, hx + .62, hy + 3.9, EA, 0); stand(mum, hx + 1.55, hy + 4.3, EA - .5, 0); stand(G, hx + 2.6, hy + 3.5, WE + .15, 0); G.face = 'worry'; void G.once('talk'); void mum.once('listen'); [mum, dad].forEach((x) => { x.lookAt = G.eyes; }); G.lookAt = dad.eyes; void this.shot([hx + 2.6, hy + .75, 1.62], [hx + 1.55, hy + 3.9, 1.12], { to: [hx + 2.35, hy + 1.15, 1.56], sec: 9, fov: .78 }); }); await say('yr.2');
    // 3 studying into the evening
    await cut(() => { show(G); sit(G, hx + 3.2, hy + 3.78, N, 0); G.face = 'think'; G.lookAt = at(hx + 3.2, hy + 4.5, .7); void this.shot([hx + 1.75, hy + 3.35, 1.5], [hx + 3.2, hy + 4.05, .98], { to: [hx + 1.95, hy + 3.5, 1.42], sec: 8, fov: .72 }); }); await this.wait(3.4);
    // 4 learning about the official process with the teacher
    await cut(() => { show(G, this.cast.teacher); stand(this.cast.teacher, 17.0, 51.9, EA); stand(G, 18.1, 52.1, WE); G.face = 'smile'; void this.cast.teacher.once('present'); G.lookAt = at(15.2, 53.6, 2.2); this.showSlide(6); void this.shot([19.6, 51.2, 2.0], [16.6, 52.6, 1.75], { to: [19.1, 51.4, 1.95], sec: 8, fov: .72 }); }); await say('yr.3');
    // 5 sending the application
    await cut(() => { show(G); sit(G, hx + 3.2, hy + 3.78, N, 0); G.face = 'neutral'; form.setEnabled(true); form.position.copyFrom(at(hx + 3.2, hy + 4.36, .887)); form.rotation.set(-Math.PI / 2 + .02, 0, 0); void G.once('work', 5); G.lookAt = form.position; void this.shot([hx + 4.35, hy + 3.45, 1.62], [hx + 3.2, hy + 4.2, .9], { to: [hx + 4.15, hy + 3.55, 1.52], sec: 6, fov: .62 }); }); await this.wait(3.4);
    // 6 verification and interview
    await cut(() => { form.setEnabled(false); const [a, b] = [this.cast.member2, this.cast.member1]; show(G, a, b); this.campus.setHmDoor(1); stand(G, -12, 51.7, N); stand(a, -12.6, 54.6, SO); stand(b, -11.2, 54.7, SO); a.face = 'smile'; G.face = 'smile'; void a.once('talk'); void b.once('listen'); [a, b].forEach((x) => { x.lookAt = G.eyes; }); G.lookAt = a.eyes; void this.shot([-13.9, 51.3, 1.95], [-11.8, 53.6, 1.6], { to: [-13.5, 51.5, 1.9], sec: 8, fov: .8 }); }); await say('yr.4');
    // 7 the opportunity
    await cut(() => { show(G); stand(G, 1.2, 20, SO); G.face = 'smile'; letter.setEnabled(true); void G.once('cheer', 4); this.frames.add(() => { if (!letter.isEnabled()) return false; const h = G.hand('R'); letter.position.set(h.x, h.y + .07, h.z + .04); letter.rotation.set(-.35, G.yaw, 0); return true; }); void this.shot([2.5, 17.6, 1.6], [1.1, 20, 1.4], { to: [2.1, 18, 1.55], sec: 6, fov: .62 }); }); void this.sound.play('success', 'ui', .5); await this.wait(3.6);
    // 8 the family's joy
    await cut(() => { show(G, mum, dad); stand(G, hx + 2.95, hy + 2.9, WE - .55, 0); stand(mum, hx + 2.1, hy + 2.95, EA + .5, 0); stand(dad, hx + 2.5, hy + 3.6, SO, 0); [G, mum, dad].forEach((x) => { x.face = 'smile'; }); void mum.once('clap', 4); void dad.once('cheer', 3.5); [mum, dad].forEach((x) => { x.lookAt = G.eyes; }); G.lookAt = mum.eyes; void this.shot([hx + 2.75, hy + .35, 1.55], [hx + 2.45, hy + 3, 1.28], { to: [hx + 2.6, hy + .7, 1.5], sec: 7, fov: .72 }); }); await this.wait(3.8);
    // 9 arriving at college
    await cut(() => { letter.setEnabled(false); show(grad); stand(grad, cx + .2, cy - 27, N, .03); grad.face = 'smile'; void this.walkFree(grad, cx + .2, cy - 17, .03); void this.shot([cx + 1.9, cy - 30.5, 1.9], [cx, cy - 8, 2.2], { to: [cx + 1.5, cy - 27, 2.1], look2: [cx, cy + 2, 3.4], sec: 8, fov: .85 }); }); await say('yr.5');
    // 10 a new chapter
    await cut(() => { stand(grad, cx + .1, cy - 14, N, .03); grad.face = 'smile'; void this.walkFree(grad, cx + .1, cy - 1.5, .03); void this.shot([cx - 1.4, cy - 8.4, 1.35], [cx + .1, cy - 13, 1.5], { to: [cx - 2.1, cy - 5, 1.5], look2: [cx + .1, cy - 9, 1.5], sec: 6, fov: .62 }); }); await say('yr.6'); await cut(() => { stand(grad, cx, cy - 12, N, .03); void this.walkFree(grad, cx, cy - .6, .03); void this.shot([cx, cy - 15.5, 2.4], [cx, cy - 4, 1.5], { to: [cx, cy - 18.5, 5], look2: [cx, cy + 3, 4.2], sec: 11, fov: .85 }); }); await say('yr.7'); await say('yr.8'); this.closeTalk();
    await this.fade(true, 1.4); note.remove(); t.remove(); const e = el(`<div class="title" style="background:#000"><h1 style="font-size:calc(24*var(--u));line-height:1.6">ONE VISIT. ONE CONVERSATION.<br>A LIFETIME OF POSSIBILITIES.</h1><p>This story is fictional. It shows what a school visit can help make possible.</p></div>`, u); await this.wait(5); e.remove(); form.dispose(); letter.dispose(); extra.forEach((x) => { this.yearShow.delete(x); this.remove(x); void this.unbox(x.kind); }); this.yearShow.clear(); this.freeze = false; this.quest.to('IMPACT_CINEMATIC_COMPLETED');
  }
  /** Walks where there is no navigation grid (the college path). */
  private walkFree(p: Person, x: number, y: number, z: number) { p.play('walk', 1.3 / p.speedOf('walk')); this.frames.add((dt) => { const [a, b] = plan(p), dx = x - a, dy = y - b, d = Math.hypot(dx, dy); if (d < .1 || !p.visible) { if (p.visible) p.play('idle'); return false; } const k = Math.min(1, (1.3 * dt) / d); p.position.set(a + dx * k, z, -(b + dy * k)); p.yaw = Math.atan2(dx, -dy); return true; }); }

  /* ---------- completion and Priority Pass ---------- */
  private async finale() {
    this.enter(); this.freeze = true; this.hud.show(false); this.bars.classList.remove('on'); this.following = false; const p = this.player.who; p.show(true); this.mates.forEach((m) => m.show(true)); p.position.copyFrom(at(0, -6, 0)); const cam = this.stage.cam; this.chase.release(true); let t = 0; this.frames.add((dt) => { t += dt; cam.fov = .8; cam.position.copyFrom(at(6 + Math.sin(t * .05) * 3, -16, 5 + Math.sin(t * .04))); cam.setTarget(at(0, 14, 4)); }); this.onFrameCam = true; void this.sound.loop('music', 'm_win', .9, 1.5); void this.sound.loop('air', 'a_school', .4); void this.fade(false, 1.2);
    const s = this.s, n = score(s); this.bridge.send({ type: 'completed', save: s, score: n }); const right = Object.values(s.answers).filter((a) => a.tries === 1).length;
    const w = el(`<section class="win" aria-label="School Visit completed"><div class="hero"><canvas></canvas><h1>CONGRATULATIONS!</h1><h2>SCHOOL VISIT COMPLETED</h2><p class="ach">Hope Ambassador</p><p style="font-weight:600;margin-top:4px">${esc(this.profile.name)}</p></div><div><p style="font-style:italic;font-weight:500;line-height:1.5">“You experienced the journey. Now become the reason someone believes in theirs.”</p><div class="nums"><div><b>${s.done.length}/${OBJECTIVES.length}</b><span>Objectives</span></div><div><b>${new Set(s.heard).size}/${SLIDES}</b><span>Slides fully explained</span></div><div><b>${right}/5</b><span>Right first time</span></div><div><b>${n}</b><span>Learning score of 100</span></div></div><ul>${OBJECTIVES.map((o) => `<li class="${s.done.includes(o) ? '' : 'no'}">${icon(s.done.includes(o) ? 'check' : 'close')}${DONE[o]}</li>`).join('')}</ul><div class="stack" style="grid-template-columns:auto auto;justify-content:start;margin-top:12px"><button class="btn gold" data-n>Continue</button><button class="btn line" data-x>Return to Dashboard</button></div></div></section>`); emblem(q('canvas', w)); void this.sound.play('fanfare', 'ui', .8); if (this.lines['g.done']) void this.sound.say(this.voiceKey('g.done', 'narrator')); this.onBack = () => this.exit();
    q('[data-x]', w).onclick = () => this.exit(); q('[data-n]', w).onclick = () => { w.hidden = true; this.offer(() => { w.hidden = false; }); };
  }
  onFrameCam = false;
  private offer(achievement: () => void) {
    const has = this.pass && this.pass.status !== 'error' && this.pass.status !== 'signin' ? this.pass : null;
    const v = el(`<section class="win" style="grid-template-columns:1fr;justify-items:center;text-align:center"><div style="max-width:640px" class="stack"></div></section>`), box = q('.stack', v), close = () => v.remove(), end = `<div class="stack" style="grid-template-columns:repeat(3,auto);justify-content:center;margin-top:6px"><button class="btn gold" data-k="out">Return to Dashboard</button><button class="btn line" data-k="again">Replay Adventure</button><button class="btn line" data-k="ach">View Achievement</button></div>`;
    const ticket = (p: PassInfo) => { const ok = p.status === 'activated'; box.innerHTML = `<h1>${ok ? 'PRIORITY PASS ACTIVATED' : 'WAITING FOR THE INTERNET'}</h1><p>${ok ? 'Your interest in future School Visit opportunities has been registered.' : 'Your request is kept on this device. It is sent as soon as you are online. It is not registered yet.'}</p><div class="ticket" style="text-align:left;margin:0 auto"><section><img alt="Maatram Foundation" src="${this.pack.has('ui/logo.png') ? this.pack.url('ui/logo.png') : ''}"><h2>PRIORITY PASS</h2><dl><dt>Name</dt><dd>${esc(this.profile.name)}</dd><dt>Activity</dt><dd>School Visit</dd><dt>Status</dt><dd>${ok ? 'Registered' : 'Waiting to be sent'}</dd>${p.date ? `<dt>Date</dt><dd>${esc(p.date)}</dd>` : ''}${p.ref ? `<dt>Reference</dt><dd>${esc(p.ref)}</dd>` : ''}</dl></section><aside><span style="font-size:54px">${icon('ticket')}</span><b>SCHOOL VISIT</b></aside></div>${end}`; void this.sound.play('fanfare', 'ui', .6); };
    const ask = (msg = '') => { box.innerHTML = `<h1>ARE YOU READY TO DO IT IN REAL LIFE?</h1><p>You have experienced how a School Visit works. Now you have an opportunity to create meaningful change in the real world.</p><p>If you are ready to contribute, let the Maatram team know.</p><div style="display:grid;justify-items:center;margin:8px 0"><button class="btn gold" data-k="pass" style="font-size:calc(17*var(--u));padding:calc(14*var(--u)) calc(34*var(--u))">${icon('ticket')}GET PRIORITY PASS</button></div><p role="alert" style="color:#ffb4a2;min-height:1.3em">${esc(msg)}</p><p style="color:var(--mut);font-size:.9em">Register your interest in upcoming School Visit volunteering opportunities. The Maatram team may contact you when a suitable opportunity becomes available.</p>${end.replace('btn gold" data-k="out"', 'btn line" data-k="out"')}`; };
    v.addEventListener('click', (e) => { const k = (e.target as HTMLElement).closest<HTMLElement>('[data-k]')?.dataset.k; if (k === 'out') this.exit(); if (k === 'ach') { close(); achievement(); } if (k === 'again') this.confirmRestart(() => { localStorage.setItem(this.key, JSON.stringify(fresh(GAME))); location.reload(); }); if (k === 'pass') this.consent(async () => { const b = q<HTMLButtonElement>('[data-k=pass]', box); b.disabled = true; b.textContent = 'Sending your request…'; const r = await this.request(); if (r.status === 'activated' || r.status === 'pending') { if (r.status === 'activated' && this.s.state === 'MISSION_COMPLETED') this.quest.to('PRIORITY_PASS_REQUESTED'); ticket(r); } else ask(r.message || 'Your request could not be sent. Please try again.'); }); });
    if (has) ticket(has); else ask();
  }
  private consent(yes: () => void) { const s = sheet('Your consent', `<p>Maatram will receive a request that says you are interested in School Visit volunteering. The team sees your name, student ID, location and contact details from your Maatram profile, and your learning score in this adventure. Nothing else from the game is shared.</p><div class="stack" style="margin-top:16px"><button class="btn gold" data-y>I agree, send my request</button><button class="btn line" data-no>Not now</button></div>`); q('[data-y]', s.el).onclick = () => { s.close(); yes(); }; q('[data-no]', s.el).onclick = s.close; }
  private request() { return new Promise<PassInfo>((ok) => { if (!this.bridge.embedded) { ok({ status: 'signin', message: 'Open this adventure in the Maatram app and sign in to get your Priority Pass.' }); return; } const t = setTimeout(() => done({ status: 'error', message: 'No answer yet. Please check your internet and try again.' }), 30000), done = (p: PassInfo) => { clearTimeout(t); this.passWait = null; this.pass = p; ok(p); }; this.passWait = done; this.bridge.send({ type: 'pass', consent: true }); }); }
}

import type { Pack } from './pack';
import { mouthAt, parse, type Lips } from './lips';
const TAPS = ['pointerup', 'touchend', 'click', 'keydown'] as const;
export type Bus = 'master' | 'music' | 'voice' | 'world' | 'ui';

/** Five volume channels, one voice at a time, music that steps back while someone speaks. */
export class Sound {
  ctx: AudioContext | null = null;
  vol: Record<Bus, number> = { master: 1, music: .55, voice: 1, world: .6, ui: .7 };
  muted = false;
  level = 0;
  private bus = {} as Record<Bus, GainNode>;
  private duck!: GainNode;
  private meter!: AnalyserNode;
  private buf = new Map<string, Promise<AudioBuffer | null>>();
  private speech: { src: AudioBufferSourceNode; end: () => void; at: number; rate: number; lips: Lips | null } | null = null;
  private loops = new Map<string, { src: AudioBufferSourceNode; gain: GainNode; name: string }>();
  private wave = new Uint8Array(512);
  failed = new Set<string>();
  constructor(private pack: Pack) {}

  /** Must be called from a tap, as browsers require. Keeps trying on every later tap until the sound really runs. */
  start() {
    this.want = true;
    if (this.ctx) { this.kick(); this.arm(); return; }
    try {
      const c = (this.ctx = new AudioContext({ latencyHint: 'balanced' })); // a little more room, so weak phones do not crackle
      c.onstatechange = () => { console.info('Sound:', c.state); if (c.state === 'running') this.hint(false); else if (this.want) this.arm(); };
      for (const b of ['master', 'music', 'voice', 'world', 'ui'] as Bus[]) { this.bus[b] = c.createGain(); if (b !== 'master') this.bus[b].connect(this.bus.master); }
      const lim = c.createDynamicsCompressor(); lim.threshold.value = -6; lim.ratio.value = 8;
      this.bus.master.connect(lim).connect(c.destination);
      this.duck = c.createGain(); this.duck.connect(this.bus.music);
      this.meter = c.createAnalyser(); this.meter.fftSize = 512; this.meter.connect(this.bus.voice);
      this.apply();
      this.kick(); this.arm();
    } catch (e) { console.warn('Sound is not available on this device', e); this.ctx = null; }
  }

  // Phones only let sound start inside a tap, and some (Android WebView, iPhone) need a real
  // sound played in that same tap. Until it runs, every tap tries again; after a few seconds
  // without sound a button says so, so it never fails without a word.
  private want = false;
  private armed: (() => void) | null = null;
  private waitHint = 0;
  private chip: HTMLButtonElement | null = null;
  private kick() {
    const c = this.ctx; if (!c) return;
    if (c.state !== 'running') c.resume().catch((e) => console.warn('Sound could not start yet:', e));
    try { const s = c.createBufferSource(); s.buffer = c.createBuffer(1, 1, c.sampleRate); s.connect(c.destination); s.start(0); } catch { /* the context is closing */ }
  }
  private arm() {
    if (this.armed || !this.ctx) return;
    const f = () => { if (!this.want || !this.ctx) return this.disarm(); this.kick(); if (this.ctx.state === 'running') this.disarm(); };
    for (const e of TAPS) addEventListener(e, f, true);
    this.armed = f;
    clearTimeout(this.waitHint); this.waitHint = window.setTimeout(() => { if (this.want && this.ctx && this.ctx.state !== 'running') this.hint(true); }, 2500);
  }
  private disarm() { if (this.armed) for (const e of TAPS) removeEventListener(e, this.armed, true); this.armed = null; }
  private hint(on: boolean) {
    if (!on) { this.chip?.remove(); this.chip = null; return; }
    if (this.chip) return;
    const b = (this.chip = document.createElement('button')); b.className = 'soundhint glass'; b.textContent = '🔊  Tap to turn on sound';
    b.onclick = (e) => { e.stopPropagation(); this.kick(); window.setTimeout(() => { if (this.ctx?.state === 'running') this.hint(false); }, 300); };
    document.body.append(b);
  }
  apply() { if (this.ctx) for (const b of Object.keys(this.bus) as Bus[]) this.bus[b].gain.setTargetAtTime(b === 'master' && this.muted ? 0 : this.vol[b], this.ctx.currentTime, .05); }

  private load(p: string) {
    let b = this.buf.get(p);
    if (!b) {
      b = this.pack.has(p) && this.ctx ? this.pack.need(p).then((d) => this.ctx ? this.ctx.decodeAudioData(d) : null).catch((e) => { this.failed.add(p); console.warn('This sound could not be played:', p, e); return null; }) : Promise.resolve(null);
      if (this.ctx) this.buf.set(p, b);
    }
    return b;
  }

  private len: Record<string, number> | null = null;
  private lengths() { return (this.len ??= this.pack.has('audio/loops.json') ? this.pack.json<Record<string, number>>('audio/loops.json') : {}); }
  async play(name: string, bus: Bus = 'world', gain = 1, rate = 1) {
    const b = await this.load(`audio/${name.startsWith('step_') ? name + (1 + Math.floor(Math.random() * 4)) : name}.mp3`);
    if (!b || !this.ctx) return;
    const s = this.ctx.createBufferSource(), g = this.ctx.createGain();
    s.buffer = b; s.playbackRate.value = rate; g.gain.value = gain;
    s.connect(g).connect(this.bus[bus]); s.start();
  }

  private wish = new Map<string, string>();
  /** Starts or cross-fades a loop. Empty name stops it. */
  async loop(slot: string, name: string, gain = 1, fade = 2, bus: Bus = slot === 'music' ? 'music' : 'world') {
    if (!this.ctx) return;
    this.wish.set(slot, name);
    const old = this.loops.get(slot), c = this.ctx;
    if (old && name && old.name === name) { old.gain.gain.setTargetAtTime(gain, c.currentTime, fade / 3); return; } // already playing: only the volume changes
    if (old) { old.gain.gain.setTargetAtTime(0, c.currentTime, fade / 3); old.src.stop(c.currentTime + fade * 1.6); this.loops.delete(slot); if (slot === 'music') setTimeout(() => { if (![...this.loops.values()].some((l) => l.name === old.name)) this.buf.delete(`audio/${old.name}.mp3`); }, fade * 1600 + 500); } // unpacked music takes 13 to 20 MB
    if (!name) return;
    const b = await this.load(`audio/${name}.mp3`);
    if (!b || !this.ctx || this.loops.has(slot) || this.wish.get(slot) !== name) return; // something else was asked for while this one was being fetched
    const s = c.createBufferSource(), g = c.createGain();
    // loops carry a little of their own start and end, so that the seam cannot be heard
    s.buffer = b; s.loop = true; const len = this.lengths()[name] ?? b.duration - .24; s.loopStart = .12; s.loopEnd = Math.min(b.duration, .12 + len); g.gain.value = 0; g.gain.setTargetAtTime(gain, c.currentTime, fade / 3);
    s.connect(g).connect(slot === 'music' ? this.duck : this.bus[bus]); s.start(0, .12);
    this.loops.set(slot, { src: s, gain: g, name });
  }
  fade(slot: string, gain: number, sec = 1) { const l = this.loops.get(slot); if (l && this.ctx) l.gain.gain.setTargetAtTime(gain, this.ctx.currentTime, sec / 3); }

  /** Speaks one line. Resolves true when it was heard to the end, false when there is no recording. */
  async say(id: string, rate = 1, muffled = false): Promise<boolean> {
    this.hush(); const mine = this.turn;
    const file = `voice/${id}.m4a`, b = await this.load(file);
    this.heard = [...this.heard.filter((f) => f !== file), file]; while (this.heard.length > 3) { const f = this.heard.shift()!; if (!this.soon.includes(f)) this.buf.delete(f); } // only the last lines stay unpacked, for "hear it again"
    if (b && this.ctx && this.ctx.state !== 'running' && this.want) await Promise.race([this.ctx.resume().catch(() => undefined), new Promise((r) => setTimeout(r, 400))]);
    if (mine !== this.turn) return true; // skipped, or another line took over while this one was being fetched
    if (!b || !this.ctx || this.ctx.state !== 'running') return false;
    return new Promise((ok) => {
      const c = this.ctx!, s = c.createBufferSource();
      s.buffer = b; s.playbackRate.value = rate;
      if (muffled) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 900; s.connect(f).connect(this.meter); } else s.connect(this.meter);
      const end = () => { if (this.speech?.src !== s) return; this.speech = null; this.duck.gain.setTargetAtTime(1, c.currentTime, .35); ok(true); };
      this.speech = { src: s, end, at: c.currentTime, rate, lips: this.lipsOf(id) };
      this.duck.gain.setTargetAtTime(.32, c.currentTime, .12);
      s.onended = end; s.start();
    });
  }
  private heard: string[] = [];
  private soon: string[] = [];
  /** Unpacks the lines that are probably spoken next, so a conversation never waits for a file. */
  ahead(ids: string[]) {
    const next = ids.map((id) => `voice/${id}.m4a`).filter((f) => this.pack.has(f)); if (!this.ctx) return;
    for (const f of this.soon) if (!next.includes(f) && !this.heard.includes(f)) this.buf.delete(f);
    this.soon = next; for (const f of next) void this.load(f);
  }
  private turn = 0;
  /** The number of the newest line. Only that one may speak, and nobody else can stop it. */
  get now() { return this.turn; }
  hush(line = this.turn) { if (line !== this.turn) return; this.turn++; const s = this.speech; if (s) { try { s.src.stop(); } catch { /* already finished */ } s.end(); } }
  get speaking() { return !!this.speech; }
  /** How long a voice line lasts in seconds; 0 when it has no recording or the sound is not running. */
  async length(id: string) { return this.ctx?.state === 'running' ? (await this.load(`voice/${id}.m4a`))?.duration ?? 0 : 0; }

  private lipCodes: Record<string, { c: string }> | null = null;
  private lipsOf(id: string) {
    try {
      this.lipCodes ??= this.pack.has('lips.json') ? this.pack.json<Record<string, { c: string }>>('lips.json') : {};
      const c = this.lipCodes[id]?.c; return c ? parse(c) : null;
    } catch (e) { console.warn('No lip sync:', e); this.lipCodes = {}; return null; } // the voice must never wait for the face
  }
  /** The moment of the line that is coming out of the speaker right now: the sound card's clock, less the time sound takes to get out. */
  private playedTo(s: { at: number; rate: number }) {
    const c = this.ctx!; let now = c.currentTime - (c.outputLatency || c.baseLatency || 0);
    if (c.state === 'running' && c.getOutputTimestamp) {
      const o = c.getOutputTimestamp(), d = (performance.now() - (o.performanceTime ?? 0)) / 1000;
      if (o.contextTime && o.performanceTime && d > -.5 && d < .5) now = o.contextTime + d;
    }
    return (now - s.at) * s.rate;
  }
  /** The speaking face's mouth shapes now, a little ahead of the sound as the eye expects. -1 when this line has no lip sync. */
  lips(out: Float32Array) {
    const s = this.speech; if (!s?.lips || !this.ctx) return -1;
    return mouthAt(s.lips, this.playedTo(s) + .03, out);
  }

  update() {
    if (!this.speech || !this.ctx) { this.level *= .8; return; }
    this.meter.getByteTimeDomainData(this.wave);
    let a = 0; for (const v of this.wave) a += (v - 128) ** 2;
    this.level += (Math.min(1, (Math.sqrt(a / this.wave.length) / 128) * 5.5) - this.level) * .45;
  }
  pause(on: boolean) { if (!this.ctx) return; this.want = !on; if (on) { this.disarm(); clearTimeout(this.waitHint); void this.ctx.suspend(); } else { this.kick(); this.arm(); } }
  dispose() { this.want = false; this.disarm(); clearTimeout(this.waitHint); this.hint(false); this.hush(); void this.ctx?.close(); this.ctx = null; }
}

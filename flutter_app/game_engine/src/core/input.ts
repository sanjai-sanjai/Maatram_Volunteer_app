/** Analog joystick, held buttons, camera drag (all multi-touch) and keyboard on computers. */
export class Input {
  x = 0; y = 0; run = false;
  dx = 0; dy = 0; zoom = 0;
  enabled = true;
  private keys = new Set<string>();
  private stick: { id: number; cx: number; cy: number; r: number } | null = null;
  private drag: { id: number; x: number; y: number } | null = null;
  onAction: () => void = () => {};
  onPause: () => void = () => {};
  private off: (() => void)[] = [];

  constructor(view: HTMLElement, private base: HTMLElement, private knob: HTMLElement, run: HTMLElement) {
    const on = <K extends keyof GlobalEventHandlersEventMap>(t: EventTarget, e: K, f: (v: any) => void, o?: AddEventListenerOptions) => { t.addEventListener(e, f as any, o); this.off.push(() => t.removeEventListener(e, f as any, o)); };
    on(base, 'pointerdown', (e: PointerEvent) => {
      if (this.stick) return;
      const b = base.getBoundingClientRect();
      this.stick = { id: e.pointerId, cx: b.left + b.width / 2, cy: b.top + b.height / 2, r: b.width * .36 };
      base.setPointerCapture(e.pointerId); base.classList.add('on'); this.moveStick(e); e.preventDefault();
    });
    on(base, 'pointermove', (e: PointerEvent) => { if (this.stick?.id === e.pointerId) this.moveStick(e); });
    const up = (e: PointerEvent) => { if (this.stick?.id === e.pointerId) { this.stick = null; this.x = this.y = 0; base.classList.remove('on'); knob.style.transform = ''; } };
    on(base, 'pointerup', up); on(base, 'pointercancel', up); on(base, 'lostpointercapture', up);
    // A tap switches running on or off; holding the button runs only while it is held.
    this.runEl = run; let downAt = 0, before = false;
    on(run, 'pointerdown', (e: PointerEvent) => { before = this.run; downAt = performance.now(); this.setRun(true); run.setPointerCapture(e.pointerId); e.preventDefault(); });
    const lift = () => { if (!downAt) return; const tap = performance.now() - downAt < 350; downAt = 0; this.setRun(tap ? !before : false); };
    for (const t of ['pointerup', 'pointercancel', 'lostpointercapture'] as const) on(run, t, lift);
    on(view, 'pointerdown', (e: PointerEvent) => { if (!this.drag) { this.drag = { id: e.pointerId, x: e.clientX, y: e.clientY }; view.setPointerCapture(e.pointerId); } });
    on(view, 'pointermove', (e: PointerEvent) => { if (this.drag?.id !== e.pointerId) return; this.dx += e.clientX - this.drag.x; this.dy += e.clientY - this.drag.y; this.drag.x = e.clientX; this.drag.y = e.clientY; });
    const end = (e: PointerEvent) => { if (this.drag?.id === e.pointerId) this.drag = null; };
    on(view, 'pointerup', end); on(view, 'pointercancel', end); on(view, 'lostpointercapture', end);
    on(view, 'wheel', (e: WheelEvent) => { this.zoom += Math.sign(e.deltaY); }, { passive: true });
    on(window, 'keydown', (e: KeyboardEvent) => {
      if ((e.target as HTMLElement)?.closest?.('input,select,textarea')) return;
      if (e.code === 'Escape') return this.onPause();
      const inUi = (e.target as HTMLElement)?.closest?.('button');
      if ((e.code === 'KeyE' || (e.code === 'Enter' && !inUi)) && !e.repeat) return this.onAction();
      if (/^(Arrow|Key[WASD]|Shift)/.test(e.code)) { this.keys.add(e.code); if (e.code.startsWith('Arrow')) e.preventDefault(); }
    });
    on(window, 'keyup', (e: KeyboardEvent) => this.keys.delete(e.code));
    on(window, 'blur', () => this.reset());
  }

  private moveStick(e: PointerEvent) {
    const s = this.stick!, x = (e.clientX - s.cx) / s.r, y = (e.clientY - s.cy) / s.r, l = Math.hypot(x, y), k = l > 1 ? 1 / l : 1;
    this.knob.style.transform = `translate(${x * k * s.r}px,${y * k * s.r}px)`;
    const m = Math.min(1, l), v = m < .12 ? 0 : (m - .12) / .88;
    this.x = l ? (x / l) * v : 0; this.y = l ? (-y / l) * v : 0;
  }

  /** Right and forward, 0..1 in length. */
  axis(): [number, number] {
    if (!this.enabled) return [0, 0];
    const k = (a: string, b: string) => (this.keys.has(a) || this.keys.has(b) ? 1 : 0);
    let x = this.x + k('ArrowRight', 'KeyD') - k('ArrowLeft', 'KeyA'), y = this.y + k('ArrowUp', 'KeyW') - k('ArrowDown', 'KeyS');
    const l = Math.hypot(x, y);
    if (l > 1) { x /= l; y /= l; }
    return [x, y];
  }
  get running() { return this.run || this.keys.has('ShiftLeft') || this.keys.has('ShiftRight'); }
  look(): [number, number] { const r: [number, number] = [this.dx, this.dy]; this.dx = this.dy = 0; return this.enabled ? r : [0, 0]; }
  private runEl: HTMLElement | null = null;
  setRun(on: boolean) { this.run = on; this.runEl?.classList.toggle('on', on); this.runEl?.setAttribute('aria-pressed', String(on)); }
  reset() { this.keys.clear(); this.x = this.y = 0; this.setRun(false); this.stick = null; this.drag = null; this.base.classList.remove('on'); this.knob.style.transform = ''; }
  dispose() { for (const f of this.off) f(); this.off = []; }
}

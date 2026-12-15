import type { Save } from './quest';
/** Only these messages are understood; everything else is ignored. */
export interface Profile { name: string; key: string; photo?: string; save?: unknown; settings?: Record<string, unknown>; pass?: PassInfo | null; signedIn: boolean }
export interface PassInfo { status: 'activated' | 'pending' | 'error' | 'signin'; ref?: string; date?: string; message?: string; already?: boolean }
type In = { type: 'profile'; profile: Profile } | { type: 'pause' | 'resume' | 'back' | 'dispose' } | { type: 'pass'; pass: PassInfo };
export type Out = { type: 'ready' } | { type: 'initialized'; ms: number; bytes: number } | { type: 'loading'; done: number; total: number } | { type: 'character'; value: string } | { type: 'checkpoint'; save: Save; score: number } | { type: 'paused' | 'resumed' | 'exit' | 'restart' } | { type: 'completed'; save: Save; score: number } | { type: 'pass'; consent: true } | { type: 'settings'; settings: Record<string, unknown> } | { type: 'error'; message: string };

const str = (x: unknown, n: number) => (typeof x === 'string' ? x.replace(/[\u0000-\u001f]/g, '').slice(0, n) : '');
export function parse(d: unknown): In | null {
  if (typeof d === 'string') { if (d.length > 200_000) return null; try { d = JSON.parse(d); } catch { return null; } }
  const m = d as any;
  if (!m || m.to !== 'maatram-game' || typeof m.type !== 'string') return null;
  if (['pause', 'resume', 'back', 'dispose'].includes(m.type)) return { type: m.type };
  if (m.type === 'pass' && m.pass && ['activated', 'pending', 'error', 'signin'].includes(m.pass.status)) return { type: 'pass', pass: { status: m.pass.status, ref: str(m.pass.ref, 40), date: str(m.pass.date, 40), message: str(m.pass.message, 200), already: m.pass.already === true } };
  if (m.type === 'profile' && m.profile) {
    const p = m.profile, photo = str(p.photo, 150_000);
    return { type: 'profile', profile: { name: str(p.name, 60) || 'Volunteer', key: str(p.key, 80) || 'guest', signedIn: p.signedIn === true, photo: /^(data:image\/|https:\/\/|blob:)/.test(photo) ? photo : undefined, save: p.save, settings: typeof p.settings === 'object' && p.settings ? p.settings : undefined, pass: p.pass ? (parse({ to: 'maatram-game', type: 'pass', pass: p.pass }) as any)?.pass ?? null : null } };
  }
  return null;
}

export class Bridge {
  on: (m: In) => void = () => {};
  private app = (window as any).MaatramApp as { postMessage(s: string): void } | undefined;
  readonly embedded = !!this.app || window.parent !== window;
  private hear = (e: MessageEvent) => { if (e.source !== window.parent || e.origin !== location.origin) return; const m = parse(e.data); if (m) this.on(m); };
  constructor() {
    if (this.app) (window as any).maatramReceive = (s: string) => { const m = parse(s); if (m) this.on(m); };
    else window.addEventListener('message', this.hear);
  }
  send(m: Out) {
    const s = JSON.stringify({ from: 'maatram-game', ...m });
    if (this.app) this.app.postMessage(s); else if (window.parent !== window) window.parent.postMessage(s, location.origin);
  }
  dispose() { window.removeEventListener('message', this.hear); }
}

import './ui.css';
import { Bridge, type Profile } from './core/bridge';
import { Pack } from './core/pack';
import { el, esc, icon, q } from './core/ui';

/** `later` names the files a game does not need for its menu.
 * Every adventure is one entry here plus its own pack in packs/. See docs/ADDING_A_GAME.md. */
const GAMES: Record<string, { title: string; later: (p: string) => boolean; load: () => Promise<{ create(p: Pack, b: Bridge, u: Profile, c: HTMLCanvasElement): { boot(f: (k: number) => void): Promise<void>; menu(): Promise<void> } }> }> = {
  school_visit: { title: 'School Visit', later: (p) => /^(voice\/|audio\/m_|people\/(grad|mother|father|player_[mf])\.)/.test(p), load: async () => { const m = await import('./games/school-visit/story'); return { create: (p, b, u, c) => new m.SchoolVisit(p, b, u, c) }; } },
};

const P = new URLSearchParams(location.search), id = P.get('game') ?? 'school_visit', mb = (n: number) => (n / 1048576).toFixed(n < 10485760 ? 1 : 0) + ' MB';
const bridge = new Bridge();
el(`<div class="rot" role="status"><span>${icon('rotate')}</span><b>Please turn your phone sideways</b></div>`);

function problem(title: string, text: string, retry = true) {
  document.querySelector('.load')?.remove();
  const b = el(`<section class="load" role="alert"><h1>${esc(title)}</h1><p>${esc(text)}</p><div style="display:flex;gap:12px">${retry ? '<button class="btn gold" data-r>Try again</button>' : ''}<button class="btn line" data-x>Back to the app</button></div></section>`);
  if (retry) q('[data-r]', b).onclick = () => location.reload(); q('[data-x]', b).onclick = () => { bridge.send({ type: 'exit' }); if (!bridge.embedded) history.back(); };
  bridge.send({ type: 'error', message: title });
}
const profile = new Promise<Profile>((ok) => {
  const guest: Profile = { name: 'Volunteer', key: 'guest', signedIn: false };
  if (!bridge.embedded) { ok(guest); return; }
  const t = setTimeout(() => ok(guest), 8000); bridge.on = (m) => { if (m.type === 'profile') { clearTimeout(t); ok(m.profile); } else if (m.type === 'back') bridge.send({ type: 'exit' }); }; bridge.send({ type: 'ready' });
});

async function main() {
  const t0 = performance.now(), game = GAMES[id]; if (!game) { problem('This adventure is not here yet', 'Please choose another one in the app.', false); return; }
  const test = document.createElement('canvas').getContext('webgl2'); if (!test || typeof WebAssembly !== 'object') { problem('This device cannot play 3D adventures', 'It needs WebGL 2 and WebAssembly. Please update your browser or Android System WebView, or try another device.', false); return; }
  test.getExtension('WEBGL_lose_context')?.loseContext();
  const user = await profile, raw = P.get('pack') ?? `packs/${id}/`, base = new URL(raw.endsWith('/') ? raw : raw + '/', location.href).href, pack = new Pack(base, P.get('local') !== '1');
  try { await pack.open(); } catch (e) { console.error(e); problem('The game files are not available', 'Please check your internet connection and try again.'); return; }
  const need = await pack.missing(), box = el(`<section class="load"><h1 style="font:400 calc(40*var(--u))/1 Brush;color:#ffd34d">${esc(game.title)}</h1><p data-t></p><div class="bar" role="progressbar" aria-label="Loading" aria-valuemin="0" aria-valuemax="100"><i></i></div><div data-b style="display:flex;gap:12px"></div></section>`), tx = q('[data-t]', box), bar = q('i', box);
  const set = (k: number, t?: string) => { bar.style.width = `${Math.round(k * 100)}%`; bar.parentElement!.setAttribute('aria-valuenow', String(Math.round(k * 100))); if (t !== undefined) tx.textContent = t; };
  if (need > 0 && P.get('local') !== '1') { tx.textContent = `This adventure needs ${mb(need)} on your device. It is kept there, so it opens faster next time.`; await new Promise<void>((ok) => { const b = el(`<button class="btn gold">${icon('download')}Download ${mb(need)}</button>`, q('[data-b]', box)); b.onclick = () => { b.remove(); ok(); }; const x = el('<button class="btn line">Not now</button>', q('[data-b]', box)); x.onclick = () => { bridge.send({ type: 'exit' }); if (!bridge.embedded) history.back(); }; b.addEventListener('click', () => x.remove()); }); }
  let last = 0; try { await pack.prepare((d, t) => { set((d / t) * .5, need > 0 ? `Downloading ${mb(d)} of ${mb(t)}` : 'Opening the adventure…'); if (d - last > 1e6 || d === t) { last = d; bridge.send({ type: 'loading', done: d, total: t }); } }, undefined, game.later); } catch (e) { console.error(e); problem('The download stopped', 'What has arrived is kept. Try again to continue from there.'); return; }
  const canvas = document.getElementById('view') as HTMLCanvasElement, g = (await game.load()).create(pack, bridge, user, canvas);
  set(.5, 'Building the school…'); await g.boot((k) => set(.5 + k * .5)); (window as any).game = g; if (P.get('perf') === '1') void import('./core/perf').then((m) => m.watch(g)); bridge.send({ type: 'initialized', ms: Math.round(performance.now() - t0), bytes: pack.manifest.total }); const shown = setInterval(() => { if (document.querySelector('.menu')) { clearInterval(shown); box.remove(); } }, 40); await g.menu();
}
addEventListener('unhandledrejection', (e) => { console.error(e.reason?.stack ?? e.reason); bridge.send({ type: 'error', message: String(e.reason?.message ?? e.reason).slice(0, 200) }); });
addEventListener('contextmenu', (e) => e.preventDefault());
main().catch((e) => { console.error(e?.stack ?? e); problem('The adventure could not start', String(e?.message ?? e).slice(0, 160)); });

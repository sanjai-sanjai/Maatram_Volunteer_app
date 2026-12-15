const I: Record<string, string> = {
  run: '<circle cx="14.5" cy="4" r="1.7"/><path d="m6 9 4-2.5 4 2-2.5 4.5 3.500 2.500-1 5M11.500 13 9 16l-5 .5M14 8.500l2.500 2.500h3"/>',
  hand: '<path d="M8 12V5.500a1.500 1.500 0 0 1 3 0V11m0-.5v-6a1.500 1.500 0 0 1 3 0V11m0-4.500a1.500 1.500 0 0 1 3 0V12m0-2.500a1.500 1.500 0 0 1 3 0V15a6 6 0 0 1-6 6h-2c-2.500 0-3.800-1-5-3l-3-5a1.500 1.500 0 0 1 2.600-1.500L8 14"/>',
  talk: '<path d="M4 5h12v8H9l-4 3.500V13H4zM19 9h1.500v7H20v3l-3.500-3H12"/>', bag: '<path d="M6 8h12a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2Z"/><path d="M8 8V6a4 4 0 0 1 8 0v2M8 14h8"/>',
  list: '<path d="M9 6h11M9 12h11M9 18h11M4 6l1 1 1.500-2M4 12l1 1 1.500-2M4 18l1 1 1.500-2"/>', gear: '<circle cx="12" cy="12" r="3"/><path d="M12 3v3m0 12v3M3 12h3m12 0h3M5.600 5.600l2.200 2.200m8.400 8.400 2.200 2.200M5.600 18.400l2.200-2.200m8.400-8.400 2.200-2.200"/>',
  pause: '<path d="M8 5v14M16 5v14"/>', play: '<path d="m7 4 13 8-13 8z"/>', sound: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16.500 8.500a5 5 0 0 1 0 7M19 6a8.500 8.500 0 0 1 0 12"/>', mute: '<path d="M4 9v6h4l5 4V5L8 9zM17 9.500l5 5m0-5-5 5"/>',
  book: '<path d="M12 6c-2-1.500-5-2-9-2v14c4 0 7 .5 9 2 2-1.500 5-2 9-2V4c-4 0-7 .5-9 2Zm0 0v14"/>', map: '<path d="m9 4-6 2v14l6-2 6 2 6-2V4l-6 2zM9 4v14M15 6v14"/>', close: '<path d="m6 6 12 12M18 6 6 18"/>', replay: '<path d="M4 12a8 8 0 1 0 2.500-5.800L4 8.500M4 4v4.500h4.500"/>',
  skip: '<path d="m5 5 9 7-9 7zM19 5v14"/>', prev: '<path d="m15 5-7 7 7 7"/>', next: '<path d="m9 5 7 7-7 7"/>', wide: '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>', check: '<path d="m5 12.500 4.500 4.500L19 7"/>', usb: '<path d="M8 3h8v5H8zM6.500 8h11v11a2 2 0 0 1-2 2h-7a2 2 0 0 1-2-2zM10.500 5.500h.01M13.500 5.500h.01"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.500 2"/>', star: '<path d="m12 3 2.700 5.700 6.300.8-4.600 4.300 1.200 6.200L12 17l-5.600 3 1.200-6.200L3 9.500l6.300-.8z"/>', rotate: '<rect x="8" y="3" width="8" height="14" rx="1.500"/><path d="M4 15c0 3.500 3 6 7 6m0 0-2-2m2 2-2 2M20 9a7 7 0 0 0-2-4"/>', door: '<path d="M6 21V4l10-1v18M6 21H4m2 0h14m-4 0V5h2v16M13 12h.01"/>', school: '<path d="M3 21V10l9-6 9 6v11zM9 21v-6h6v6M12 9.500h.01"/>', screen: '<rect x="3" y="4" width="18" height="12" rx="1.500"/><path d="M8 20h8m-4-4v4"/>', ticket: '<path d="M3 8a2 2 0 0 0 2-2h14a2 2 0 0 0 2 2v2.500a1.500 1.500 0 0 0 0 3V16a2 2 0 0 0-2 2H5a2 2 0 0 0-2-2v-2.500a1.500 1.500 0 0 0 0-3zM14 7v2m0 3v1m0 3v1"/>', eye: '<path d="M2 12s3.500-7 10-7 10 7 10 7-3.500 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>', download: '<path d="M12 4v11m0 0-4-4m4 4 4-4M4 20h16"/>', trash: '<path d="M5 7h14M9 7V4h6v3m-8 0 1 13h8l1-13"/>',
};
export const icon = (n: string) => `<svg viewBox="0 0 24 24" aria-hidden="true">${I[n] ?? I.star}</svg>`;
export const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

/** Small helper: builds one element from markup and puts it on the page. */
export function el<T extends HTMLElement = HTMLElement>(html: string, parent: HTMLElement = document.getElementById('ui')!): T {
  const t = document.createElement('template'); t.innerHTML = html.trim();
  const e = t.content.firstElementChild as T; parent.append(e); return e;
}
export const q = <T extends HTMLElement = HTMLElement>(s: string, r: ParentNode = document) => r.querySelector(s) as T;

/** A window above the game. Keeps the keyboard inside and closes on Escape. */
export function sheet(title: string, body: string, onClose?: () => void, full = false) {
  const was = document.activeElement as HTMLElement | null;
  const s = el(`<div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(title)}"><div class="card glass ${full ? 'full' : ''}"><h2><span>${esc(title)}</span><button class="round" data-x aria-label="Close">${icon('close')}</button></h2>${body}</div></div>`);
  let open = true;
  const close = () => { if (!open) return; open = false; s.remove(); was?.focus?.(); onClose?.(); };
  q('[data-x]', s).onclick = close;
  s.addEventListener('pointerdown', (e) => { if (e.target === s) close(); });
  s.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.stopPropagation(); close(); }
    if (e.key !== 'Tab') return;
    const f = [...s.querySelectorAll<HTMLElement>('button,input')].filter((x) => !x.hidden), a = f[0], z = f[f.length - 1];
    if (e.shiftKey && document.activeElement === a) { z.focus(); e.preventDefault(); } else if (!e.shiftKey && document.activeElement === z) { a.focus(); e.preventDefault(); }
  });
  q('[data-x]', s).focus();
  return { el: s, close };
}

export class Hud {
  root: HTMLElement; map: HTMLCanvasElement; stick: HTMLElement; knob: HTMLElement; run: HTMLElement; act: HTMLButtonElement; mission: HTMLElement; mark: HTMLElement; name: HTMLElement;
  private small = 0;
  on: Partial<Record<'act' | 'map' | 'bag' | 'list' | 'gear' | 'pause' | 'sound', () => void>> = {};
  constructor(game: string, player: string, face: string) {
    this.mark = el(`<div class="mark" hidden aria-hidden="true"><em></em><i><b>!</b></i><span></span></div>`);
    this.name = el(`<div class="name" aria-hidden="true" hidden>${esc(player)}</div>`);
    const b = (k: string, t: string) => `<button class="round" data-k="${k}" aria-label="${t}">${icon(k)}</button>`;
    this.root = el(`<div class="hud" style="inset:0" hidden>
      <button class="map" data-k="map" aria-label="Open the campus map" style="position:absolute"><canvas width="360" height="360"></canvas><b>N</b><em>${icon('wide')}</em></button>
      <div class="brand" style="position:absolute"><small>VOLUNTEER ADVENTURE</small><span>${esc(game)}</span></div>
      <div class="top" style="position:absolute"><div class="who"><img alt="" src="${face}"><b>${esc(player)}</b></div>${b('bag', 'Open your bag')}${b('list', 'Show the mission')}${b('sound', 'Turn sound off')}${b('gear', 'Settings')}${b('pause', 'Pause')}</div>
      <div class="stick" style="position:absolute" role="application" aria-label="Movement joystick"><i></i></div>
      <div class="acts" style="position:absolute"><button class="big hot" data-k="act" hidden></button><button class="big" data-run aria-label="Run" aria-pressed="false">${icon('run')}<span>RUN</span></button></div>
      <section class="mission glass off" style="position:absolute" role="status" aria-live="polite"><div class="ic"></div><div><small></small><h2></h2><p></p></div><span class="pill" hidden></span></section></div>`);
    this.map = q('canvas', this.root); this.stick = q('.stick', this.root); this.knob = q('i', this.stick); this.run = q('[data-run]', this.root); this.act = q('[data-k=act]', this.root); this.mission = q('.mission', this.root);
    this.root.addEventListener('click', (e) => { const k = (e.target as HTMLElement).closest<HTMLElement>('[data-k]')?.dataset.k as keyof Hud['on'] | undefined; if (k) this.on[k]?.(); });
  }
  show(v: boolean) { this.root.hidden = !v; if (!v) { this.mark.hidden = true; } }
  mute(m: boolean) { const b = q('[data-k=sound]', this.root); b.innerHTML = icon(m ? 'mute' : 'sound'); b.setAttribute('aria-label', m ? 'Turn sound on' : 'Turn sound off'); }
  action(label: string | null, ic = 'hand') {
    if (!label) { this.act.hidden = true; return; }
    if (this.act.hidden || this.act.dataset.l !== label) { this.act.innerHTML = icon(ic) + `<span>${esc(label)}</span>`; this.act.dataset.l = label; this.act.setAttribute('aria-label', label); this.act.hidden = false; }
  }
  /** Large in the centre first, then a slim bar that leaves the view free. */
  objective(kicker: string, title: string, text: string, ic: string, sec = 4.2) {
    const m = this.mission;
    q('.ic', m).innerHTML = icon(ic); q('small', m).textContent = kicker; q('h2', m).textContent = title; q('p', m).textContent = text;
    m.classList.remove('small'); m.classList.add('off'); clearTimeout(this.small);
    // never on top of a message that is still being read
    const wait = Math.max(0, toastEnd - performance.now());
    this.small = window.setTimeout(() => { m.classList.remove('off'); this.small = window.setTimeout(() => m.classList.add('small'), sec * 1000); }, wait);
  }
  again() { const m = this.mission; m.classList.remove('small'); clearTimeout(this.small); this.small = window.setTimeout(() => m.classList.add('small'), 4200); }
  clear() { this.mission.classList.add('off'); clearTimeout(this.small); }
  far(m: number | null) { const p = q('.pill', this.mission); p.hidden = m === null; if (m !== null) { const t = `${Math.max(1, Math.round(m))} m ahead`; if (p.textContent !== t) p.textContent = t; } }
}

let toastEl: HTMLElement | null = null, toastT = 0, toastEnd = 0;
export function toast(kicker: string, title: string, sec = 2.6) {
  toastEl?.remove(); clearTimeout(toastT);
  const t = (toastEl = el(`<div class="toast glass" role="status"><small>${esc(kicker)}</small><h2>${esc(title)}</h2></div>`));
  toastEnd = performance.now() + sec * 1000;
  toastT = window.setTimeout(() => t.remove(), sec * 1000);
}

/** The gold emblem on the completion screen. */
export function emblem(c: HTMLCanvasElement) {
  c.width = c.height = 480; const g = c.getContext('2d')!; g.translate(240, 240);
  const gold = g.createLinearGradient(-160, -200, 160, 200); for (const [k, v] of [[0, '#fff3c9'], [.3, '#f5c542'], [.55, '#a96f0c'], [.75, '#ffdf85'], [1, '#c98d17']] as const) gold.addColorStop(k, v);
  const rays = g.createRadialGradient(0, 0, 60, 0, 0, 235); rays.addColorStop(0, 'rgba(255,205,80,.55)'); rays.addColorStop(1, 'rgba(255,205,80,0)');
  g.fillStyle = rays; for (let i = 0; i < 24; i++) { g.rotate(Math.PI / 12); g.beginPath(); g.moveTo(-9, 0); g.lineTo(0, -235 + (i % 2) * 45); g.lineTo(9, 0); g.fill(); }
  g.fillStyle = gold; g.beginPath(); for (let i = 0; i < 40; i++) { const r = i % 2 ? 158 : 172, a = (i / 40) * Math.PI * 2; g.lineTo(Math.cos(a) * r, Math.sin(a) * r); } g.closePath(); g.shadowColor = 'rgba(0,0,0,.6)'; g.shadowBlur = 24; g.fill(); g.shadowBlur = 0;
  const inner = g.createRadialGradient(-30, -50, 10, 0, 0, 140); inner.addColorStop(0, '#5a4110'); inner.addColorStop(1, '#1c1303'); g.fillStyle = inner; g.beginPath(); g.arc(0, 0, 136, 0, 7); g.fill(); g.lineWidth = 5; g.strokeStyle = gold; g.stroke(); g.beginPath(); g.arc(0, 0, 122, 0, 7); g.lineWidth = 1.500; g.stroke();
  // an open book with a rising sun: hope through learning
  g.fillStyle = g.strokeStyle = gold; g.beginPath(); g.arc(0, 18, 40, Math.PI, 0); g.fill(); g.lineWidth = 7; g.lineCap = 'round'; for (let i = 0; i < 7; i++) { const a = Math.PI + (i / 6) * Math.PI; g.beginPath(); g.moveTo(Math.cos(a) * 52, 18 + Math.sin(a) * 52); g.lineTo(Math.cos(a) * 72, 18 + Math.sin(a) * 72); g.stroke(); }
  g.lineWidth = 8; g.beginPath(); g.moveTo(0, 74); g.quadraticCurveTo(-34, 46, -84, 50); g.lineTo(-84, 22); g.quadraticCurveTo(-34, 18, 0, 44); g.quadraticCurveTo(34, 18, 84, 22); g.lineTo(84, 50); g.quadraticCurveTo(34, 46, 0, 74); g.closePath(); g.fillStyle = '#241803'; g.fill(); g.stroke(); g.beginPath(); g.moveTo(0, 44); g.lineTo(0, 74); g.stroke();
}

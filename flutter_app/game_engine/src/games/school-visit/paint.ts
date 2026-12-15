// Everything that is written or drawn on a surface in the school: signs, notices, the board and the slides.
export interface Slide { id: number; layout: 'hero' | 'photo' | 'path' | 'steps' | 'nofee'; title: string; ta?: string; text?: string; points?: string[]; icons?: string[]; note?: string; links?: string[]; image?: string; voice: string[]; confirm: boolean }
type G = CanvasRenderingContext2D;
export const art: Record<string, CanvasImageSource & { width: number; height: number }> = {};
const T = 'Mukta, Pop, sans-serif', E = 'Pop, Mukta, sans-serif';

function text(g: G, s: string, x: number, y: number, size: number, o: { c?: string; w?: number; f?: string; max?: number; al?: CanvasTextAlign; line?: number; lines?: number } = {}) {
  const f = o.f ?? E, w = o.w ?? 600; g.textAlign = o.al ?? 'center'; g.textBaseline = 'middle'; g.fillStyle = o.c ?? '#fff';
  for (;;) {
    g.font = `${w} ${size}px ${f}`;
    const rows: string[] = []; let r = '';
    for (const a of s.split(' ')) { const t = r ? r + ' ' + a : a; if (o.max && g.measureText(t).width > o.max && r) { rows.push(r); r = a; } else r = t; }
    rows.push(r);
    const wide = o.max ? Math.max(...rows.map((v) => g.measureText(v).width)) > o.max : false;
    if ((rows.length > (o.lines ?? 1) || wide) && size > 8) { size *= .94; continue; }
    const h = size * (o.line ?? 1.3); rows.forEach((v, i) => g.fillText(v, x, y + (i - (rows.length - 1) / 2) * h)); return rows.length * h;
  }
}
const rr = (g: G, x: number, y: number, w: number, h: number, r: number) => { g.beginPath(); g.roundRect(x, y, w, h, r); };

/** Line icons drawn in a 24 box, for slides and posters. */
const ICON: Record<string, string> = {
  cap: 'M2 9l10-5 10 5-10 5zM6 11.500V16c2 2 10 2 12 0v-4.500M22 9v6', school: 'M3 21V10l9-6 9 6v11zM9 21v-6h6v6', heart: 'M12 20S4 15 4 9a4 4 0 0 1 8-1.500A4 4 0 0 1 20 9c0 6-8 11-8 11z', bag: 'M4 8h16v11H4zM9 8V5h6v3M4 13h16', people: 'M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM2.500 20c0-4 2.500-6 5.500-6s5.500 2 5.500 6M16.500 11.500a2.500 2.500 0 1 0 0-5M16 14.500c3 0 5.500 1.500 5.500 5',
  gear: 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM12 2.500v4M12 17.500v4M2.500 12h4M17.500 12h4M5.300 5.300l2.800 2.800M15.900 15.900l2.800 2.800M5.300 18.700l2.800-2.800M15.900 8.100l2.800-2.800', book: 'M12 6c-2-1.500-5-2-9-2v14c4 0 7 .5 9 2 2-1.500 5-2 9-2V4c-4 0-7 .5-9 2zM12 6v14', star: 'M12 3l2.700 5.700 6.300.8-4.600 4.300 1.200 6.200L12 17l-5.600 3 1.200-6.200L3 9.500l6.300-.8z', check: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM8 12.500l3 3 5-6', eye: 'M2 12s3.500-7 10-7 10 7 10 7-3.500 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
};
export function glyph(g: G, n: string, x: number, y: number, s: number, c: string, w = 1.8) { g.save(); g.translate(x - s / 2, y - s / 2); g.scale(s / 24, s / 24); g.strokeStyle = c; g.lineWidth = w; g.lineCap = g.lineJoin = 'round'; g.stroke(new Path2D(ICON[n] ?? ICON.star)); g.restore(); }

function photo(g: G, k: string | undefined, x: number, y: number, w: number, h: number, r: number) {
  const im = k ? art[k] : undefined; g.save(); rr(g, x, y, w, h, r); g.clip();
  if (im) { const s = Math.max(w / im.width, h / im.height); g.drawImage(im, x + (w - im.width * s) / 2, y + (h - im.height * s) / 2, im.width * s, im.height * s); } else { const l = g.createLinearGradient(x, y, x + w, y + h); l.addColorStop(0, '#f7dc8b'); l.addColorStop(1, '#e0a12c'); g.fillStyle = l; g.fillRect(x, y, w, h); }
  g.restore();
}

/** One slide, always laid out for 1600 x 900 and scaled to the canvas. */
export function drawSlide(g: G, W: number, H: number, s: Slide, total: number) {
  g.save(); g.scale(W / 1600, H / 900);
  const bg = g.createLinearGradient(0, 0, 1600, 900); bg.addColorStop(0, '#fffaf0'); bg.addColorStop(1, '#fbeed0'); g.fillStyle = bg; g.fillRect(0, 0, 1600, 900);
  g.fillStyle = 'rgba(245,190,60,.2)'; g.beginPath(); g.arc(1600, 900, 420, 0, 7); g.fill(); g.fillStyle = 'rgba(245,190,60,.14)'; g.beginPath(); g.arc(0, 0, 300, 0, 7); g.fill();
  const ink = '#2b1a08', gold = '#c5830e', P = s.points ?? [];
  const logo = art.logo; const lg = (x: number, y: number, h: number) => { if (logo) g.drawImage(logo, x, y, (logo.width / logo.height) * h, h); };
  if (s.layout === 'hero') {
    photo(g, s.image, 700, 0, 900, 900, 0);
    const f = g.createLinearGradient(640, 0, 1120, 0); f.addColorStop(0, '#fff9ec'); f.addColorStop(1, 'rgba(255,249,236,0)'); g.fillStyle = f; g.fillRect(640, 0, 500, 900);
    lg(90, 70, 118); g.fillStyle = gold; g.fillRect(90, 268, 120, 10);
    text(g, s.title, 90, 400, 104, { c: ink, w: 700, al: 'left', max: 760, lines: 2, line: 1.08 }); text(g, s.ta ?? '', 90, 590, 58, { c: gold, w: 800, f: T, al: 'left', max: 740, lines: 2 });
    (s.links ?? []).forEach((l, i) => { g.fillStyle = '#2b1a08'; rr(g, 90, 690 + i * 78, 560, 64, 32); g.fill(); text(g, l, 370, 723 + i * 78, 29, { c: '#ffe19a', max: 520 }); });
  } else {
    lg(1600 - 90 - 206, 56, 92); g.fillStyle = gold; g.fillRect(90, 74, 12, 78); text(g, s.title, 126, 114, 66, { c: ink, w: 700, al: 'left', max: 1120 });
    if (s.layout === 'photo') {
      photo(g, s.image, 850, 200, 660, 560, 36); let y = 236;
      if (s.text) { text(g, s.text, 90, 320, 44, { c: ink, w: 500, al: 'left', max: 700, lines: 3, line: 1.35 }); y = 452; }
      const gap = Math.min(134, (760 - y) / P.length);
      P.forEach((p, i) => { const v = y + gap * (i + .5); g.fillStyle = '#f6c344'; g.beginPath(); g.arc(138, v, 42, 0, 7); g.fill(); glyph(g, s.icons?.[i] ?? 'star', 138, v, 48, '#2b1a08'); text(g, p, 208, v, 41, { c: ink, al: 'left', max: 600 }); });
    } else if (s.layout === 'path') {
      photo(g, s.image, 90, 200, 1420, 330, 36);
      P.forEach((p, i) => { const x = 330 + i * 470; g.fillStyle = '#f6c344'; g.beginPath(); g.arc(x, 620, 72, 0, 7); g.fill(); g.lineWidth = 8; g.strokeStyle = '#fff6df'; g.stroke(); glyph(g, s.icons?.[i] ?? 'star', x, 620, 80, '#2b1a08'); text(g, p, x, 738, 46, { c: ink, w: 700 }); if (i < P.length - 1) { g.strokeStyle = gold; g.lineWidth = 9; g.lineCap = 'round'; g.beginPath(); g.moveTo(x + 110, 620); g.lineTo(x + 350, 620); g.moveTo(x + 318, 590); g.lineTo(x + 350, 620); g.lineTo(x + 318, 650); g.stroke(); } });
    } else if (s.layout === 'steps') {
      g.strokeStyle = '#eebb3d'; g.lineWidth = 10; g.setLineDash([4, 22]); g.lineCap = 'round'; g.beginPath(); g.moveTo(210, 420); g.lineTo(1390, 420); g.stroke(); g.setLineDash([]);
      P.forEach((p, i) => { const x = 210 + i * 295; g.fillStyle = '#fff'; rr(g, x - 130, 290, 260, 340, 30); g.shadowColor = 'rgba(120,80,0,.25)'; g.shadowBlur = 26; g.shadowOffsetY = 8; g.fill(); g.shadowColor = 'transparent'; g.fillStyle = '#f6c344'; g.beginPath(); g.arc(x, 400, 66, 0, 7); g.fill(); glyph(g, s.icons?.[i] ?? 'star', x, 400, 74, '#2b1a08'); text(g, p, x, 528, 38, { c: ink, w: 700, max: 236 }); text(g, `Step ${i + 1}`, x, 580, 28, { c: gold }); });
    } else {
      g.lineWidth = 34; g.strokeStyle = '#c8321f'; g.beginPath(); g.arc(390, 470, 210, 0, 7); g.stroke(); text(g, '₹', 390, 482, 270, { c: '#2b1a08', w: 700 }); g.beginPath(); g.moveTo(242, 322); g.lineTo(538, 618); g.stroke();
      text(g, s.text ?? '', 700, 440, 58, { c: ink, w: 600, al: 'left', max: 800, lines: 5, line: 1.32 });
    }
    if (s.note) { g.fillStyle = '#2b1a08'; rr(g, 90, 792, 1290, 70, 35); g.fill(); text(g, s.note, 735, 828, 31, { c: '#ffe19a', w: 500, max: 1230 }); }
  }
  g.fillStyle = '#f6c344'; rr(g, 1420, 800, 120, 56, 28); g.fill(); text(g, `${s.id} / ${total}`, 1480, 830, 28, { c: ink, w: 700 });
  g.restore();
}

export function bootScreen(g: G, W: number, H: number, k: number) {
  g.fillStyle = '#0c1018'; g.fillRect(0, 0, W, H); const l = art.logoLight; if (l) { const h = H * .3; g.globalAlpha = Math.min(1, k * 3); g.drawImage(l, W / 2 - (l.width / l.height) * h / 2, H * .24, (l.width / l.height) * h, h); g.globalAlpha = 1; }
  g.fillStyle = '#2a3140'; rr(g, W * .3, H * .68, W * .4, H * .025, 99); g.fill(); g.fillStyle = '#f5c542'; rr(g, W * .3, H * .68, W * .4 * Math.max(.02, k), H * .025, 99); g.fill(); text(g, k < .35 ? 'USB drive connected' : 'Opening the presentation…', W / 2, H * .79, H * .045, { c: '#c9d2e0', w: 500 });
}

const ROOM: Record<string, [string, string]> = { library: ['நூலகம்', 'LIBRARY'], staff: ['ஆசிரியர் அறை', 'STAFF ROOM'], hm: ['தலைமை ஆசிரியர்', 'HEADMASTER'], office: ['அலுவலகம்', 'OFFICE'], c12a: ['வகுப்பு', '12 - A'], c12b: ['வகுப்பு', '12 - B'], lab: ['ஆய்வகம்', 'LAB'] };
const paper = (g: G, x: number, y: number, w: number, h: number, c: string, a: number, kind: number) => { g.save(); g.translate(x, y); g.rotate(a); g.fillStyle = 'rgba(0,0,0,.25)'; g.fillRect(3, 4, w, h); g.fillStyle = c; g.fillRect(0, 0, w, h); g.fillStyle = 'rgba(30,40,70,.75)'; g.fillRect(w * .15, h * .1, w * .7, h * .07); g.fillStyle = 'rgba(40,40,50,.35)'; for (let i = 0; i < 7; i++) g.fillRect(w * .12, h * (.27 + i * .09), w * (kind % 2 && i % 3 === 2 ? .45 : .76), h * .028); g.fillStyle = '#d23a2a'; g.beginPath(); g.arc(w / 2, 4, Math.max(2.5, w * .035), 0, 7); g.fill(); g.restore(); };

export function paintSign(id: string, g: G, W: number, H: number) {
  const fill = (c: string) => { g.fillStyle = c; g.fillRect(0, 0, W, H); }, frame = (c: string, w = H * .04) => { g.strokeStyle = c; g.lineWidth = w; g.strokeRect(w, w, W - 2 * w, H - 2 * w); };
  if (id === 'gate' || id === 'gateback') {
    const b = g.createLinearGradient(0, 0, 0, H); b.addColorStop(0, '#214f7a'); b.addColorStop(1, '#16385b'); g.fillStyle = b; g.fillRect(0, 0, W, H); g.fillStyle = '#f0c24a'; g.fillRect(0, H * .955, W, H * .018);
    const cy = H * .24; g.fillStyle = '#f4e6bf'; g.beginPath(); g.arc(W / 2, cy, H * .15, 0, 7); g.fill(); glyph(g, 'book', W / 2, cy, H * .2, '#16385b', 2);
    text(g, 'அரசு மேல்நிலைப் பள்ளி', W / 2, H * .62, H * .235, { c: '#fff4cf', w: 800, f: T, max: W * .9 }); text(g, 'GOVERNMENT HIGHER SECONDARY SCHOOL', W / 2, H * .845, H * .1, { c: '#fff', max: W * .84 }); return;
  }
  if (id === 'school') { fill('#1f4a73'); frame('#f0c24a', H * .035); text(g, 'அரசு மேல்நிலைப் பள்ளி', W / 2, H * .38, H * .4, { c: '#fff4cf', w: 800, f: T, max: W * .92 }); text(g, 'GOVERNMENT HIGHER SECONDARY SCHOOL', W / 2, H * .76, H * .2, { max: W * .9 }); return; }
  if (id === 'portico') { fill('#f1e2b8'); text(g, 'அறிவே ஆற்றல்  ·  KNOWLEDGE IS POWER', W / 2, H * .54, H * .5, { c: '#7c2a1c', w: 700, f: T, max: W * .94 }); return; }
  if (id === 'kural') { fill('#f6ecd0'); frame('#8c3a2e', 5); text(g, 'கற்க கசடறக் கற்பவை கற்றபின் நிற்க அதற்குத் தக. – திருக்குறள்', W / 2, H * .54, H * .4, { c: '#5a1d12', w: 800, f: T, max: W * .94 }); return; }
  if (id === 'honour') { fill('#3a2413'); frame('#c99a3a', 8); text(g, 'வரவேற்கிறோம்', W / 2, H * .25, H * .19, { c: '#ffe3a0', w: 800, f: T }); text(g, 'WELCOME', W / 2, H * .46, H * .13, { c: '#fff' }); text(g, 'Learn with curiosity. Grow with courage. Serve with kindness.', W / 2, H * .72, H * .085, { c: '#f4e6c8', w: 500, max: W * .84, lines: 2 }); return; }
  if (id.startsWith('r_')) { const [t, e] = ROOM[id.slice(2)] ?? ['', id], big = /12/.test(e); fill('#1e4f86'); frame('#fff', H * .035); text(g, t, W / 2, H * .28, H * .25, { f: T, w: 600, max: W * .88 }); text(g, e, W / 2, H * .66, H * (big ? .46 : .28), { w: 700, max: W * .88 }); return; }
  if (id === 'hmplate') { fill('#6d2317'); frame('#e9c56a', H * .05); text(g, "HEADMASTER'S OFFICE", W / 2, H * .54, H * .42, { c: '#ffe9b0', w: 700, max: W * .9 }); return; }
  if (id === 'plate12b') { fill('#1e4f86'); frame('#fff', H * .05); text(g, '12 - B', W / 2, H * .55, H * .68, { w: 700 }); return; }
  if (id === 'hmname') { fill('#c9a24a'); text(g, 'HEADMASTER', W / 2, H * .56, H * .56, { c: '#2a1600', w: 700 }); return; }
  if (id === 'water') { fill('#2f78b8'); text(g, 'குடிநீர்  ·  DRINKING WATER', W / 2, H * .54, H * .36, { f: T, w: 800, max: W * .92 }); return; }
  if (id === 'bus') { fill('#e3a01b'); text(g, 'SCHOOL BUS  ·  பள்ளிப் பேருந்து', W / 2, H * .55, H * .6, { c: '#1c1300', f: T, w: 800, max: W * .94 }); return; }
  if (id === 'board') {
    fill('#21443a'); g.fillStyle = 'rgba(255,255,255,.035)'; for (let i = 0; i < 30; i++) { g.save(); g.translate((i * 97) % W, (i * 53) % H); g.rotate(-.4); g.fillRect(0, 0, W * .3, H * .03); g.restore(); }
    text(g, 'வகுப்பு : 12 - B', W * .05, H * .12, H * .08, { c: '#f3f1e6', f: T, al: 'left', w: 400 }); text(g, 'இன்று: உயர்கல்வி விழிப்புணர்வு', W / 2, H * .34, H * .12, { c: '#ffe88f', f: T, w: 600, max: W * .9 }); text(g, 'Higher Education Awareness', W / 2, H * .52, H * .085, { c: '#f3f1e6', w: 400 });
    g.strokeStyle = 'rgba(240,240,225,.8)'; g.lineWidth = 2.5; g.beginPath(); g.moveTo(W * .12, H * .9); g.lineTo(W * .32, H * .9); g.lineTo(W * .12, H * .68); g.closePath(); g.stroke(); text(g, 'a² + b² = c²', W * .5, H * .8, H * .08, { c: '#cfe7ff', w: 400 }); text(g, 'கனவு காணுங்கள்!', W * .8, H * .8, H * .08, { c: '#ffc9b0', f: T, w: 400 }); return;
  }
  if (id === 'college') { fill('#f4f1e8'); text(g, 'கல்லூரி', W / 2, H * .34, H * .42, { c: '#7c2a1c', f: T, w: 800 }); text(g, 'COLLEGE', W / 2, H * .76, H * .28, { c: '#1f3550', w: 700 }); return; }
  if (id === 'homecal') { paintSign('calendar', g, W, H); return; }
  if (id === 'homepic') { const s = g.createLinearGradient(0, 0, 0, H); s.addColorStop(0, '#ffcf8a'); s.addColorStop(1, '#f7efe0'); g.fillStyle = s; g.fillRect(0, 0, W, H); g.fillStyle = '#f08a2c'; g.beginPath(); g.arc(W * .5, H * .5, H * .16, 0, 7); g.fill(); g.fillStyle = '#5d8a3f'; g.beginPath(); g.moveTo(0, H); g.quadraticCurveTo(W * .3, H * .45, W * .55, H * .72); g.quadraticCurveTo(W * .8, H * .5, W, H * .75); g.lineTo(W, H); g.fill(); frame('#5a3a1c', H * .045); return; }
  if (id === 'screen') { fill('#07090d'); return; }
  if (id === 'thought') { fill('#fff3cf'); frame('#c5830e', 5); text(g, '“கேள்வி கேட்பவரே கற்றுக்கொள்கிறார்.”  Ask. Learn. Grow.', W / 2, H * .54, H * .34, { c: '#5a2c00', f: T, w: 600, max: W * .92 }); return; }
  if (id === 'leaders') { fill('#f6ecd0'); frame('#8c3a2e', 4); text(g, 'அன்பு  ·  அறிவு  ·  ஒழுக்கம்', W / 2, H * .55, H * .4, { c: '#5a1d12', f: T, w: 800, max: W * .92 }); return; }
  if (id === 'calendar') { fill('#fff'); g.fillStyle = '#b5301f'; g.fillRect(0, 0, W, H * .26); text(g, 'நாட்காட்டி', W / 2, H * .13, H * .13, { f: T, w: 800 }); for (let i = 0; i < 31; i++) text(g, String(i + 1), W * (.12 + (i % 7) * .127), H * (.38 + Math.floor(i / 7) * .125), H * .062, { c: i % 7 === 0 ? '#c5301f' : '#333', w: 500 }); return; }
  if (id === 'wall_logo' || id === 'wall_mural') {
    const s = g.createLinearGradient(0, 0, 0, H); s.addColorStop(0, '#9fd3ee'); s.addColorStop(1, '#fdf2cf'); g.fillStyle = s; g.fillRect(0, 0, W, H);
    g.fillStyle = '#f6c344'; g.beginPath(); g.arc(W * .84, H * .42, H * .17, 0, 7); g.fill(); g.fillStyle = '#7fae5a'; g.beginPath(); g.moveTo(0, H); g.quadraticCurveTo(W * .2, H * .55, W * .5, H * .84); g.quadraticCurveTo(W * .8, H * .6, W, H * .86); g.lineTo(W, H); g.fill(); g.fillStyle = '#4f8a45'; g.beginPath(); g.moveTo(0, H); g.quadraticCurveTo(W * .5, H * .7, W, H); g.fill();
    const kid = (x: number, c: string) => { const y = H * .94, k = H * .0042; g.fillStyle = '#7a4a2a'; g.beginPath(); g.arc(x, y - 82 * k, 13 * k, 0, 7); g.fill(); g.fillStyle = '#1c130c'; g.beginPath(); g.arc(x, y - 86 * k, 13 * k, Math.PI, 0); g.fill(); g.fillStyle = c; rr(g, x - 15 * k, y - 68 * k, 30 * k, 40 * k, 8 * k); g.fill(); g.fillStyle = '#34465e'; g.fillRect(x - 12 * k, y - 30 * k, 10 * k, 30 * k); g.fillRect(x + 2 * k, y - 30 * k, 10 * k, 30 * k); g.strokeStyle = '#7a4a2a'; g.lineWidth = 6 * k; g.lineCap = 'round'; g.beginPath(); g.moveTo(x + 13 * k, y - 60 * k); g.lineTo(x + 32 * k, y - 92 * k); g.stroke(); };
    kid(W * .08, '#fff'); kid(W * .17, '#f0b429'); kid(W * .92, '#fff'); const b = id === 'wall_logo'; text(g, b ? 'கல்வியே நிலையான செல்வம்' : 'இன்றைய மாணவர், நாளைய தலைவர்', W * .5, H * .3, H * .18, { c: '#7c2a1c', f: T, w: 800, max: W * .58, lines: 2, line: 1.15 }); if (!b) text(g, "Today's students, tomorrow's leaders", W * .5, H * .62, H * .085, { c: '#1f4a73', max: W * .56 }); return;
  }
  if (/^poster/.test(id)) {
    const i = +id.slice(6), [c, n, a, b] = ([['#1f4a73', 'book', 'படி', 'READ EVERY DAY'], ['#7c2a1c', 'star', 'முயற்சி', 'NEVER GIVE UP'], ['#2f6b3f', 'people', 'ஒற்றுமை', 'GROW TOGETHER'], ['#5b3a86', 'cap', 'உயர்கல்வி', 'AIM HIGHER'], ['#a8660a', 'heart', 'அன்பு', 'BE KIND']] as const)[i] ?? ['#333', 'star', '', ''];
    fill('#fdf6e3'); g.fillStyle = c; g.fillRect(0, 0, W, H * .62); glyph(g, n, W / 2, H * .32, W * .5, '#ffe19a', 1.5); text(g, a, W / 2, H * .74, H * .11, { c, f: T, w: 800, max: W * .88 }); text(g, b, W / 2, H * .88, H * .055, { c: '#333', max: W * .88 }); return;
  }
  // notice boards
  fill(id === 'hmboard' ? '#2c5c46' : '#b08a58'); frame('#5a3a1c', 8); text(g, id === 'hmboard' ? 'பள்ளி அறிவிப்புகள்' : 'அறிவிப்பு  NOTICE', W / 2, H * .1, H * .085, { c: id === 'hmboard' ? '#fff' : '#3a1e08', f: T, w: 800 });
  const n = Math.max(2, Math.round(W / H * 2)), C = ['#fffdf5', '#fff3b8', '#dff0ff', '#ffe1da', '#e6f7dc']; for (let i = 0; i < n * 2; i++) { const w = (W * .88) / n; paper(g, W * .06 + (i % n) * w + w * .08, H * (.19 + Math.floor(i / n) * .39), w * .8, H * .34, C[(i * 3 + id.length) % 5], ((i * 37) % 9 - 4) * .008, i); }
}

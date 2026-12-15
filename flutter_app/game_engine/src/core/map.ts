import type { CampusData } from './campus';
import type { P2 } from './nav';
const S = 8;
/** Round live minimap and the large campus map, both drawn from the real layout. */
export class MapView {
  private base: HTMLCanvasElement; private x0: number; private y1: number;
  constructor(d: CampusData, labels: Record<string, string>) {
    const [x0, x1, y0, y1] = d.bounds; this.x0 = x0; this.y1 = y1;
    const c = (this.base = document.createElement('canvas')); c.width = (x1 - x0) * S; c.height = (y1 - y0) * S;
    const g = c.getContext('2d')!, R = (a: number, b: number, e: number, f: number, s: string) => { g.fillStyle = s; g.fillRect((Math.min(a, b) - x0) * S, (y1 - Math.max(e, f)) * S, Math.abs(b - a) * S, Math.abs(f - e) * S); };
    R(x0, x1, y0, y1, '#7f8f4d'); R(x0, x1, -22.5, -11.8, '#5d5f62'); for (let x = -42; x < 42; x += 9.4) R(x, x + 4.7, -17.35, -17.1, '#eee');
    R(x0, x1, -11.8, 0, '#b7a07c'); R(-41, 41, 0, 58, '#c9a574'); R(-3.6, 3.6, -9.5, 43, '#e0d3b5');
    g.strokeStyle = 'rgba(255,255,255,.75)'; g.lineWidth = 1.5; g.strokeRect((12 - x0) * S, (y1 - 38) * S, 16 * S, 24 * S);
    for (const s of [-1, 1]) { R(s * 30, s * 40.5, 8.5, 56.5, '#a8452f'); R(s * 30, s * 32.8, 8.5, 48.8, '#ecdcb4'); }
    R(-30, 30, 46, 56.5, '#a8452f'); R(-30, 30, 46, 48.8, '#ecdcb4'); R(-41, -4.85, -.2, .2, '#8c3a2e'); R(4.85, 41, -.2, .2, '#8c3a2e');
    for (const [id, a, b, e, f] of d.rooms) { const hot = id === 'hm' || id === 'c12b'; R(a, e, b, f, hot ? '#f3c64f' : '#c9694e'); g.strokeStyle = '#6b2a1d'; g.lineWidth = 1.5; g.strokeRect((Math.min(a, e) - x0) * S, (y1 - Math.max(b, f)) * S, Math.abs(e - a) * S, Math.abs(f - b) * S); if (labels[id]) { g.save(); g.translate(((a + e) / 2 - x0) * S, (y1 - (b + f) / 2) * S); g.fillStyle = hot ? '#2a1c00' : '#fff'; g.font = `600 ${hot ? 15 : 12}px Pop, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; const w = labels[id].split('|'); w.forEach((t, i) => g.fillText(t, 0, (i - (w.length - 1) / 2) * 15, Math.abs(e - a) * S - 4)); g.restore(); } }
    for (const [x, y, r] of d.trees) { g.fillStyle = 'rgba(38,66,18,.35)'; g.beginPath(); g.arc((x - x0) * S + 4, (y1 - y) * S + 5, r * 2.5 * S, 0, 7); g.fill(); g.fillStyle = '#4f7a2f'; g.beginPath(); g.arc((x - x0) * S, (y1 - y) * S, r * 2.4 * S, 0, 7); g.fill(); g.fillStyle = '#6b9740'; g.beginPath(); g.arc((x - x0) * S - 5, (y1 - y) * S - 5, r * 1.5 * S, 0, 7); g.fill(); }
    R(-.6 - 8, -7.4, 24.4, 25.6, '#e9e5da');
  }
  private route(g: CanvasRenderingContext2D, path: P2[], k: number, t: number) {
    if (path.length < 2) return;
    g.lineJoin = g.lineCap = 'round'; g.beginPath(); path.forEach(([x, y], i) => (i ? g.lineTo((x - this.x0) * S, (this.y1 - y) * S) : g.moveTo((x - this.x0) * S, (this.y1 - y) * S)));
    g.strokeStyle = 'rgba(60,38,0,.75)'; g.lineWidth = 7 / k; g.setLineDash([]); g.stroke(); g.strokeStyle = '#ffd54a'; g.lineWidth = 4 / k; g.setLineDash([9 / k, 7 / k]); g.lineDashOffset = -t * 14 / k; g.stroke(); g.setLineDash([]);
  }
  private pin(g: CanvasRenderingContext2D, x: number, y: number, r: number) { g.save(); g.translate(x, y); g.rotate(Math.PI / 4); g.fillStyle = '#ffd54a'; g.strokeStyle = '#3a2500'; g.lineWidth = r * .28; g.beginPath(); g.rect(-r * .7, -r * .7, r * 1.4, r * 1.4); g.fill(); g.stroke(); g.rotate(-Math.PI / 4); g.fillStyle = '#3a2500'; g.font = `700 ${r * 1.5}px Pop`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('!', 0, r * .1); g.restore(); }
  private arrow(g: CanvasRenderingContext2D, x: number, y: number, yaw: number, r: number) { g.save(); g.translate(x, y); g.rotate(Math.PI - yaw); g.fillStyle = '#1d6ff2'; g.strokeStyle = '#fff'; g.lineWidth = r * .24; g.beginPath(); g.moveTo(0, -r); g.lineTo(r * .75, r * .8); g.lineTo(0, r * .4); g.lineTo(-r * .75, r * .8); g.closePath(); g.fill(); g.stroke(); g.restore(); }
  small(c: HTMLCanvasElement, x: number, y: number, yaw: number, path: P2[], goal: P2 | null, mates: P2[], t: number) {
    const g = c.getContext('2d')!, n = c.width, k = n / (38 * S);
    g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = '#7f8f4d'; g.fillRect(0, 0, n, n);
    const px = (x - this.x0) * S, py = (this.y1 - y) * S; g.setTransform(k, 0, 0, k, n / 2 - px * k, n / 2 - py * k);
    g.drawImage(this.base, 0, 0); this.route(g, path, k, t);
    g.setTransform(1, 0, 0, 1, 0, 0);
    for (const m of mates) { const u = n / 2 + (m[0] - x) * S * k, v = n / 2 - (m[1] - y) * S * k; g.fillStyle = '#151515'; g.strokeStyle = '#ffd54a'; g.lineWidth = 3; g.beginPath(); g.arc(u, v, 7, 0, 7); g.fill(); g.stroke(); }
    if (goal) { let u = (goal[0] - x) * S * k, v = -(goal[1] - y) * S * k; const l = Math.hypot(u, v), m = n * .42; if (l > m) { u *= m / l; v *= m / l; } this.pin(g, n / 2 + u, n / 2 + v, 15); }
    this.arrow(g, n / 2, n / 2, yaw, 17);
  }
  large(c: HTMLCanvasElement, x: number, y: number, yaw: number, path: P2[], goal: P2 | null, mates: P2[]) {
    c.width = this.base.width; c.height = this.base.height; const g = c.getContext('2d')!; g.drawImage(this.base, 0, 0); this.route(g, path, 1, 0);
    for (const m of mates) { g.fillStyle = '#151515'; g.strokeStyle = '#ffd54a'; g.lineWidth = 3; g.beginPath(); g.arc((m[0] - this.x0) * S, (this.y1 - m[1]) * S, 6, 0, 7); g.fill(); g.stroke(); }
    if (goal) this.pin(g, (goal[0] - this.x0) * S, (this.y1 - goal[1]) * S, 15);
    this.arrow(g, (x - this.x0) * S, (this.y1 - y) * S, yaw, 15);
  }
}

import type { CampusData } from './campus';
export type P2 = [number, number];
const C = .25, SQ = Math.SQRT2;

/** Walkable ground as a grid, built from the same solids the physics uses. Coordinates are plan metres (x east, y north). */
export class Nav {
  w: number; h: number; x0: number; y0: number;
  floor: Float32Array;
  open: Uint8Array;
  private g: Float32Array; private from: Int32Array; private mark: Uint32Array; private run = 0;
  constructor(d: Pick<CampusData, 'solids' | 'ramps' | 'bounds'>, radius = .3) {
    const [x0, x1, y0, y1] = d.bounds;
    this.x0 = x0; this.y0 = y0; this.w = Math.round((x1 - x0) / C); this.h = Math.round((y1 - y0) / C);
    const n = this.w * this.h;
    this.floor = new Float32Array(n); this.open = new Uint8Array(n).fill(1);
    const each = (b: number[], pad: number, f: (i: number, y: number) => void) => {
      const a = Math.max(0, Math.ceil((b[0] - pad - x0) / C - .5)), z = Math.min(this.w - 1, Math.floor((b[1] + pad - x0) / C - .5)), c = Math.max(0, Math.ceil((b[2] - pad - y0) / C - .5)), e = Math.min(this.h - 1, Math.floor((b[3] + pad - y0) / C - .5));
      for (let j = c; j <= e; j++) for (let i = a; i <= z; i++) f(j * this.w + i, y0 + (j + .5) * C);
    };
    for (const s of d.solids) if (s[5] <= .7 && s[4] <= .46 && (s[1] - s[0]) * (s[3] - s[2]) > 5) each(s, 0, (i) => { this.floor[i] = Math.max(this.floor[i], s[5]); });
    for (const r of d.ramps) if (Math.max(r[4], r[5]) < .7) each(r, 0, (i, y) => { this.floor[i] = Math.max(this.floor[i], r[4] + ((y - r[2]) / (r[3] - r[2])) * (r[5] - r[4])); });
    for (const s of d.solids) if (s[5] > .05) each(s, radius, (i) => { if (s[5] > this.floor[i] + .32 && s[4] < this.floor[i] + 1.6) this.open[i] = 0; });
    this.g = new Float32Array(n); this.from = new Int32Array(n); this.mark = new Uint32Array(n);
  }
  private cell(x: number, y: number) { const i = Math.floor((x - this.x0) / C), j = Math.floor((y - this.y0) / C); return i < 0 || j < 0 || i >= this.w || j >= this.h ? -1 : j * this.w + i; }
  private mid(c: number): P2 { return [this.x0 + ((c % this.w) + .5) * C, this.y0 + (Math.floor(c / this.w) + .5) * C]; }
  height(x: number, y: number) { const c = this.cell(x, y); return c < 0 ? 0 : this.floor[c]; }
  free(x: number, y: number) { const c = this.cell(x, y); return c >= 0 && !!this.open[c]; }
  /** Closest walkable point. */
  near(x: number, y: number): P2 {
    if (this.free(x, y)) return [x, y];
    for (let r = 1; r < 24; r++) for (let a = 0; a < 16; a++) { const px = x + Math.cos(a * .3927) * r * C, py = y + Math.sin(a * .3927) * r * C; if (this.free(px, py)) return [px, py]; }
    return [x, y];
  }
  private step(a: number, b: number) { return this.open[b] && Math.abs(this.floor[a] - this.floor[b]) < .24; }
  clear(a: P2, b: P2) {
    const d = Math.hypot(b[0] - a[0], b[1] - a[1]), n = Math.ceil(d / (C * .5));
    let c = this.cell(a[0], a[1]);
    for (let i = 1; i <= n; i++) { const e = this.cell(a[0] + ((b[0] - a[0]) * i) / n, a[1] + ((b[1] - a[1]) * i) / n); if (e < 0 || !this.step(c, e)) return false; c = e; }
    return true;
  }
  path(a: P2, b: P2): P2[] {
    const s = this.near(...a), t = this.near(...b), S = this.cell(...s), T = this.cell(...t);
    if (S < 0 || T < 0) return [];
    const { w, g, from, mark } = this, run = ++this.run, tx = T % w, ty = Math.floor(T / w);
    const heap: number[] = [], key: number[] = [];
    const push = (c: number, k: number) => { let i = heap.length; heap.push(c); key.push(k); while (i) { const p = (i - 1) >> 1; if (key[p] <= k) break; heap[i] = heap[p]; key[i] = key[p]; i = p; } heap[i] = c; key[i] = k; };
    const pop = () => { const r = heap[0], c = heap.pop()!, k = key.pop()!, n = heap.length; if (n) { let i = 0; for (;;) { let j = 2 * i + 1; if (j >= n) break; if (j + 1 < n && key[j + 1] < key[j]) j++; if (key[j] >= k) break; heap[i] = heap[j]; key[i] = key[j]; i = j; } heap[i] = c; key[i] = k; } return r; };
    const est = (c: number) => { const dx = Math.abs((c % w) - tx), dy = Math.abs(Math.floor(c / w) - ty); return Math.max(dx, dy) + .414 * Math.min(dx, dy); };
    g[S] = 0; from[S] = -1; mark[S] = run; push(S, est(S));
    const closed = new Set<number>();
    while (heap.length) {
      const c = pop();
      if (c === T) break;
      if (closed.has(c)) continue;
      closed.add(c);
      const x = c % w;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        if (!dx && !dy) continue;
        const nx = x + dx, e = c + dy * w + dx;
        if (nx < 0 || nx >= w || e < 0 || e >= this.open.length || !this.step(c, e) || (dx && dy && (!this.step(c, c + dx) || !this.step(c, c + dy * w)))) continue;
        // keep a little away from walls
        const wall = this.open[e + 1] && this.open[e - 1] && this.open[e + w] && this.open[e - w] ? 0 : .6;
        const k = g[c] + (dx && dy ? SQ : 1) + wall;
        if (mark[e] !== run || k < g[e]) { mark[e] = run; g[e] = k; from[e] = c; push(e, k + est(e)); }
      }
    }
    if (mark[T] !== run) return [];
    const cells: P2[] = [t];
    for (let c = from[T]; c >= 0; c = from[c]) cells.push(this.mid(c));
    cells.reverse(); cells[0] = s;
    const out: P2[] = [cells[0]];
    for (let i = 0; i < cells.length - 1;) { let j = Math.min(cells.length - 1, i + 60); while (j > i + 1 && !this.clear(cells[i], cells[j])) j--; out.push(cells[j]); i = j; }
    return out;
  }
}
export const length = (p: P2[]) => p.reduce((a, q, i) => (i ? a + Math.hypot(q[0] - p[i - 1][0], q[1] - p[i - 1][1]) : 0), 0);

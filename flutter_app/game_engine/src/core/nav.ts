import type { CampusData } from './campus';
export type P2 = [number, number];
const C = .25, SQ = Math.SQRT2;

/** Walkable ground as a grid, built from the same solids the physics uses. Coordinates are plan metres (x east, y north). */
export class Nav {
  w: number; h: number; x0: number; y0: number;
  floor: Float32Array;
  open: Uint8Array;
  private g: Float32Array; private from: Int32Array; private mark: Uint32Array; private shut: Uint32Array; private run = 0;
  private heap = new Int32Array(4096); private key = new Float64Array(4096);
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
    this.g = new Float32Array(n); this.from = new Int32Array(n); this.mark = new Uint32Array(n); this.shut = new Uint32Array(n);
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
    const { w, g, from, mark, shut, open, floor } = this, run = ++this.run, tx = T % w, ty = Math.floor(T / w), all = open.length;
    // The queue and its marks are kept between searches: no new lists, so nothing to clean up afterwards.
    let heap = this.heap, key = this.key, size = 0;
    const push = (c: number, k: number) => {
      if (size === heap.length) { const h = new Int32Array(size * 2), q = new Float64Array(size * 2); h.set(heap); q.set(key); this.heap = heap = h; this.key = key = q; }
      let i = size++; while (i) { const p = (i - 1) >> 1; if (key[p] <= k) break; heap[i] = heap[p]; key[i] = key[p]; i = p; } heap[i] = c; key[i] = k;
    };
    const pop = () => { const r = heap[0], c = heap[--size], k = key[size]; if (size) { let i = 0; for (;;) { let j = 2 * i + 1; if (j >= size) break; if (j + 1 < size && key[j + 1] < key[j]) j++; if (key[j] >= k) break; heap[i] = heap[j]; key[i] = key[j]; i = j; } heap[i] = c; key[i] = k; } return r; };
    const est = (x: number, y: number) => { const dx = Math.abs(x - tx), dy = Math.abs(y - ty); return dx > dy ? dx + .414 * dy : dy + .414 * dx; };
    g[S] = 0; from[S] = -1; mark[S] = run; push(S, est(S % w, Math.floor(S / w)));
    while (size) {
      const c = pop();
      if (c === T) break;
      if (shut[c] === run) continue;
      shut[c] = run;
      const x = c % w, y = (c - x) / w, fc = floor[c], gc = g[c];
      for (let dy = -1; dy <= 1; dy++) {
        const row = c + dy * w, up = !dy || (open[row] && Math.abs(fc - floor[row]) < .24);
        for (let dx = -1; dx <= 1; dx++) {
          const e = row + dx, nx = x + dx;
          if (e === c || nx < 0 || nx >= w || e < 0 || e >= all || !open[e] || Math.abs(fc - floor[e]) >= .24) continue;
          const slant = dx !== 0 && dy !== 0; if (slant && (!up || !open[c + dx] || Math.abs(fc - floor[c + dx]) >= .24)) continue;
          // keep a little away from walls
          const k = gc + (slant ? SQ : 1) + (open[e + 1] && open[e - 1] && open[e + w] && open[e - w] ? 0 : .6);
          if (mark[e] !== run || k < g[e]) { mark[e] = run; g[e] = k; from[e] = c; push(e, k + est(nx, y + dy)); }
        }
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
/**
 * Keeps a known route up to date while somebody walks along it: the start moves with them and corners they can already see past are left out.
 * Gives null when they left the route, so a new search is needed. Far cheaper than searching the whole campus again.
 */
export function along(nav: Nav, path: P2[], me: P2): P2[] | null {
  if (path.length < 2) return null;
  let i = 1; while (i < path.length - 1 && nav.clear(me, path[i + 1])) i++;
  return nav.clear(me, path[i]) ? [me, ...path.slice(i)] : null;
}
export const length = (p: P2[]) => p.reduce((a, q, i) => (i ? a + Math.hypot(q[0] - p[i - 1][0], q[1] - p[i - 1][1]) : 0), 0);

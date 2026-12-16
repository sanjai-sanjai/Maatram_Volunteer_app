// @ts-nocheck: runs in node only
import { readFileSync, existsSync } from 'node:fs';
import { expect, test } from 'vitest';
import { along, length, Nav, type P2 } from '../src/core/nav';

const file = ['../assets/game', process.env.GAME_OUT ?? ''].map((d) => `${d}/packs/school_visit/world/campus.json`).find(existsSync)!;
const nav = new Nav(JSON.parse(readFileSync(file, 'utf8')));
let s = 11; const R = () => (s = (s * 16807) % 2147483647) / 2147483647, spot = (): P2 => nav.near(-38 + R() * 76, -8 + R() * 64);

test('a route starts and ends where it should and never crosses a wall', () => {
  for (let i = 0; i < 60; i++) {
    const a = spot(), b = spot(), p = nav.path(a, b); if (!p.length) continue;
    expect(p[0]).toEqual(a); expect(p.at(-1)).toEqual(b);
    for (let k = 1; k < p.length; k++) expect(nav.free(...p[k])).toBe(true);
  }
});
test('a route followed on foot stays walkable and is never much longer than a new search', () => {
  for (let i = 0; i < 40; i++) {
    const a = spot(), b = spot(); let p = nav.path(a, b); if (p.length < 2 || length(p) < 6) continue;
    for (let n = 0; n < 8 && p.length > 1; n++) { const [x, y] = p[0], [u, v] = p[1], d = Math.hypot(u - x, v - y), k = Math.min(1, 1 / d), me: P2 = [x + (u - x) * k, y + (v - y) * k]; const q = along(nav, p, me); if (!q) break; p = q; expect(nav.clear(p[0], p[1])).toBe(true); expect(length(p)).toBeLessThan(length(nav.path(me, b)) * 1.12 + .5); }
  }
});

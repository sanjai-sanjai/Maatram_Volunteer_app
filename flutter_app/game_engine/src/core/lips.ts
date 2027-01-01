/**
 * Lip sync from the sound itself. tools/lips.mjs listens to every voice file beforehand (Rhubarb Lip Sync) and writes,
 * per line, which mouth shape is needed when: "X0B12D25…" is shape X from 0 s, B from 0.12 s, D from 0.25 s.
 * Here those shapes become the face's own mouth shapes, moving into the next one just before it is heard, as real mouths do.
 */

/** The face's mouth shapes, in this order. */
export const VIS = ['PP', 'FF', 'aa', 'E', 'I', 'O', 'U'] as const;

/** Rhubarb's mouth shapes as amounts of the face's own:  PP  FF  aa   E    I    O    U */
const SHAPE: Record<string, readonly number[]> = {
  A: [1, 0, 0, 0, 0, 0, 0], //              m, b, p: lips pressed together
  B: [0, 0, .12, .25, .55, 0, 0], //        most consonants (k, s, t) and "ee": teeth nearly together
  C: [0, 0, .32, .75, .1, 0, 0], //         "e" in bed, "a" in bat: open
  D: [0, 0, 1, .15, 0, 0, 0], //            "aa": wide open
  E: [0, 0, .25, 0, 0, .75, 0], //          "o" in off: a little rounded
  F: [0, 0, 0, 0, 0, .25, .9], //           "oo", "w": lips pushed forward
  G: [0, 1, 0, 0, 0, 0, 0], //              f, v: upper teeth on the lower lip
  H: [0, 0, .45, .3, 0, 0, 0], //           l: open, tongue raised
  X: [0, 0, 0, 0, 0, 0, 0], //              at rest
};
const ORDER = Object.keys(SHAPE);
/** How long before a shape is heard the mouth starts moving into it. */
const INTO = .07;

export interface Lips { t: Float32Array; s: Uint8Array }

export function parse(code: string): Lips {
  const m = [...code.matchAll(/([A-HX])(\d+)/g)];
  const t = new Float32Array(m.length), s = new Uint8Array(m.length);
  m.forEach((x, i) => { t[i] = +x[2] / 100; s[i] = ORDER.indexOf(x[1]); });
  return { t, s };
}

/** Fills [out] with the mouth shapes [sec] seconds into the line. Returns how far the mouth is open, 0..1. */
export function mouthAt(l: Lips, sec: number, out: Float32Array) {
  const { t, s } = l, n = t.length;
  let lo = 0, hi = n - 1;
  if (!n || sec < t[0]) { out.fill(0); return 0; }
  while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (t[mid] <= sec) lo = mid; else hi = mid - 1; }
  const a = SHAPE[ORDER[s[lo]]];
  let f = 0, b = a;
  if (lo + 1 < n) {
    const next = t[lo + 1], w = Math.min(INTO, (next - t[lo]) * .5);
    f = Math.max(0, Math.min(1, (sec - (next - w)) / w)); f = f * f * (3 - 2 * f);
    b = SHAPE[ORDER[s[lo + 1]]];
  }
  for (let i = 0; i < 7; i++) out[i] = a[i] + (b[i] - a[i]) * f;
  return Math.min(1, out[2] + out[3] * .6 + out[4] * .3 + out[5] * .6 + out[6] * .4);
}

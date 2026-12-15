// Finds QR codes in camera pictures and photos. It runs beside the page, so the
// screen stays smooth while it works.
//
// A clear code is read straight away. For the rest (small, blurred, dense or far
// away, which is normal with a laptop webcam) the picture is enlarged and
// sharpened first, and a code that can be seen but not read is zoomed in on.
importScripts('zxing_reader.js');

ZXingWASM.prepareZXingModule({
  overrides: { locateFile: () => new URL('zxing_reader.wasm', self.location.href).href },
  fireImmediately: true,
});

const OPTIONS = {
  formats: ['QRCode'],
  tryHarder: true,
  tryRotate: true,
  tryInvert: true, // white on black
  returnErrors: true, // also report codes that are visible but unreadable
};

// Reused between pictures, so the browser isn't kept busy clearing memory.
const buffers = {};
function buffer(name, Type, length) {
  if (!buffers[name] || buffers[name].length < length) buffers[name] = new Type(length);
  return buffers[name].subarray(0, length);
}

/** The grey values of the rectangle at (x0, y0). */
function grey(rgba, width, x0, y0, w, h) {
  const d = buffer('grey', Uint8ClampedArray, w * h);
  for (let y = 0, o = 0; y < h; y++) {
    let i = ((y + y0) * width + x0) * 4;
    for (let x = 0; x < w; x++, i += 4) d[o++] = (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) >> 8;
  }
  return { d, w, h };
}

/** For each output position: the four nearest inputs and their weights (Catmull-Rom). */
function weights(length, limit, k) {
  const at = new Int32Array(length * 4);
  const by = new Float32Array(length * 4);
  for (let i = 0; i < length; i++) {
    const p = (i + 0.5) / k - 0.5;
    const b = Math.floor(p);
    const f = p - b;
    for (let j = 0; j < 4; j++) at[i * 4 + j] = Math.min(limit - 1, Math.max(0, b - 1 + j));
    by[i * 4] = ((2 - f) * f - 1) * f / 2;
    by[i * 4 + 1] = ((3 * f - 5) * f * f + 2) / 2;
    by[i * 4 + 2] = ((4 - 3 * f) * f + 1) * f / 2;
    by[i * 4 + 3] = (f - 1) * f * f / 2;
  }
  return [at, by];
}

/** Enlarges [g] k times, keeping edges smooth. */
function enlarge(g, k) {
  const w = Math.round(g.w * k);
  const h = Math.round(g.h * k);
  const rows = buffer('rows', Float32Array, w * g.h);
  const d = buffer('large', Float32Array, w * h);
  const [xa, xb] = weights(w, g.w, k);
  const [ya, yb] = weights(h, g.h, k);
  for (let y = 0; y < g.h; y++) {
    const r = y * g.w;
    const o = y * w;
    for (let x = 0, j = 0; x < w; x++, j += 4) {
      rows[o + x] = g.d[r + xa[j]] * xb[j] + g.d[r + xa[j + 1]] * xb[j + 1] + g.d[r + xa[j + 2]] * xb[j + 2] + g.d[r + xa[j + 3]] * xb[j + 3];
    }
  }
  for (let y = 0, j = 0; y < h; y++, j += 4) {
    const a = ya[j] * w, b = ya[j + 1] * w, c = ya[j + 2] * w, e = ya[j + 3] * w, o = y * w;
    for (let x = 0; x < w; x++) d[o + x] = rows[a + x] * yb[j] + rows[b + x] * yb[j + 1] + rows[c + x] * yb[j + 2] + rows[e + x] * yb[j + 3];
  }
  return { d, w, h };
}

/** Averages each pixel with its neighbours up to [r] away. */
function blur(src, name, w, h, r) {
  const t = buffer('blur', Float32Array, w * h);
  const d = buffer(name, Float32Array, w * h);
  const n = 1 / (2 * r + 1);
  for (let y = 0; y < h; y++) {
    const o = y * w;
    let sum = src[o] * (r + 1);
    for (let i = 1; i <= r; i++) sum += src[o + Math.min(w - 1, i)];
    for (let x = 0; x < w; x++) {
      t[o + x] = sum * n;
      sum += src[o + Math.min(w - 1, x + r + 1)] - src[o + Math.max(0, x - r)];
    }
  }
  const sums = buffer('sums', Float32Array, w);
  for (let x = 0; x < w; x++) sums[x] = t[x] * (r + 1);
  for (let i = 1; i <= r; i++) {
    const o = Math.min(h - 1, i) * w;
    for (let x = 0; x < w; x++) sums[x] += t[o + x];
  }
  for (let y = 0; y < h; y++) {
    const o = y * w, a = Math.min(h - 1, y + r + 1) * w, b = Math.max(0, y - r) * w;
    for (let x = 0; x < w; x++) {
      d[o + x] = sums[x] * n;
      sums[x] += t[a + x] - t[b + x];
    }
  }
  return d;
}

/** Undoes some of the camera's blur: adds back [amount] times what blurring removes. */
function sharpen(g, r, amount) {
  const { d, w, h } = g;
  const soft = blur(blur(d, 'soft1', w, h, r), 'soft2', w, h, r);
  const out = new Uint32Array(w * h);
  for (let i = 0; i < out.length; i++) {
    let v = d[i] + (d[i] - soft[i]) * amount;
    v = v < 0 ? 0 : v > 255 ? 255 : v | 0;
    out[i] = 0xff000000 | (v << 16) | (v << 8) | v;
  }
  return new ImageData(new Uint8ClampedArray(out.buffer), w, h);
}

const CORNERS = ['topLeft', 'topRight', 'bottomRight', 'bottomLeft'];

// Whether the current picture shows a QR code, even if it can't be read.
let seen = false;

/** Reads [image]; positions are given in the original picture. */
async function read(image, x0 = 0, y0 = 0, k = 1) {
  const codes = (await ZXingWASM.readBarcodes(image, OPTIONS)).map((c) => ({
    text: c.text,
    format: 'QRCode',
    bytes: null,
    isValid: c.isValid && c.text.length > 0,
    position: Object.fromEntries(CORNERS.map((n) => [n, { x: x0 + c.position[n].x / k, y: y0 + c.position[n].y / k }])),
  }));
  if (codes.length) seen = true;
  return { found: codes.filter((c) => c.isValid), unreadable: codes.filter((c) => !c.isValid) };
}

/** Zooms in on a code that was seen but could not be read. */
async function closer(rgba, width, height, code) {
  const xs = CORNERS.map((n) => code.position[n].x);
  const ys = CORNERS.map((n) => code.position[n].y);
  const size = Math.max(Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys));
  if (size < 16) return [];
  const edge = size * 0.18 + 4;
  const x0 = Math.max(0, Math.floor(Math.min(...xs) - edge));
  const y0 = Math.max(0, Math.floor(Math.min(...ys) - edge));
  const w = Math.min(width - x0, Math.ceil(size + 2 * edge));
  const h = Math.min(height - y0, Math.ceil(size + 2 * edge));
  if (w < 16 || h < 16) return [];
  for (const [zoom, r, amount] of [[5, 6, 8], [4, 5, 5], [4, 3, 8]]) {
    const k = Math.min(zoom, 1200 / Math.max(w, h));
    const big = sharpen(enlarge(grey(rgba, width, x0, y0, w, h), k), Math.max(1, Math.round((r * k) / zoom)), amount);
    const { found } = await read(big, x0, y0, k);
    if (found.length) return found;
  }
  return [];
}

/** Enlarges and sharpens one part of the picture before reading it. */
async function part(rgba, width, height, x0, y0, w, h, r, amount) {
  const k = Math.min(4, 1440 / Math.max(w, h));
  const got = await read(sharpen(enlarge(grey(rgba, width, x0, y0, w, h), k), r, amount), x0, y0, k);
  if (got.found.length) return got.found;
  for (const code of got.unreadable.slice(0, 2)) {
    const found = await closer(rgba, width, height, code);
    if (found.length) return found;
  }
  return [];
}

/** One camera picture. [turn] counts up, so different parts get a go in turn. */
async function look(rgba, width, height, turn) {
  const { found, unreadable } = await read(new ImageData(rgba, width, height));
  if (found.length) return found;
  for (const code of unreadable.slice(0, 2)) {
    const got = await closer(rgba, width, height, code);
    if (got.length) return got;
  }
  // The preview shows the middle square, so that is where the code will be.
  const full = Math.min(width, height);
  const side = turn % 2 ? Math.round(full * 0.6) : full;
  return part(rgba, width, height, (width - side) >> 1, (height - side) >> 1, side, side, turn % 2 ? 4 : 2, turn % 2 ? 3 : 1.5);
}

/** A photo: there is time to go over all of it. */
async function study(rgba, width, height) {
  for (const turn of [0, 1]) {
    const found = await look(rgba, width, height, turn);
    if (found.length) return found;
  }
  for (const n of [1, 2, 3]) {
    // n x n overlapping squares
    const w = Math.ceil((width * (n === 1 ? 1 : 1.35)) / n);
    const h = Math.ceil((height * (n === 1 ? 1 : 1.35)) / n);
    for (let i = 0; i < n * n; i++) {
      const x0 = n === 1 ? 0 : Math.round(((width - w) * (i % n)) / (n - 1));
      const y0 = n === 1 ? 0 : Math.round(((height - h) * Math.floor(i / n)) / (n - 1));
      const found = await part(rgba, width, height, x0, y0, w, h, 2, 1.5);
      if (found.length) return found;
    }
  }
  return [];
}

onmessage = async ({ data: { id, rgba, width, height, turn, photo } }) => {
  seen = false;
  try {
    const pixels = new Uint8ClampedArray(rgba);
    const found = photo ? await study(pixels, width, height) : await look(pixels, width, height, turn);
    postMessage({ id, found, seen });
  } catch (e) {
    postMessage({ id, error: String(e) });
  }
};

// Puts real voice recordings into the game. Name each file with its label from the voice-over booklets
// (PAR_01.m4a, VOLF_12.mp3, HM_03.wav ...; the labels are in content/<game>/recordings.json). Any format ffmpeg reads.
//   node tools/recordings.mjs <folder> [more folders ...] [game]      (subfolders are read too)
// Each file is cleaned like a studio would: rumble (cut just under the speaker's own pitch) and steady background noise taken out (only as much as the
// recording needs), quiet voices lifted and evened out, silence at both ends cut by the file's own level, then
// levelled like the computer voices (-17 LUFS) and written to packs/<game>/voice/<line>.m4a.
// voice.json marks it as recorded, so tools/voices.mjs never replaces it. Afterwards run: node tools/lips.mjs, then node tools/manifest.mjs
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { basename, extname, join, resolve } from 'node:path';

const args = process.argv.slice(2), game = args.find((a) => !existsSync(a) && existsSync(`content/${a}`)) ?? 'school_visit', dirs = args.filter((a) => existsSync(a));
if (!dirs.length) { console.error('usage: node tools/recordings.mjs <folder with recordings> [more folders] [game]'); process.exit(1); }
const { people, files } = JSON.parse(readFileSync(`content/${game}/recordings.json`, 'utf8'));
const out = resolve(process.env.GAME_OUT ?? '../assets/game', 'packs', game, 'voice'), indexFile = join(out, '..', 'voice.json');
const index = JSON.parse(readFileSync(indexFile, 'utf8'));
// "PAR_01.m4a", "par-1.mp3", "PAR 01 (2).wav" and "VOLF36_m4a.mp3" all mean PAR_01 / VOLF_36
const codes = Object.keys(people).sort((a, b) => b.length - a.length), re = new RegExp(`^(${codes.join('|')})[\\s_-]*0*(\\d{1,3})(?!\\d)`, 'i');
const found = new Map(), unknown = [], skipped = [];
const walk = (d) => readdirSync(d).flatMap((f) => { const p = join(d, f); return statSync(p).isDirectory() ? walk(p) : [p]; });
for (const p of dirs.flatMap(walk)) {
  const f = basename(p), m = basename(f, extname(f)).trim().match(re), label = m && `${m[1].toUpperCase()}_${m[2].padStart(2, '0')}`;
  if (!label || !files[label]) { unknown.push(f); continue; }
  if (found.has(label)) { console.log(`! two files for ${label}: ${basename(found.get(label) ?? '?')} and ${f}; using neither, keep one`); found.set(label, null); continue; }
  found.set(label, p);
}

const SR = 48000, HOP = .01, TARGET = -17, RAW = ['-f', 'f32le', '-ar', String(SR), '-ac', '1'];
const ff = (a, input) => { const r = spawnSync('ffmpeg', ['-hide_banner', '-nostats', ...a], { input, maxBuffer: 1 << 30 }); if (r.status) throw new Error(r.stderr.toString().trim().split('\n').pop()); return r; };
const pcm = (p, af) => new Float32Array(new Uint8Array(ff(['-v', 'error', '-i', p, ...(af ? ['-af', af] : []), ...RAW, '-']).stdout).buffer);
const frames = (x) => { const n = Math.round(SR * HOP), k = Math.floor(x.length / n), d = new Float64Array(k); for (let i = 0; i < k; i++) { let s = 0; for (let j = i * n; j < (i + 1) * n; j++) s += x[j] * x[j]; d[i] = 10 * Math.log10(s / n + 1e-12); } return d; };
const pct = (d, q) => { const s = Float64Array.from(d).sort(); return s.length ? s[Math.min(s.length - 1, Math.floor(q * s.length))] : -120; };
const r1 = (v) => Math.round(v * 10) / 10;
// Where the speech starts and ends. The start is the first 0.4 s with at least 0.24 s louder than the threshold, so the
// click of the record button (up to 0.2 s, then silence) is not taken for a word; the end is the last 0.25 s with at
// least 0.15 s, so a short last word stays. From there it steps outwards over soft sound that belongs to the same word
// (gaps under 0.1 s), so a soft first or last sound is not cut.
const span = (d, thr) => {
  const on = (i, W, need) => { let c = 0; for (let j = i; j < i + W && j < d.length; j++) if (d[j] > thr) c++; return c >= need; };
  let a = 0, b = d.length - 25; while (a < d.length && !on(a, 40, 24)) a++; while (b > a && !on(b, 25, 15)) b--;
  if (a >= d.length) return [0, d.length]; while (d[a] <= thr) a++; b += 24; while (d[b] <= thr) b--;
  for (let j = a - 1, gap = 0; j >= 0 && gap <= 10; j--) if (d[j] > thr) { a = j; gap = 0; } else gap++;
  for (let j = b + 1, gap = 0; j < d.length && gap <= 10; j++) if (d[j] > thr) { b = j; gap = 0; } else gap++;
  return [a, b + 1];
};
// The speaker's low voice pitch (10th percentile of the voiced 40 ms pieces, by autocorrelation), so the low cut can sit
// just under it: a higher voice gets a higher cut, which takes out more rumble without thinning the voice.
const pitch = (x, d, speech) => {
  const n = Math.round(.04 * SR), f0 = [];
  for (let i = 0; i < d.length; i += 3) {
    if (d[i] < speech - 12) continue; const o = i * Math.round(SR * HOP); if (o + n + SR / 70 > x.length) break;
    let e0 = 0; for (let j = 0; j < n; j++) e0 += x[o + j] * x[o + j]; const L0 = Math.round(SR / 400), R = [];
    for (let L = L0; L <= SR / 70; L++) { let c = 0, e1 = 0; for (let j = 0; j < n; j++) { c += x[o + j] * x[o + j + L]; e1 += x[o + j + L] * x[o + j + L]; } R.push(c / Math.sqrt(e0 * e1 + 1e-12)); }
    // the shortest repeat that is nearly as strong as the strongest: twice the period is just as alike, and would halve the pitch
    const best = Math.max(...R), k = R.findIndex((r, j) => r >= best * .9 && r >= (R[j - 1] ?? 0) && r >= (R[j + 1] ?? 0));
    if (best > .6 && k >= 0) f0.push(SR / (L0 + k));
  }
  return f0.length > 5 ? pct(f0, .1) : 100;
};
const loud = (input) => +ff([...RAW, '-i', 'pipe:0', '-af', 'ebur128=framelog=quiet', '-f', 'null', '-'], input).stderr.toString().match(/I:\s+(-?[\d.]+) LUFS/g).pop().match(/-?[\d.]+/)[0];
const peak = (p) => +ff(['-i', p, '-af', 'ebur128=peak=true:framelog=quiet', '-f', 'null', '-']).stderr.toString().match(/Peak:\s+(-?[\d.]+|-inf) dBFS/g).pop().match(/-?[\d.]+|-inf/)[0].replace('-inf', '-99');

let done = 0;
const report = [], placed = new Set();
for (const [label, p] of [...found].sort()) {
  if (!p) continue;
  const file = files[label], to = join(out, file + '.m4a'), size = statSync(p).size;
  let raw = null; try { raw = size ? pcm(p) : null; } catch { /* not a sound file */ }
  if (!raw || raw.length < SR * .3) { skipped.push(`${label} (${basename(p)}: ${size ? 'ffmpeg cannot read it' : 'empty file, 0 bytes'})`); continue; }
  const d0 = frames(raw), floor = pct(d0, .1), speech = pct(d0, .95), snr = speech - floor;
  // background noise: a clean recording is left alone; otherwise a noise profile is taken from the silence before the
  // first word (after the record button's click) and removed, the noisier the more; without such silence the filter
  // follows the noise by itself. Afterwards a gentle expander lowers what is left in the pauses (at most 14 dB).
  const nr = snr >= 52 ? 0 : snr >= 42 ? 12 : 18, nf = Math.max(-80, Math.min(-20, Math.round(floor)));
  const [on] = span(d0, Math.max(speech - 32, floor + 12)), t1 = r1(on * HOP - .15), prof = t1 - .3 >= .25;
  const denoise = !nr ? '' : prof ? `asendcmd=c='0.3 afftdn sn start; ${t1} afftdn sn stop',afftdn=nr=${nr}:nf=${nf}` : `afftdn=nr=${nr}:nf=${nf}:tn=1`;
  // a quiet voice is lifted to a common level first, then a gentle compressor evens out soft and loud words
  const hp = Math.round(Math.max(70, Math.min(120, pitch(raw, d0, speech) * .6)));
  const chain = [`highpass=f=${hp},highpass=f=${hp}`, denoise, `volume=${r1(-12 - speech)}dB`, 'acompressor=threshold=-22dB:ratio=2:attack=8:release=160:knee=6',
    'agate=threshold=0.004:ratio=2:range=0.2:attack=10:release=250:knee=4:detection=rms'].filter(Boolean).join(',');
  const x = pcm(p, chain), d = frames(x), f2 = pct(d, .1), s2 = pct(d, .95);
  const [a, b] = span(d, Math.max(s2 - 32, f2 + 12)), n0 = Math.max(0, Math.round((a * HOP - .1) * SR)), n1 = Math.min(x.length, Math.round((b * HOP + .25) * SR));
  if (n1 - n0 < SR * .3) { skipped.push(`${label} (${basename(p)}: no speech found)`); continue; }
  const y = x.slice(n0, n1), fi = Math.round(.015 * SR), fo = Math.round(.08 * SR); // short fades: no click where the cut is
  for (let i = 0; i < fi; i++) y[i] *= i / fi; for (let i = 0; i < fo; i++) y[y.length - 1 - i] *= i / fo;
  // loudness: one fixed gain to the level of the computer voices (no pumping, also right for lines under 3 s), and a
  // limiter at -2.5 dB working at 4x the sample rate, so peaks between samples are caught too and the AAC file never clips
  const input = Buffer.from(y.buffer), gain = r1(TARGET - loud(input));
  // AAC itself can push a peak up by a dB or two: measure the finished file and limit harder until it stays under -1 dB
  for (let lim = -2.5, k = 0; k < 4; k++) {
    ff(['-y', '-v', 'error', ...RAW, '-i', 'pipe:0', '-af', `volume=${gain}dB,aresample=192000,alimiter=limit=${r1(10 ** (lim / 20) * 1000) / 1000}:attack=4:release=60:level=disabled,aresample=44100`, '-ar', '44100', '-c:a', 'aac', '-b:a', '64k', to], input);
    const tp = peak(to); if (tp <= -1) break; lim -= tp + 1.2;
  }
  const sec = Math.round(y.length / SR * 100) / 100;
  index[file] = { sig: 'recorded', sec, recorded: true, by: people[label.replace(/_\d+$/, '')].name, label };
  report.push({ label, file, from: basename(p), was: r1(raw.length / SR), sec, noise: r1(floor), cleaned: nr, lowcut: hp, profile: !!(nr && prof), lift: r1(-12 - speech), chain });
  placed.add(label); console.log(`${label} -> voice/${file}.m4a ${sec} s (recording ${r1(raw.length / SR)} s; noise ${r1(floor)} dB${nr ? `, ${nr} dB taken out${prof ? '' : ' (no silence for a profile)'}` : ', clean'}; voice ${-12 - speech >= 0 ? '+' : ''}${r1(-12 - speech)} dB)`); done++;
}
writeFileSync(indexFile, JSON.stringify(index));
if (process.env.REPORT) writeFileSync(process.env.REPORT, JSON.stringify(report, null, 1));
const missing = Object.keys(files).filter((l) => !placed.has(l) && !index[files[l]]?.recorded);
console.log(`\n${done} recordings placed.${unknown.length ? ` Not recognised: ${unknown.join(', ')}.` : ''}`);
if (skipped.length) console.log(`Not used: ${skipped.join('; ')}.`);
if (missing.length) {
  const by = {}; for (const l of missing) (by[l.replace(/_\d+$/, '')] ??= []).push(l);
  console.log('Still computer voice: ' + Object.entries(by).map(([c, l]) => `${people[c].name} ${l.length}${l.length < 4 ? ` (${l.join(', ')})` : ''}`).join(', '));
}
console.log('Now run: node tools/lips.mjs, then node tools/manifest.mjs');

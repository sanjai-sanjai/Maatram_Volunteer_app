// Lip sync for every voice line: listens to each packs/<game>/voice/<line>.m4a with Rhubarb Lip Sync (its phonetic mode,
// which works for Tamil and any other language) and writes packs/<game>/lips.json: per line the mouth shapes and when they start.
//   node tools/lips.mjs [game]
// Needs ffmpeg and Rhubarb Lip Sync 1.14 (https://github.com/DanielSWolf/rhubarb-lip-sync/releases): set RHUBARB to rhubarb.exe, or have it on PATH.
// Wherever the recording itself goes quiet for 0.15 s or more, the mouth rests, which Rhubarb alone does not always do.
// Only new or changed recordings are analysed again, so run it after tools/recordings.mjs or tools/voices.mjs. Afterwards run: node tools/manifest.mjs
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const game = process.argv[2] ?? 'school_visit', rhubarb = process.env.RHUBARB ?? 'rhubarb';
const dir = resolve(process.env.GAME_OUT ?? '../assets/game', 'packs', game), voice = join(dir, 'voice'), file = join(dir, 'lips.json');
const old = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8')) : {}, out = {}, tmp = mkdtempSync(join(tmpdir(), 'lips-'));
const run = (cmd, a) => { const r = spawnSync(cmd, a, { maxBuffer: 1 << 26 }); if (r.error || r.status) throw new Error(`${cmd}: ${r.error?.message ?? r.stderr.toString().trim().split('\n').pop()}`); return r; };
let fresh = 0;
/** Bump when the analysis changes, so every line is analysed again. */
const VERSION = 2;
/** Hundredths of a second in which the line is quiet: 30 dB under its loud parts, for at least 0.15 s, not counting both ends. */
function pauses(wav) {
  const a = new Float32Array(new Uint8Array(run('ffmpeg', ['-v', 'error', '-i', wav, '-f', 'f32le', '-']).stdout).buffer), n = Math.floor(a.length / 160);
  const db = Array.from({ length: n }, (_, i) => { let e = 0; for (let j = i * 160; j < i * 160 + 160; j++) e += a[j] * a[j]; return 10 * Math.log10(e / 160 + 1e-12); });
  const ref = [...db].sort((x, y) => x - y)[Math.floor(n * .95)] ?? 0, quiet = new Uint8Array(n);
  for (let i = 0; i < n;) {
    if (db[i] >= ref - 30) { i++; continue; }
    let e = i; while (e < n && db[e] < ref - 30) e++;
    if (e - i >= 15 && i >= 5 && e <= n - 5) quiet.fill(1, i + 3, e - 3); // a little of the pause either side stays for moving in and out
    i = e;
  }
  return quiet;
}
try {
  const ids = readdirSync(voice).filter((f) => f.endsWith('.m4a')).map((f) => f.slice(0, -4)).sort();
  for (const [n, id] of ids.entries()) {
    const h = createHash('sha256').update(readFileSync(join(voice, `${id}.m4a`))).update(String(VERSION)).digest('hex').slice(0, 12);
    if (old[id]?.h === h) { out[id] = old[id]; continue; }
    const wav = join(tmp, 'a.wav'), json = join(tmp, 'a.json');
    run('ffmpeg', ['-v', 'error', '-y', '-i', join(voice, `${id}.m4a`), '-ac', '1', '-ar', '16000', wav]);
    run(rhubarb, ['-q', '-r', 'phonetic', '-f', 'json', '--extendedShapes', 'GHX', '-o', json, wav]);
    const cues = JSON.parse(readFileSync(json, 'utf8')).mouthCues, quiet = pauses(wav), end = Math.round(cues.at(-1).end * 100);
    const at = new Array(Math.max(end, quiet.length)).fill('X');
    for (const c of cues) at.fill(c.value, Math.round(c.start * 100), Math.round(c.end * 100));
    quiet.forEach((q, i) => { if (q) at[i] = 'X'; });
    // "X0A3E11…": shape, then its start in hundredths of a second
    out[id] = { h, c: at.map((v, i) => (v !== at[i - 1] ? v + i : '')).join('') };
    fresh++; process.stdout.write(`\r${n + 1}/${ids.length} ${id}            `);
  }
} finally { rmSync(tmp, { recursive: true, force: true }); }
writeFileSync(file, JSON.stringify(out));
console.log(`\n${Object.keys(out).length} lines with lip sync (${fresh} analysed now) -> ${file}`);

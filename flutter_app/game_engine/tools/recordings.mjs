// Puts real voice recordings into the game. Name each file with its label from the voice-over booklets
// (PAR_01.m4a, VOLF_12.mp3, HM_03.wav ...; the labels are in content/<game>/recordings.json). Any format ffmpeg reads.
//   node tools/recordings.mjs <folder with recordings> [game]
// Each file is trimmed of long silence at both ends, levelled like the other voices and written to
// packs/<game>/voice/<line>.m4a. voice.json marks it as recorded, so tools/voices.mjs never replaces it.
// Afterwards run: node tools/manifest.mjs
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { basename, extname, join, resolve } from 'node:path';

const [dir, game = 'school_visit'] = process.argv.slice(2);
if (!dir) { console.error('usage: node tools/recordings.mjs <folder with recordings> [game]'); process.exit(1); }
const { people, files } = JSON.parse(readFileSync(`content/${game}/recordings.json`, 'utf8'));
const out = resolve(process.env.GAME_OUT ?? '../assets/game', 'packs', game, 'voice'), indexFile = join(out, '..', 'voice.json');
const index = JSON.parse(readFileSync(indexFile, 'utf8'));
// "PAR_01.m4a", "par-1.mp3" and "PAR 01 (2).wav" all mean PAR_01
const codes = Object.keys(people).sort((a, b) => b.length - a.length), re = new RegExp(`^(${codes.join('|')})[\\s_-]*0*(\\d{1,3})(?!\\d)`, 'i');
const found = new Map(), unknown = [];
for (const f of readdirSync(dir)) {
  const p = join(dir, f); if (!statSync(p).isFile()) continue;
  const m = basename(f, extname(f)).trim().match(re), label = m && `${m[1].toUpperCase()}_${m[2].padStart(2, '0')}`;
  if (!label || !files[label]) { unknown.push(f); continue; }
  if (found.has(label)) { console.log(`! two files for ${label}: ${basename(found.get(label))} and ${f}; using neither, keep one`); found.set(label, null); continue; }
  found.set(label, p);
}
const trim = 'silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.2,areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.3,areverse';
let done = 0;
for (const [label, p] of [...found].sort()) {
  if (!p) continue;
  const file = files[label], to = join(out, file + '.m4a');
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', p, '-af', `${trim},highpass=f=70,loudnorm=I=-17:TP=-1.5:LRA=9`, '-ac', '1', '-ar', '44100', '-c:a', 'aac', '-b:a', '64k', to]);
  const sec = +execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', to]).toString().trim();
  if (!(sec > .3)) throw new Error(`${label} (${basename(p)}) is empty after trimming silence`);
  index[file] = { sig: 'recorded', sec: Math.round(sec * 100) / 100, recorded: true, by: people[label.replace(/_\d+$/, '')].name, label };
  console.log(`${label} -> voice/${file}.m4a ${index[file].sec} s`); done++;
}
writeFileSync(indexFile, JSON.stringify(index));
const missing = Object.keys(files).filter((l) => !found.get(l) && !index[files[l]]?.recorded);
console.log(`\n${done} recordings placed.${unknown.length ? ` Not recognised: ${unknown.join(', ')}.` : ''}`);
if (missing.length) {
  const by = {}; for (const l of missing) (by[l.replace(/_\d+$/, '')] ??= []).push(l);
  console.log('Still computer voice: ' + Object.entries(by).map(([c, l]) => `${people[c].name} ${l.length}`).join(', '));
}
console.log('Now run: node tools/manifest.mjs');

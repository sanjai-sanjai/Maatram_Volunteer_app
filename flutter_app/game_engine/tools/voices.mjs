// Speaks every line of content/<game>/script.json with ElevenLabs and writes voice/<id>[-m|-f].m4a into the pack.
// Run on a developer computer only: the key never goes into the app.
//   node --env-file=.env tools/voices.mjs [game] [only these ids...]
// .env holds ELEVENLABS_API_KEY (made by `npx @elevenlabs/cli onboard init`; never commit it).
// Files that already match their text, voice and model are skipped, so it can be run again after changes.
import { ElevenLabsClient } from '@elevenlabs/elevenlabs-js';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const [game = 'school_visit', ...only] = process.argv.slice(2);
const script = JSON.parse(readFileSync(`content/${game}/script.json`, 'utf8')), model = script.tts.model;
const out = resolve(process.env.GAME_OUT ?? '../assets/game', 'packs', game, 'voice'), indexFile = join(out, '..', 'voice.json');
mkdirSync(out, { recursive: true });
const index = existsSync(indexFile) ? JSON.parse(readFileSync(indexFile, 'utf8')) : {};
const el = new ElevenLabsClient();

// Every recording to make: [file, voices, text]. The player speaks in two voices; the class answers as a chorus.
const jobs = [];
for (const [id, l] of Object.entries(script.lines)) {
  if (only.length && !only.includes(id)) continue;
  const base = id.replaceAll('~', '_');
  if (l.who === 'player') for (const g of ['m', 'f']) jobs.push([`${base}-${g}`, [`player_${g}`], l.ta]);
  else jobs.push([base, l.who === 'class' ? script.tts.chorus : [l.who], l.ta]);
}
const sig = (who, text) => createHash('sha1').update([model, text, ...who.map((w) => script.voices[w])].join('|')).digest('hex').slice(0, 12);
// real recordings (tools/recordings.mjs) are never replaced
const todo = jobs.filter(([f, who, text]) => !index[f]?.recorded && (index[f]?.sig !== sig(who, text) || !existsSync(join(out, f + '.m4a'))));

// Stop before starting when the month's allowance is not enough: no paid overage, no half-voiced game.
const rate = (await el.models.list()).find((m) => m.modelId === model)?.modelRates?.characterCostMultiplier ?? 1;
const need = Math.ceil(todo.reduce((n, [, who, text]) => n + text.length * who.length, 0) * rate);
const sub = await el.user.subscription.get(), left = sub.characterLimit - sub.characterCount;
console.log(`${todo.length} of ${jobs.length} recordings to make, about ${need} credits; ${left} left on the ${sub.tier} plan.`);
if (need > left) { console.error('Not enough credits this month. Nothing was made.'); process.exit(1); }

const tmp = join(tmpdir(), 'mq-voice-' + process.pid); mkdirSync(tmp, { recursive: true });
const ff = (...a) => execFileSync('ffmpeg', ['-v', 'error', '-y', ...a]);
for (const [file, who, text] of todo) {
  const parts = [];
  for (const [i, w] of who.entries()) {
    let res;
    for (let t = 1; ; t++) {
      try { res = await el.textToSpeech.convert(script.voices[w], { text, modelId: model, languageCode: 'ta', outputFormat: 'mp3_44100_128' }).withRawResponse(); break; }
      catch (e) { if (t >= 4 || ![429, 500, 502, 503].includes(e?.statusCode)) throw e; await new Promise((r) => setTimeout(r, 4000 * t)); }
    }
    const p = join(tmp, `${file}.${i}.mp3`); writeFileSync(p, Buffer.from(await new Response(res.data).arrayBuffer())); parts.push(p);
  }
  // A chorus starts a moment apart; everything gets the same loudness so no one shouts.
  const mix = parts.length > 1 ? ['-filter_complex', parts.map((_, i) => `[${i}:a]adelay=${i * 70}|${i * 70}[a${i}]`).join(';') + ';' + parts.map((_, i) => `[a${i}]`).join('') + `amix=inputs=${parts.length}:normalize=0,loudnorm=I=-17:TP=-1.5:LRA=9[o]`, '-map', '[o]'] : ['-af', 'loudnorm=I=-17:TP=-1.5:LRA=9'];
  ff(...parts.flatMap((p) => ['-i', p]), ...mix, '-ac', '1', '-ar', '44100', '-c:a', 'aac', '-b:a', '64k', join(out, file + '.m4a'));
  const sec = +execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', join(out, file + '.m4a')]).toString().trim();
  index[file] = { sig: sig(who, text), sec: Math.round(sec * 100) / 100 };
  writeFileSync(indexFile, JSON.stringify(index));
  console.log(file, index[file].sec + ' s');
}
rmSync(tmp, { recursive: true, force: true });
writeFileSync(join(out, '..', 'script.json'), JSON.stringify({ version: script.version, lines: script.lines }));
const after = await el.user.subscription.get();
console.log(`Done. ${after.characterCount - sub.characterCount} credits used, ${after.characterLimit - after.characterCount} left. Now run: node tools/lips.mjs, then node tools/manifest.mjs`);

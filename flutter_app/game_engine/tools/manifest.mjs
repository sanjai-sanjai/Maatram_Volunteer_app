// Lists every file of every game pack with its size and checksum: node tools/manifest.mjs [packs folder]
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';
const root = process.argv[2] ?? join(process.env.GAME_OUT ?? '../assets/game', 'packs');
const walk = (d) => readdirSync(d).flatMap((f) => (statSync(join(d, f)).isDirectory() ? walk(join(d, f)) : [join(d, f)]));
for (const game of readdirSync(root)) {
  const dir = join(root, game);
  const files = walk(dir).filter((f) => !f.endsWith('manifest.json')).sort().map((f) => { const b = readFileSync(f); return { p: relative(dir, f).replaceAll('\\', '/'), s: b.length, h: createHash('sha256').update(b).digest('hex').slice(0, 32) }; });
  const version = createHash('sha256').update(files.map((f) => f.p + f.h).join()).digest('hex').slice(0, 12), total = files.reduce((a, f) => a + f.s, 0);
  writeFileSync(join(dir, 'manifest.json'), JSON.stringify({ game, version, total, files }));
  console.log(game, version, files.length, 'files', (total / 1048576).toFixed(1), 'MB');
}

// Prints the voice-over booklets that make.py wrote (<out>/_build/*.html) to PDF with Chrome.
// node tools/voiceover/print.mjs <output folder>
import puppeteer from 'puppeteer-core';
import { readdirSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const out = resolve(process.argv[2] ?? '.'), build = join(out, '_build');
const b = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: 'new', args: ['--allow-file-access-from-files'] });
for (const f of readdirSync(build).filter((x) => x.endsWith('.html'))) {
  const g = await b.newPage();
  await g.goto(pathToFileURL(join(build, f)).href, { waitUntil: 'load' }); await g.evaluate(() => document.fonts.ready);
  await g.pdf({ path: join(out, f.replace(/\.html$/, '.pdf')), preferCSSPageSize: true, printBackground: true });
  console.log('wrote', f.replace(/\.html$/, '.pdf')); await g.close();
}
await b.close();
rmSync(build, { recursive: true, force: true }); // the pages hold the photos; only the PDFs are kept

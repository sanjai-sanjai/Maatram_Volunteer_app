import { createReadStream, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { defineConfig } from 'vite';

// The finished module and the game packs live in the Flutter app, once: flutter_app/assets/game
const GAME = resolve(process.env.GAME_OUT ?? '../assets/game');

// Relative paths: the same build is served by the Flutter web app and by the phone's own
// local server. Everything is bundled; nothing comes from a CDN.
export default defineConfig({
  base: './',
  build: { outDir: GAME, emptyOutDir: false, target: 'es2022', assetsInlineLimit: 0, chunkSizeWarningLimit: 4000, sourcemap: false },
  optimizeDeps: { exclude: ['@babylonjs/havok'] },
  plugins: [{
    name: 'game-packs', // while developing, serve the packs straight from the app's assets
    configureServer(s) {
      s.middlewares.use((q, r, next) => {
        const p = decodeURIComponent((q.url ?? '').split('?')[0]), f = join(GAME, p);
        if (!p.startsWith('/packs/') || p.includes('..') || !existsSync(f)) { next(); return; }
        r.setHeader('cache-control', 'no-cache'); createReadStream(f).pipe(r);
      });
    },
  }],
});

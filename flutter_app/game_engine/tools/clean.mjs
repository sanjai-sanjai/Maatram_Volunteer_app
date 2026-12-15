// Removes only the old compiled files (assets/game/assets), never the game packs.
import { rmSync } from 'node:fs';
import { resolve } from 'node:path';
rmSync(resolve(process.env.GAME_OUT ?? '../assets/game', 'assets'), { recursive: true, force: true });

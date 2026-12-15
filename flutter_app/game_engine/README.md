# Volunteer Adventures: the 3D game module

Babylon.js 9 (pictures), Havok (physics), TypeScript and Vite. Blender prepares the models. Nothing is loaded from a CDN.
The finished build and the game files live in `flutter_app/assets/game`, so every app build contains them.

## Build

```
cd flutter_app/game_engine
npm install
npm run dev      # http://127.0.0.1:5199/?game=school_visit&local=1
npm test         # rules of the mission, saving, bridge messages
npm run build    # writes flutter_app/assets/game and refreshes the manifest
```

Then build the app as usual (`flutter build web --release --no-web-resources-cdn`, `flutter build apk`).

OneDrive makes `npm install` slow. Copying this folder elsewhere and building with `GAME_OUT=<project>/flutter_app/assets/game npm run build` works too.

## Voices

The dialogue is `content/school_visit/script.json` (Tamil, English subtitles, who speaks, gesture, face). To speak it:

```
npx -y @elevenlabs/cli@latest onboard init   # once: signs in and writes .env (never commit it)
npm run voices                               # only changed lines are made again
node tools/manifest.mjs
```

The key stays on the developer's computer. The app only contains the finished `.m4a` files. The tool stops before starting if the month's ElevenLabs allowance is too small.

After changing a file in `assets/game/packs`, run `node tools/manifest.mjs`. Otherwise the size and checksum test rejects the file.

### Real voices

Real people can replace the computer voices. `tools/voiceover` makes the recording booklets (one PDF for the Maatram team, one for the volunteer, one for everyone else, and one for the narrator alone): every line with its Tamil text, meaning, tone, a Tamil குறிப்பு on how to say it, and the file name to save it as (`PAR_01`, `VOLF_12`, `HM_03` ...). `content/school_visit/recordings.json` says which voice file each name becomes.

```
python tools/voiceover/make.py "<folder with photos>" "<output folder>"   # photos named <Name>.png
node tools/voiceover/print.mjs "<output folder>"                         # needs puppeteer-core and Chrome
node tools/recordings.mjs "<folder with the recordings>"                  # any audio format
node tools/manifest.mjs
```

`recordings.mjs` trims long silence, levels the sound like the other voices and marks each file as recorded in `voice.json`, so `npm run voices` never replaces it. It lists files it does not recognise and the lines that still use the computer voice. If a line's text changes, the booklets and recordings must be made again for that line.

## How it fits together

```
Flutter app
  features/adventures/adventures.dart          list of the six adventures (one entry each)
  features/adventures/adventures_section.dart  cards on the dashboard
  features/adventures/adventure_screen.dart    full screen, sideways, back button, pause, messages
  core/platform/game_view_web.dart             iframe on the same website
  core/platform/game_view_io.dart              WebView + small file server on 127.0.0.1 (Android, iPhone)
  core/backend/adventure_store.dart            saved games and Priority Pass, waiting list when offline
Supabase
  supabase/migrations/0005_adventures.sql      tables, row level security, functions
Game module (this folder)
  src/main.ts                 chooses the game, download, errors
  src/core/pack.ts            game files: size, checksum, resume, cache
  src/core/bridge.ts          messages to and from the app
  src/core/stage.ts           engine, light, quality levels, automatic resolution
  src/core/campus.ts          school, places, light maps, doors, signs
  src/core/nav.ts map.ts      ways through the school, mini map
  src/core/people.ts          characters, animation, faces, eyes, lips
  src/core/player.ts input.ts walking, running, physics, camera, joystick
  src/core/audio.ts           voice, music, ambience, effects, ducking
  src/core/quest.ts           the order of the mission; nothing can be skipped
  src/core/game.ts            what every adventure shares: followers, goals, dialogue, pause
  src/games/school-visit/     the story of this adventure
```

## Messages

Text in JSON, at most 200,000 characters. Both sides ignore everything they do not know.

| App to game (`to: "maatram-game"`) | Meaning |
| --- | --- |
| `profile` | display name, a short device key, signed in or not, saved game, Priority Pass |
| `pause`, `resume`, `back`, `dispose` | phone call, return, back button, leaving |
| `pass` | `activated` (stored in the database), `pending` (waiting for internet), `error`, `signin` |

| Game to app (`from: "maatram-game"`) | Meaning |
| --- | --- |
| `ready`, `loading`, `initialized` | start |
| `character`, `checkpoint`, `completed`, `restart` | progress; `checkpoint` carries the saved game |
| `pass` | the volunteer agreed to register interest |
| `paused`, `resumed`, `exit`, `settings`, `error` | state |

The game never gets a Supabase key, email, phone number, student ID or session. On the web both sides check the origin and the window. On a phone the WebView can only open the local server's own pages.

## Saving

Every step is stored on the device, then sent by `save_adventure`. The database keeps the save that is further unless the volunteer chose "Start again". Offline steps wait on the device and are sent later. Finishing the game never adds volunteering hours.

## Checks

| Command | What it does |
| --- | --- |
| `npm test` | rules and messages |
| `node tools/play.mjs <folder>` | plays the whole adventure with real movement and takes pictures |
| `node tools/check.mjs <folder> 844x390` | panels, joystick, back button, phone call, wrong answers, every Priority Pass reply |
| `URL=<built page> node tools/download.mjs <folder>` | interrupted, resumed, repeated and damaged downloads |
| `URL=<built page> node tools/voicecheck.mjs <folder>` | dialogue text, subtitles and voices in the built game |
| `node tools/perf.mjs 844x390` | start time, frame rate, memory for each quality level |

They use the installed Chrome (`CHROME=<path>` for another one) and the dev server unless `URL` is set.

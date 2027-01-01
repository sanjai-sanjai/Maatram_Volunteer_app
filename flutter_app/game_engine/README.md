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
node tools/lips.mjs                          # lip sync for new or changed lines
node tools/manifest.mjs
```

The key stays on the developer's computer. The app only contains the finished `.m4a` files. The tool stops before starting if the month's ElevenLabs allowance is too small.

After changing a file in `assets/game/packs`, run `node tools/manifest.mjs`. Otherwise the size and checksum test rejects the file.

### Real voices

Real people can replace the computer voices. `tools/voiceover` makes the recording booklets (one PDF for the Maatram team, one for the volunteer, one for everyone else, and one for the narrator alone): every line with its Tamil text, meaning, tone, a Tamil குறிப்பு on how to say it, and the file name to save it as (`PAR_01`, `VOLF_12`, `HM_03` ...). `content/school_visit/recordings.json` says which voice file each name becomes.

```
python tools/voiceover/make.py "<folder with photos>" "<output folder>"   # photos named <Name>.png
node tools/voiceover/print.mjs "<output folder>"                         # needs puppeteer-core and Chrome
node tools/recordings.mjs "<folder>" ["<more folders>" ...]             # any audio format, subfolders too
node tools/lips.mjs                                                     # lip sync for new or changed lines
node tools/manifest.mjs
```

`recordings.mjs` cleans each recording like a studio would: it cuts rumble just under the speaker's own pitch, takes out steady background noise (learnt from the silence before the first word when there is enough), evens out loud and soft words, and lifts quiet voices. It then trims the silence at the start and end (a record-button click is not taken for a word), levels the line to the loudness of the computer voices (-17 LUFS, peaks under -1 dB) and marks it as recorded in `voice.json`, so `npm run voices` never replaces it. It lists files it does not recognise, files it could not use (an empty file, for example) and the lines that still use the computer voice. With `REPORT=<file.json>` it also writes what it did to each file. If a line's text changes, the booklets and recordings must be made again for that line.

### Lip sync

`tools/lips.mjs` listens to every voice file with [Rhubarb Lip Sync](https://github.com/DanielSWolf/rhubarb-lip-sync) 1.14 (its phonetic mode, which works for Tamil) and writes `packs/<game>/lips.json`: for each line, which mouth shape is needed from when (`X0B12D25…` is shape X from 0 s, B from 0.12 s, D from 0.25 s). Where the recording itself is quiet for 0.15 s or more, the mouth rests. Only new or changed files are analysed again (about 2 s a line). It needs ffmpeg, and Rhubarb on PATH or in `RHUBARB` (the path to `rhubarb.exe`).

In the game (`src/core/lips.ts`) each shape becomes the face's own mouth shapes (lips together for m, b, p; teeth on the lip for f, v; round for o, u ...), moving into the next one just before it is heard. The time comes from the sound card's own clock, less the time the sound takes to reach the speaker, so the lips stay with the voice even when a phone is slow to draw. A line without lip sync still moves the mouth by its loudness, as before. `node tools/lipcheck.mjs ../assets/game` speaks lines in the running game and measures how well the mouth follows (`OLD=1` measures the loudness method).

Light hardly reaches inside a mouth, but the engine does not know that, so the tongue mirrored the blue sky. `people.ts` finds the tongue, teeth and gums of each head (the same corner of the picture in every head of this cast) and gives them a small shading map: darkest at the back, the front teeth least.

The opening flight follows the narrator: when `sky.1` and `sky.2` together take longer than the computer voice did, the camera flies more slowly by the same amount, so it still reaches the volunteer as `sky.3` begins.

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
  src/core/pack.ts            game files: size, checksum, resume, cache; voices and music are read when they are needed
  src/core/bridge.ts          messages to and from the app
  src/core/stage.ts           engine, light, quality levels, automatic resolution
  src/core/post.ts            High and Ultra: glow and colours in one pass instead of two
  src/core/join.ts            merges the parts of a person or building that share a material (fewer draw calls)
  src/core/pictures.ts        unpacks pictures off the main thread, keeps every picture once, frees the files afterwards
  src/core/perf.ts            measuring overlay, for development only
  src/core/campus.ts          school, places, light maps, doors, signs
  src/core/nav.ts map.ts      ways through the school, mini map
  src/core/people.ts          characters, animation, faces, eyes, lips, shade inside the mouth
  src/core/lips.ts            lip sync: the mouth shapes of lips.json, in time with the sound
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
| `node tools/probe.mjs low SCHOOL_ENTERED 4` | one scene on a 4 times slower processor: frame rate, script and graphics time, what is drawn (`GPU=low`, `PROF=1`) |

They use the installed Chrome (`CHROME=<path>` for another one) and the dev server unless `URL` is set.

## Measuring speed

On a phone (nothing of this is in a release build):

```
flutter run --profile --dart-define=GAME_PERF=true
adb logcat | grep MQPERF      # every 10 s: fps, frame times, script and graphics card time, draw calls, memory
```

In a browser add `&perf=1` to the game's address. On the computer, always with the charger in and nothing else running:

| Command | What it does |
| --- | --- |
| `node tools/trial.mjs <old build> <new build> <out.jsonl> 5` then `python tools/summary.py <out.jsonl>` | before and after, taking turns, with averages, 1% low, p50/p95/p99. With `AC=1` it waits for the charger and repeats samples the laptop slowed down |
| `node tools/endure.mjs <build> 45` | long play: speed, memory, pictures, sounds, physics, listeners per minute |
| `node tools/soak.mjs <build> 1 10` | 100 pauses, ten times in and out |
| `node tools/views.mjs <build> <folder> low,medium,high` then `python tools/compare.py <old folder> <new folder>` | the same 28 pictures from two versions, compared point by point |
| `node tools/motion.mjs film\|rates\|walls <build>` | the same in motion; movement at 24 to 120 fps; 150 runs into walls |
| `node tools/passes.mjs <build> high` | graphics card time of every drawing pass |
| `node tools/ready.mjs <build>` | every voice, person and picture there when it is needed, also offline |
| `node tools/switch.mjs <build> <folder>` | changing the quality during play |
| `node tools/appcheck.mjs <app address> <folder> 10` | the game inside the Flutter web app |
| `node tools/visits.mjs <app address> 12` | memory of every browser process after each visit to the game |
| `node tools/overlap.mjs <build>` | lines of dialogue that follow each other: none cut off, no two voices |
| `node tools/beat.mjs 4 25 <build> [build…]` | late frames of an empty page and of builds, to tell the computer's hitches from the game's |

`<build>` is a folder like `flutter_app/assets/game`. What was changed for speed and what it brought: `docs/PERFORMANCE_REPORT.md`.

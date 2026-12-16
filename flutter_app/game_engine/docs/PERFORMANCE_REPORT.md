# School Visit: performance report, 16 December 2026

Audit and plan: `PERFORMANCE_AUDIT.md`. This file says what was changed, what it brought, what was checked and what is still open.

## In short

- **The picture is the same.** No resolution, texture, model, light, shadow or effect was lowered. 84 pictures from identical cameras were compared.
- **The game does the same with less work**: 15 to 37% less processor time per frame, 7 to 10% less graphics card time on Medium and High, 21 to 41% fewer draw calls, 23 to 30% less script memory, 14 to 16% less texture memory.
- **It starts faster**: 16 to 39% sooner, and it reads 32% less before the menu.
- **More frames where the computer was the limit**: High in the classroom +13%; with a processor slowed 4x +17 to +30% on Medium and High.
- **No more frames where the screen was the limit**: Low and Medium already ran at the screen's speed. There the gain is spare time and heat, not frames.
- **No phone was connected. Mobile verification is pending** (section 9).

## 1. How it was measured

Everything in sections 2 to 7 is **measured**, unless it says "estimate".

- Computer: Intel i5-12450HX, Intel UHD Graphics (the weak built-in card, forced on purpose), Windows 11, Chrome without a window, picture 844x390 at 2x, fixed quality, automatic resolution off.
- The original and the final version took turns (A B, B A, ...). Every sample had a fresh browser, the same random numbers and the same 15 seconds: running with the team in the yard, or the questions in the classroom.
- A sample counts only with the charger in and the processor at normal speed. This laptop is 2 to 5 times slower on battery or when hot. Samples taken like that were thrown away and repeated.
- The tables show medians. "1% low" is the average of the slowest 1% of frames. "Processor" is the game's own work per frame, "graphics card" is the card's own clock.
- "Processor slowed 4x" is a Chrome setting. It shows how the game behaves with little processor power. **It is not a phone test.**

## 2. Before and after

**Full speed** (samples per version: Medium, yard 12+12, Medium, classroom 12+12, High, yard 4+4, High, classroom 4+4)

| | Medium, yard | Medium, classroom | High, yard | High, classroom |
|---|---|---|---|---|
| average fps | 56.0 → 56.0 (-0%) | 56.0 → 56.1 (+0%) | 54.6 → 55.5 (+2%) | 46.3 → 52.5 (+13%) |
| 1% low fps | 46.6 → 40.6 (-13%) | 49.1 → 47.3 (-4%) | 24.6 → 32.9 (+33%) | 33.7 → 31.4 (-7%) |
| frame p50 ms | 17.8 → 17.8 (+0%) | 17.9 → 17.8 (-1%) | 18.1 → 17.9 (-1%) | 21.6 → 19.1 (-11%) |
| frame p95 ms | 18.6 → 18.6 (+0%) | 18.6 → 18.6 (-0%) | 20.6 → 18.9 (-8%) | 23.4 → 20.9 (-11%) |
| frame p99 ms | 19.3 → 19.3 (+0%) | 19.2 → 19.1 (-1%) | 30.2 → 24.5 (-19%) | 26.9 → 23.5 (-12%) |
| worst frame ms | 26.1 → 34.4 (+32%) | 25.1 → 30.1 (+19%) | 55.8 → 42.1 (-24%) | 40.6 → 56.1 (+38%) |
| processor p50 ms | 6.15 → 4.75 (-23%) | 6.20 → 3.90 (-37%) | 6.85 → 5.80 (-15%) | 7.95 → 5.20 (-35%) |
| processor p95 ms | 9.35 → 7.75 (-17%) | 8.85 → 6.10 (-31%) | 10.05 → 8.25 (-18%) | 10.55 → 7.15 (-32%) |
| graphics card p50 ms | 11.29 → 10.19 (-10%) | 12.38 → 11.54 (-7%) | 17.68 → 15.93 (-10%) | 21.05 → 19.02 (-10%) |
| draw calls | 146 → 103 (-30%) | 127 → 74 (-41%) | 157 → 110 (-30%) | 148 → 89 (-40%) |
| script memory MB | 102 → 73 (-29%) | 102 → 72 (-29%) | 105 → 74 (-29%) | 105 → 74 (-29%) |
| textures MB | 425 → 362 (-15%) | 425 → 362 (-15%) | 462 → 389 (-16%) | 462 → 389 (-16%) |
| geometry MB | 8.9 → 11.8 (+33%) | 8.9 → 11.8 (+33%) | 8.9 → 11.9 (+34%) | 8.9 → 11.9 (+34%) |
| start to menu s | 4.3 → 3.6 (-16%) | 4.5 → 3.7 (-17%) | 6.0 → 3.6 (-39%) | 5.2 → 4.0 (-23%) |

**Processor slowed 4x** (samples per version: Medium, yard 4+4, Medium, classroom 4+4, High, yard 4+4, High, classroom 4+4)

| | Medium, yard | Medium, classroom | High, yard | High, classroom |
|---|---|---|---|---|
| average fps | 33.1 → 40.1 (+21%) | 37.2 → 43.6 (+17%) | 30.9 → 36.9 (+19%) | 31.6 → 40.9 (+30%) |
| 1% low fps | 12.6 → 19.1 (+52%) | 15.3 → 16.3 (+6%) | 12.5 → 15.7 (+25%) | 13.6 → 16.7 (+23%) |
| frame p50 ms | 28.1 → 23.8 (-15%) | 25.1 → 20.9 (-17%) | 30.6 → 26.1 (-14%) | 29.6 → 23.4 (-21%) |
| frame p95 ms | 46.4 → 36.5 (-21%) | 41.2 → 38.1 (-7%) | 48.0 → 37.3 (-22%) | 46.9 → 34.3 (-27%) |
| frame p99 ms | 67.7 → 48.8 (-28%) | 55.2 → 48.1 (-13%) | 63.2 → 53.0 (-16%) | 66.6 → 48.2 (-28%) |
| worst frame ms | 89.2 → 61.1 (-31%) | 80.7 → 87.2 (+8%) | 92.2 → 73.2 (-21%) | 83.0 → 78.3 (-6%) |
| processor p50 ms | 25.00 → 20.60 (-18%) | 23.45 → 19.05 (-19%) | 27.40 → 22.95 (-16%) | 27.90 → 21.75 (-22%) |
| processor p95 ms | 42.20 → 31.60 (-25%) | 38.55 → 35.55 (-8%) | 43.35 → 32.90 (-24%) | 44.45 → 31.30 (-30%) |
| graphics card p50 ms | 14.79 → 13.77 (-7%) | 15.73 → 12.88 (-18%) | 18.38 → 16.24 (-12%) | 20.88 → 18.73 (-10%) |
| draw calls | 145 → 101 (-30%) | 127 → 77 (-39%) | 155 → 108 (-30%) | 149 → 93 (-38%) |
| script memory MB | 102 → 72 (-29%) | 102 → 72 (-29%) | 104 → 73 (-30%) | 104 → 75 (-28%) |
| textures MB | 425 → 362 (-15%) | 425 → 362 (-15%) | 462 → 389 (-16%) | 462 → 389 (-16%) |
| geometry MB | 8.9 → 11.8 (+33%) | 8.9 → 11.8 (+33%) | 8.9 → 11.9 (+34%) | 8.9 → 11.9 (+34%) |
| start to menu s | 19.4 → 11.9 (-39%) | 20.8 → 14.2 (-32%) | 19.7 → 12.9 (-35%) | 19.9 → 14.5 (-27%) |

**Low, full speed** (samples per version: Low, yard 3+3, Low, classroom 3+3)

| | Low, yard | Low, classroom |
|---|---|---|
| average fps | 60.1 → 60.1 (-0%) | 60.1 → 60.1 (+0%) |
| 1% low fps | 55.4 → 54.5 (-2%) | 55.9 → 55.9 (+0%) |
| frame p50 ms | 16.7 → 16.7 (+0%) | 16.7 → 16.7 (+0%) |
| frame p95 ms | 17.2 → 17.2 (+0%) | 17.1 → 17.2 (+1%) |
| frame p99 ms | 17.6 → 17.5 (-1%) | 17.4 → 17.5 (+1%) |
| worst frame ms | 19.4 → 20.0 (+3%) | 20.2 → 18.9 (-6%) |
| processor p50 ms | 4.30 → 3.50 (-19%) | 3.70 → 3.00 (-19%) |
| processor p95 ms | 7.10 → 5.90 (-17%) | 6.00 → 4.80 (-20%) |
| graphics card p50 ms | 7.45 → 7.90 (+6%) | 10.32 → 10.62 (+3%) |
| draw calls | 117 → 93 (-21%) | 84 → 64 (-24%) |
| script memory MB | 98 → 70 (-29%) | 98 → 76 (-23%) |
| textures MB | 403 → 347 (-14%) | 403 → 347 (-14%) |
| geometry MB | 8.9 → 11.8 (+33%) | 8.9 → 11.8 (+33%) |
| start to menu s | 3.8 → 2.7 (-28%) | 3.9 → 2.8 (-28%) |

**Low, processor slowed 4x** (samples per version: Low, yard 3+3, Low, classroom 3+3)

| | Low, yard | Low, classroom |
|---|---|---|
| average fps | 51.1 → 54.7 (+7%) | 58.3 → 58.6 (+0%) |
| 1% low fps | 19.3 → 22.3 (+16%) | 24.7 → 25.6 (+4%) |
| frame p50 ms | 18.8 → 16.9 (-10%) | 16.6 → 16.7 (+1%) |
| frame p95 ms | 26.6 → 25.1 (-6%) | 21.5 → 21.5 (+0%) |
| frame p99 ms | 38.0 → 36.9 (-3%) | 30.7 → 28.8 (-6%) |
| worst frame ms | 80.1 → 68.5 (-14%) | 67.0 → 69.6 (+4%) |
| processor p50 ms | 16.00 → 13.60 (-15%) | 13.70 → 11.30 (-18%) |
| processor p95 ms | 22.70 → 21.40 (-6%) | 19.80 → 19.40 (-2%) |
| graphics card p50 ms | 7.59 → 7.98 (+5%) | 10.07 → 8.33 (-17%) |
| draw calls | 116 → 92 (-21%) | 84 → 64 (-24%) |
| script memory MB | 97 → 69 (-29%) | 97 → 69 (-29%) |
| textures MB | 403 → 347 (-14%) | 403 → 347 (-14%) |
| geometry MB | 8.9 → 11.8 (+33%) | 8.9 → 11.8 (+33%) |
| start to menu s | 14.6 → 9.3 (-37%) | 14.6 → 9.3 (-37%) |

**The Low tables are from the version before the last two rounds of work, not from the final one.** The repeat on the final version was stopped because the computer ran out of memory. The later rounds joined two effects on High and Ultra, left out shadow lookups where no sun arrives, let go of everything on leaving and repaired the dialogue.

The same for every quality: files read before the menu 337 → 96 (-72%), data read before the menu 39.0 → 26.7 MB (-32%), shaders built during play 0 → 0.

How to read this honestly:

- **1% low and worst frame at full speed show no reliable gain.** The 1% low rests on about eight frames per sample and the worst frame on one, so both move a lot between samples. Medium in the yard was lower in one session (44.0 → 36.7) and equal in the next with twice as many samples (46.6 → 46.8). Many of these late frames came once a second, also on an empty page, so they belong to the computer.
- **High in the classroom: worst frame 40.6 → 56.1 ms.** The panel with the first question now opens inside the measured 15 seconds. In the original it opened before, because the student's first question was cut off (section 3). Opening that panel costs one frame of 30 to 45 ms in both versions.
- **One long pause in each version**: 1.8 s in the original (High, yard) and 2.0 s in the final version (Medium, yard), one sample each. The game's own work in those frames was normal. The cause was not found; section 6 has more on this. In 45 minutes on the version before the last one the longest frame was 84 ms.
- Geometry memory is 33% higher (8.9 → 11.8 MB), because joined parts are stored once more for the shadows. Textures fell by 56 to 73 MB in return.
- Low needs 0.3 to 0.5 ms more on the graphics card.

## 3. What was changed

| Where | Change |
|---|---|
| `join.ts` (new), `campus.ts`, `people.ts` | Parts of the building and of each person that share a material are drawn together; one joined shadow body per person |
| `pictures.ts` (new) | Pictures are unpacked off the main thread; every picture is on the graphics card only once (the two logos were there 10 times) |
| `campus.ts` | No shadow lookup where the sun never reaches |
| `stage.ts` | Fewer objects looked at per frame, shadow map with one channel instead of four, everything released on leaving |
| `post.ts` (new) | Glow and colour in one pass on High and Ultra instead of two |
| `people.ts` | People outside the picture are not animated; people who sit still keep their position |
| `nav.ts` | Faster route search, and only when the player or the goal moved. This removed a hitch every 0.6 s |
| `game.ts`, `audio.ts`, `pack.ts`, `player.ts` | Voices, music and the chosen volunteer are loaded when needed, the next line ahead of time. A paused game draws nothing |
| `vite.config.ts` | Parts of the engine that are never used are left out |
| `perf.ts` (new) | Measuring overlay for development, never in a release |
| `game_channel.dart`, `game_view_io.dart`, `game_view_web.dart` | Overlay switch (`--dart-define=GAME_PERF=true`, ignored in release builds); on phones the game's program files may be kept between starts |

**Two dialogue faults of the original are gone.** A line could cut off the next one, so two voices overlapped or a line ended early. In 24 tested pairs the original had 11 that never ended, 15 cut off and 2 with two voices; the final version has 0, 0 and 1. The student's first question in the classroom was always cut off after 0.6 of its 5.6 seconds and is now heard in full.

**Assets: none changed.** All 275 files of the adventure (pictures, models, voices, music) are identical byte for byte.

## 4. Picture

| Check | Result |
|---|---|
| 28 cameras on Low, Medium and High, original against final (84 pictures) | average difference 83.8 dB, weakest picture 57.4 dB (above about 45 dB the eye sees no difference) |
| The same in motion: walking, people moving, shadows (version before the last one) | weakest picture 56.3 dB |
| Changing the quality during play | same picture as starting in that quality |
| Both volunteers, all team members, students | same models, textures and animations |

## 5. Movement and gameplay

| Check | Result |
|---|---|
| 150 runs into walls (version before the last one) | same end points as the original, 0 inside a wall, 0 fell through the floor |
| Same walk at 24, 30, 45 and 120 frames per second (version before the last one) | ends 0.66, 0.44, 0.23 and 0.21 m from the 60 fps walk (original 2.69, 2.01, 0.78 and 0.81 m) |
| Whole adventure, female volunteer, Medium | finished, no problems, 248 s |
| Whole adventure, male volunteer, a wrong answer first at every question, High | finished, no problems, 254 s |
| Panels, joystick, back button, phone call, wrong answers, Priority Pass replies | 54 of 54 |
| The same in portrait | 40 of 54; the same 14 fail in the original, because the game is played sideways and asks to turn the phone |
| Voices and subtitles in the built game | 5 of 5 |
| Interrupted, resumed, repeated and damaged downloads | 8 of 8 |
| Every voice, person and picture there before it is needed, both volunteers, also offline | 21 of 21 |
| Rules, messages, dialogue order, route search (`npm test`) | 23 of 23 |

Except for the first two rows, all of this ran again on the copy inside the finished app build. One earlier round was disturbed: a VPN program on the computer had used up all network connections, so single files failed to load. The game fetched them again by itself and the adventure still finished. The table shows the repeat without that disturbance.

## 6. Long play and memory

The player runs all over the campus while people talk, panels open and close, and the game is paused and sent to the background.

| Run | Charger | Frames per second | Script memory | Pauses over 0.1 s |
|---|---|---|---|---|
| 45 min, version before the last one | in | 59.4 to 60.0 | 43.6 to 44.2 MB | none, longest frame 84 ms |
| 45 min, final version, first 16 min | in | about 56 | 43.5 to 44.1 MB | 2 of about 2 s, 1 of 0.13 s, all in minutes 2 and 3 |
| the same run, other 29 min | **out** | about 40 | 43.7 to 43.8 MB | about 2 a minute of 0.25 to 0.5 s, from minute 24 |
| 9 min, final version, repeat | in | 59.9 to 60.0 | 43.7 to 44.3 MB | none, longest frame 56 ms |

**Nothing piles up.** In every run the number of textures (362 MB), shapes (244), shaders (22), physics bodies (3) and drawing loops (1) was the same in the first and the last minute, and page elements, listeners and playing sounds went up and down without a trend. No errors.

**About the pauses in the 45-minute run on the final version:** the game's own work in them was 2 to 6 ms, so the game was not busy. In minutes 2 and 3 thousands of files were being copied on the same computer. The later ones began in the minute in which Windows reported that the Wi-Fi had failed, while the laptop ran on battery. A later comparison of the original, the final version and an empty page (5 minutes each, the charger came back during it) showed no such pause in any of them, and neither did the repeat. This points to the computer, but it is not proven. The repeat was planned for 30 minutes and was stopped after 9, because the computer ran out of memory.

| Check | Result |
|---|---|
| 100 pauses in a row (version before the last one) | memory, listeners and pictures unchanged, 0 draw calls while paused |
| 10 times in and out of the game (same version) | ready in 2.6 to 6.9 s; after leaving 487 to 944 MB for the whole browser, without a trend |
| 10 visits inside the Flutter web app, memory after a clean-up | 705 → 907 MB, level from visit 4 on (one value of 1153 MB in between); original 717 → 943 MB |
| The same without a clean-up | 854 to 1359 MB; original 884 to 1394 MB |
| 14 visits in an earlier run, after a clean-up | level at about 850 MB from visit 5 on; original the same |

Known and unchanged: every visit to the home page leaves about 2 to 3 MB, because the video package keeps an empty video element. This comes from `video_player_web`, not from the game, and the original does the same.

## 7. Flutter app

| Check | Result |
|---|---|
| `flutter analyze` | no issues |
| `flutter test` | 154 of 154 |
| Web release build | built; the game in it is byte for byte the tested one |
| Android release build (64-bit phones) | built; all 351 game files are byte for byte the tested ones. **Not run on a phone** |
| The game inside the web release build: opens, gets only name, device key, saved game and pass, overlay off, story starts, progress kept, stands still in the background, goes on again, 10 times out and in, saved game offered, no errors | 12 of 12 |
| The original in the same check | 11 of 12: it keeps drawing in the background |
| Opening the game again inside the app | 5.9 s, original 6.9 s (middle of 10) |

The web checks ran signed out. Saving, rewards and Priority Pass for signed-in volunteers are covered by the Flutter tests with recorded answers, not by the live database.

Size:

| | original | final |
|---|---|---|
| Game folder | 42.19 MB, 455 files | 41.26 MB, 351 files (-2%) |
| Game program without the adventure | 5.70 MB, 168 files | 4.77 MB, 64 files (-16%) |
| Android app, 64-bit phones (Flutter shows 97.0 and 96.7, because it counts 1 MB as 1,048,576) | 101.7 MB | 101.4 MB (-0.3%) |
| Web app | 122.2 MB | 121.3 MB (-0.8%) |

## 8. What still limits the speed

- **High and Ultra are limited by the graphics card.** High in the classroom needs 19 ms on the Intel UHD; 60 frames per second would need less than 16.
- With a slow processor, handing over draw calls is still the largest part.
- Opening the question panel costs one frame of 30 to 45 ms, in the original as well. It is the browser drawing Tamil text.

**These need your decision, because they could be visible. They were not done:**

| Idea | Gain (estimate) | Possible visible effect |
|---|---|---|
| Compressed textures on the graphics card (KTX2) | about 60 to 75% less texture memory | slight blur or blocks in faces, posters and slides |
| Smaller number format for the picture before the effects | 5 to 10% graphics card time on High | fine steps in the sky |

WebGPU is detected and shown in the overlay, but not used. The game's own shaders are written for WebGL 2; they would have to be translated and every picture checked again.

## 9. Not tested

- **Real Android phones (low, middle, high) and iPhones: pending.** No device was available. Frame rate, heat, battery and memory on phones are unknown.
- **Heat over a long time on a phone: pending.**
- Sound by ear. Checked was that every line starts, ends and is not cut off.
- The live database. Saving, rewards and Priority Pass were checked with the Flutter tests and a stand-in for the app.
- The gain from keeping program files between starts on phones is an estimate, not a measurement.

On a phone, the numbers can be read like this:

```
flutter run --profile --dart-define=GAME_PERF=true
adb logcat | grep MQPERF
```

## 10. Going back

The original is commit `7ccf62a`. A second copy with instructions (`RESTORE.md`) is in `C:\Users\sanja\dev\maatram_backup\2026-12-15_before_game_optimisation\`. Saved games work in both versions.

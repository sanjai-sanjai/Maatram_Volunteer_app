# Test and performance report (14 December 2026)

> The game was made faster on 16 December 2026 without changing the picture. The newer numbers and checks are in `PERFORMANCE_REPORT.md`; the speed and memory figures below describe the version before that.

## Passed
| Check | Result |
| --- | --- |
| Whole adventure, built version, desktop Chrome | finished in 237 s with dialogue skipped, no errors |
| Panels, joystick, phone call, portrait, wrong answers, Priority Pass replies (`check.mjs`) | 54 of 54, with a stand-in for the app |
| Interrupted, resumed, repeated, damaged downloads | passed |
| Mission rules and messages (`npm test`) | 16 of 16 |
| Migration 0005 on a local database | 44 of 44 |
| Android emulator, release build | starts, character choice, intro, controls shown |

Rerun after the last changes: `check.mjs` 54 of 54, full playthrough 236 s without problems, `flutter analyze` clean, `flutter test` 146 of 146, web and Android release builds succeed.

With voices (188 ElevenLabs files): full playthrough with every line heard to the end, 760 s, no problems (the slide presentation alone is about 190 s of speech). `tools/voicecheck.mjs` on the built game: Tamil text and English subtitles appear, voice files download (200) and play.

After the drone opening, tap-to-run, the glass sliding door, the camera on corrections and the sound start-up changes: `check.mjs` 54 of 54; full playthrough with voices and a wrong answer first at every question (`WRONG=1`), 793 s, no problems; pictures checked for the opening (no camera through the character), the door (closed, sliding open over bare wall) and every correction (camera glides to the team member, nobody in front); `voicecheck.mjs` on the built web app with normal autoplay rules and finger taps: sound running, music, voices and text; RUN: one tap makes the character run straight ahead (about 4 m/s, running animation; the joystick or a drag steers), a second tap stops; it also stops on reaching an objective or running into a wall; `flutter test` 146 of 146, analyzer clean.

## Not tested
- Back button on Android after its fix (it used to leave the game instead of pausing). The new APK installs, but the emulator overloads this computer and stops responding before the game opens.
- Sound inside the Android app on a real phone. Players reported silence there; the cause could not be reproduced on this computer. The game now retries the sound on every tap, shows "Tap to turn on sound" if it is still blocked, and the app writes the game's sound messages to the phone log (`adb logcat | grep Game`).
- Real phones, iPhone, sound by ear, the live database.

## Speed (laptop with Intel UHD graphics, 844x390 at 2x)
| Level | School yard | Classroom |
| --- | --- | --- |
| Low | 55 fps | 46 fps |
| Medium | 54 fps | 39 fps |
| High | 47 fps | 35 fps |
| Ultra | 28 fps | 26 fps |

Start 8 to 11 s. Game files 33 MB with voices. JavaScript memory 165 to 314 MB. Android APK (arm64) 79 MB.

## Known limits
- The voices are ElevenLabs' ready-made English voices speaking Tamil, so they have a foreign accent. Nobody has listened to all of them yet.
- Free-plan ElevenLabs audio may not be used commercially and needs a credit to ElevenLabs.
- Slide wording has not been compared with the official website.

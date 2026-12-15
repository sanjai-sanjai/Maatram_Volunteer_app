# Feature checklist

Legend: [ ] pending · [~] in progress · [x] migrated and verified (analyze plus a render or interaction check)

## Foundation
- [x] Flutter project, packages, Android config (camera, location and mic permissions)
- [x] Assets copied (public + src), fonts bundled
- [x] Tokens/theme, vw() helper, mq shared widgets
- [x] Mock data JSON + Dart loaders + ported business functions + unit tests
- [x] MaatramState / SessionStore / go_router with all 38 paths

## Volunteer app
- [x] Splash video → welcome (tap / end / 10.5 s fallback)
- [x] Welcome role picker + ☰ shortcut + Other Volunteer
- [x] Login QR scanner (scans until a code belongs to a student, says what it sees, flash toggle, scan from a photo, typed ID)
- [x] One-time code emailed to the address on file after the scan; typed email as the fallback
- [x] Verification timeline animation → verified
- [x] Verified profile card → dashboard (arms entrance + blast)
- [x] Register basic (photo, fields, validation)
- [x] Register volunteer (chips, segments, upload, textarea counter, voice note)
- [x] Register submitted
- [x] Dashboard (+ entrance video, blast popup)
- [x] Bottom navigation
- [x] Opportunities list / explore (categories, search, Fair Turn chips)
- [x] Opportunity details + registration modal + Fair Turn panel
- [x] Opportunity guide + PDF
- [x] Communities list / community detail
- [x] Community chat + attendance + geotag proof + walkie-talkie + Action Centre + funding + thank note + assigned students + student verification
- [x] Impact Arena
- [x] Profile + Trust Ladder
- [x] Fund request + success

## Admin
- [x] Admin dashboard + bottom nav
- [x] Manage section
- [x] Create opportunity wizard (details / guide / review / published)
- [x] PULSE (index / targeting / success)
- [x] Reports + PDF export
- [x] Volunteers list / review / profile + Excel export
- [x] Communities list / community dashboard (event mgmt, attendance review, proof verification, requested funds, feedback, thank note, chat, plus modal)

- [x] Priority Pass requests (call, email, contacted, closed)

## Volunteer Adventures (3D)
- [x] Dashboard section with six cards; School Visit playable, five "Coming Soon"
- [x] School Visit from menu to completion, save and continue, Priority Pass
- [x] Spoken Tamil dialogue (ElevenLabs, free plan) with Tamil and English subtitles
- [ ] Native Tamil voices and a commercial voice licence (needs a paid ElevenLabs plan)
- [x] Voice-over booklets for real voices (Maatram team, volunteer, other characters) and `tools/recordings.mjs` to place the recordings
- [ ] Real recordings received and placed (188 lines)
- [ ] Slide wording confirmed by Maatram
- [ ] Played on real Android phones and an iPhone

## Validation
- [x] dart format · flutter analyze clean · flutter test (58 passing) · flutter build apk --debug · emulator journey (Pixel_7)

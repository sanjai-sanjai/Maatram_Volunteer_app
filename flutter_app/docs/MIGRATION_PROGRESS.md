# Migration progress log

Toolchain: Flutter 3.50.3 / Dart 3.14 at `C:\Users\sanja\dev\flutter`, Temurin JDK 21 at `C:\Users\sanja\dev\jdk-21*`, Android SDK `%LOCALAPPDATA%\Android\Sdk`, AVDs `Pixel_7` and `Medium_Phone_API_36.1`.

Mock data now lives only in `assets/data/*.json`; edit those files directly. (They were first exported from the React source by a script that was removed with it.)

## Log
- 2026-12-12: Audited the React project and wrote the docs. Exported mock data to JSON. Downloaded the SDKs.
- 2026-12-12: Ported all volunteer-side screens (onboarding, registration, dashboard, opportunities, communities, chat + Action Centre, impact, profile, fund request).
- 2026-12-12: Ported the whole admin side: dashboard, manage, Create Opportunity wizard (details/guide/review/published), PULSE (index/targeting/success), Reports (+ 8-page PDF), Volunteers (list/review/profile + XLSX), Communities (list, dashboard, chat, event management, attendance CSV, proof verification, requested funds, feedback, thank note, FAB forms, walkie-talkie).
- 2026-12-12: All 35 React file routes are registered (TanStack `_` non-nested names map to the same URLs). `flutter analyze`: no issues. `flutter test`: 57 passing (rules mirrored from `src/test/*`, admin community store, XLSX rows matched against the React generator, PDF page counts, a render smoke test for every route with the real fonts).
- Fixed during smoke testing: `MqScreen` intrinsic-size crash (SliverFillRemaining around LayoutBuilder content), welcome chevron `OverflowBox` with unbounded height, reports alumni pill overflow, 11 `Semantics(scopesRoute)` without `explicitChildNodes`.

- 2026-12-12: Full React-vs-Flutter audit (routes, every component, every user-visible string). Only real gap: the root `errorComponent` ("This page didn't load" + Try again / Go home) — ported as `AppErrorView` via `ErrorWidget.builder`, with a test. Confirmed React-only dead code (not ported): dashboard "Confirm Contribution" sheet (never opened), chat "proof" media panel (never set), assigned-students checklist modal (`openDetailsModal` never called), manage sections volunteers/communities/reports (React redirects them). SEO <title>/meta and console messages have no native equivalent.

- 2026-12-12: Full parity audit: every user-visible string in all 50 React source files was checked against the Flutter code and data. Remaining hits were page titles/SEO meta (web only), SVG path data, console messages, and React dead code (dashboard "Confirm Contribution" sheet, chat "proof" media panel, assigned-students checklist modal — none of them reachable in React). One real gap was found and ported: the root `errorComponent` ("This page didn't load" with Try again / Go home), now `AppErrorView` installed as `ErrorWidget.builder`. Tests: 58 passing.

## Behaviour notes (identical to React unless stated)
- Simulated in React and kept simulated: voice dictation + "AI generate" in the event wizard, the location shortcut, PULSE delivery progress, volunteer voice-note playback (mock records have no audio file), thank-note dispatch, walkie push-to-talk (no network audio channel exists in the source).
- Made functional where React only showed a toast: volunteer ID "View Document" opens a document preview; profile "More options" opens a real action sheet; "Edit Details" edits session data with validation; Reports avatar opens the admin dashboard; admin media share can pick a real gallery photo.
- Exports write real files through the OS save/share sheet: report PDF, volunteer XLSX, attendance CSV, guide PDF, certificate PNG.

- 2026-12-12: `flutter build apk --debug` succeeded (`build/app/outputs/flutter-apk/app-debug.apk`). Emulator journey on Pixel_7 (Android 16): splash → welcome → QR login → verification → verified → dashboard (entrance video + blast popup) → Explore / Community / Impact / Profile; admin dashboard → Events, Communities, Volunteers, Reports → community chat → event management and its sub-views. No runtime exceptions or overflow errors in logcat.
- Fixed during the emulator pass: coordinator polls in the admin chat rendered as empty bubbles (React only renders `text` for incoming messages); incoming polls now show the votable poll card.

- 2026-12-13: Side-by-side audit against the running React app: 36 screens and 54 popups/inner screens compared by screenshot, 689 button paths replayed in both apps. Fixed: empty admin progress bars, extra letter spacing, grey cards, squashed Cancel buttons, dropdowns pushing the page, collapsed margins, missing entrance/press animations, buttons not operable by screen readers, dead Volunteers tab inside its sub-pages.
- 2026-12-13: Added iOS and web. Web: every route tested in Chrome. iOS: project, permissions and icons configured; not yet built (needs a Mac).
- 2026-12-13: Removed the React project; the repo is Flutter only.

## Open items / blockers
- iPhone build/test needs a Mac with Xcode and an Apple developer account.
- Play Store release needs the owner's signing key.

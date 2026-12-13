# Maatram Volunteer Quest — Flutter app

Android, iOS and web app. It was ported from an earlier React version (removed
on 2026-12-13); file comments such as "Port of `src/…`" refer to that version,
which is still in the git history.

## Run

```sh
flutter pub get
flutter run                # on a connected device / emulator
flutter run -d chrome      # web
flutter test               # rules, exports, every route, visual regressions
flutter analyze
flutter build apk --debug
flutter build web --release   # static site in build/web (vercel.json included)
```

Requires Flutter 3.50+ (Dart 3.14). Imports use `package:material_ui` (the
`flutter/material.dart` library is deprecated in 3.50).

## Structure

- `lib/core/data` — mock data loader (`assets/data/*.json`); the app has no backend.
- `lib/core/state` — session-only stores (`MaatramState`, `SessionStore`,
  `AdminState`, `AdminCommunityState`).
- `lib/core/services` — real file outputs: event guide PDF, report PDF,
  volunteer XLSX.
- `lib/features/*` — one folder per feature; `features/admin/community` holds
  the admin community operations screens.
- `lib/core/platform` — captured photos/audio on phones and in the browser.
- `lib/shared` — design-system widgets, Lucide icons, camera/voice/geotag capture.

See `docs/` for the analysis, the React→Flutter mapping, the app flow, the
feature checklist and the migration log.

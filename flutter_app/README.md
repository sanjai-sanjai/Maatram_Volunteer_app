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
flutter build web --release --no-web-resources-cdn   # static site in build/web (vercel.json included)
```

Requires Flutter 3.50+ (Dart 3.14). Imports use `package:material_ui` (the
`flutter/material.dart` library is deprecated in 3.50).

## Structure

- `lib/core/backend` — Supabase: accounts and login codes (`auth_store`), all other
  real data (`live`), community chat and Action Centre (`community_feed`).
- `lib/core/data` — the data the screens read: real when signed in, the bundled
  demo (`assets/data/*.json`) when signed out.
- `lib/features/account` — sign-in, account status and admin review of sign-ups.
- `lib/core/state` — screen state (`MaatramState`, `SessionStore`,
  `AdminState`, `AdminCommunityState`).
- `lib/core/services` — real file outputs: event guide PDF, report PDF,
  volunteer XLSX.
- `lib/features/*` — one folder per feature; `features/admin/community` holds
  the admin community operations screens.
- `lib/core/platform` — captured photos/audio and QR reading on phones and in the
  browser.
- `web/scanner` — the browser's QR reader: zxing-wasm, plus a worker that enlarges
  and sharpens the picture for small or blurry codes. Phones use the system's reader.
- `lib/shared` — design-system widgets, Lucide icons, camera/voice/geotag capture.

See `docs/` for the analysis, the React→Flutter mapping, the app flow, the
feature checklist and the migration log.

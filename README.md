# Maatram Volunteer Quest

Volunteer engagement and field-operations app for the **Maatram Foundation**,
built with **Flutter** for Android, iOS and the web.

- **Volunteers:** QR login, dashboard, opportunities and registration,
  communities and chat, GPS attendance, geotagged proofs, fund requests,
  Impact Arena, profile with Trust Ladder and certificates.
- **Admins:** create opportunities, PULSE broadcasts, reports (PDF), volunteer
  verification (Excel export), community operations (attendance, proofs, funds,
  feedback, thank-you notes).

The app uses bundled sample data and has no backend.

## Run it

```sh
cd flutter_app
flutter pub get
flutter run              # connected phone / emulator
flutter run -d chrome    # web
flutter test
```

## Build it

| Platform | Command | Output |
|---|---|---|
| Android | `flutter build apk` | `build/app/outputs/flutter-apk/` |
| Web | `flutter build web --release` | `build/web/` (static files, any host) |
| iPhone | `flutter build ipa` (needs a Mac with Xcode and an Apple developer account) | `build/ios/ipa/` |

More detail: [flutter_app/README.md](flutter_app/README.md) and `flutter_app/docs/`.

# Maatram Volunteer Quest

Volunteer engagement and field-operations app for the **Maatram Foundation**,
built with **Flutter** for Android, iOS and the web.

- **Volunteers:** QR login, dashboard, opportunities and registration,
  communities and chat, GPS attendance, geotagged proofs, fund requests,
  Impact Arena, profile with Trust Ladder and certificates.
- **Volunteer Adventures:** 3D learning games on the dashboard. *School Visit* can be
  played; five more are announced. Afterwards volunteers can register interest
  (Priority Pass).
- **Admins:** create opportunities, PULSE broadcasts, reports (PDF), volunteer
  verification (Excel export), community operations (attendance, proofs, funds,
  feedback, thank-you notes).

Signed-in users work with real data in Supabase. Signed out, the app is a demo on
bundled sample data.

## Set up Supabase (once)

1. SQL Editor: run `supabase/migrations/0001_schema.sql`, then `0002_data.sql`,
   then `0004_login_code.sql`. The last one emails the login code by itself after a
   scan, and must answer `READY`. Run it again whenever you re-run `0001`. (For
   another project, change the address and publishable key at its top first.)
2. Authentication → Emails → SMTP: add your own mail sender. The built-in one is
   rate limited and normally only reaches members of the project.
3. Authentication → Emails → Templates: put `{{ .Token }}` in *Magic Link*,
   *Confirm signup* and *Change Email Address*, so people receive a code.
   Keep the code length at 6 to 8 digits.
4. Sign up in the app with your own email, then make yourself an admin:
   `update public.profiles set role = 'admin' where email = 'YOUR_EMAIL';`

5. Optional, for presentations: run `0003_demo_data.sql` to add fictional activity
   (events, chats, hours, proofs, funds). Run it again on the day to move the dates
   to today. Remove it before real use: `select private.remove_demo_data();`

6. For Volunteer Adventures: run `0005_adventures.sql`. It only adds tables and
   functions (saved games, achievements, Priority Pass). Until then the game can be
   played, but a Priority Pass request says that it is not switched on yet.
7. For real Maatram IDs (such as `MAA242508`): run `0006_volunteer_ids.sql`. A scanned ID that
   is not in `students` is then looked up in your `public.volunteers` table (by `maatram_id`) and
   copied into `students` once. Nothing in `volunteers` is changed or opened to the app.

### What the QR code on a card may contain

The ID (`MT4507`), only its number (`4507`), a link, JSON or several lines of text.
The app looks for the ID in it and asks the database whose it is, so the ID must
exist in `students.maatram_id`. If it doesn't, the scanner shows the text it read and
keeps scanning. The code is then emailed to `students.email_id`: at most one a minute
and five an hour per student, and eight wrong entries lock that ID for 15 minutes.

Student emails start empty. The app then asks for an email after the first scan and
saves it once the code is confirmed, so from the next scan on the code comes by
itself. This also means the first person to use an ID gets that record. Once real
emails are loaded, switch that off:
`update public.app_settings set value = 'false' where key = 'allow_first_email_claim';`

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
| Web | `flutter build web --release --no-web-resources-cdn` | `build/web/` (static files, any host) |
| iPhone | `flutter build ipa` (needs a Mac with Xcode and an Apple developer account) | `build/ios/ipa/` |

Vercel builds the web app on every push, using `vercel.json` in the repo root. It pins the Flutter version; raise it there when you upgrade Flutter.

More detail: [flutter_app/README.md](flutter_app/README.md) and `flutter_app/docs/`.
The 3D game: [flutter_app/game_engine/README.md](flutter_app/game_engine/README.md) (build, tests, adding a game)
and its `docs/` folder (licences, reference audit, test report).

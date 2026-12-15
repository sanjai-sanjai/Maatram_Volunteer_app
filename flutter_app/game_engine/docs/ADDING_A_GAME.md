# Adding the next adventure

The five other cards already exist in the app and the database as "Coming Soon". To make one playable:

1. **Pack.** Create `flutter_app/assets/game/packs/<id>/` with `campus.json` (places and walkable areas), models in `world/` and `people/`, `tex/`, `audio/`, and the texts. People, animations, sounds and materials of School Visit can be copied. Run `node tools/manifest.mjs`.
2. **Story.** Create `src/games/<name>/story.ts` with a class that extends `Game`. Give it `boot()`, `menu()` and one handler per step, like `SchoolVisit`. Movement, camera, followers, goals, dialogue, pause, settings, saving and sound come from `src/core`.
3. **Steps.** `src/core/quest.ts` holds the steps of School Visit. For a second game, move the list of steps and conditions into that game's folder and pass it to `Quest`. Keep the state names the same as in the database.
4. **Register the game** in `GAMES` in `src/main.ts`.
5. **App.** Set `live: true` for the entry in `lib/features/adventures/adventures.dart` and add the pack folders to `pubspec.yaml`. A test fails if a folder is missing.
6. **Database.** Write a new migration that sets `status = 'live'` and the `states` of that row in `adventure_games`. Saving, achievements and Priority Pass then work for it without new functions.
7. **Check.** Run every command in the table at the end of `README.md`, then `flutter analyze` and `flutter test`.

| id | Card |
| --- | --- |
| `school_visit` | School Visit (playable) |
| `physical_verification` | Physical Verification |
| `admission_interview` | Admission Panel Interview |
| `palm_plantation` | Palm Plantation |
| `mock_interview` | Mock Interview |
| `sangamam` | Sangamam |

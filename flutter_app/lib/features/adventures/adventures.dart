import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';

/// One 3D volunteering adventure on the dashboard.
///
/// To open another one: add its game to `game_engine/src/main.ts`, put its pack in
/// `assets/game/packs/<id>/`, set [live] here and `status = 'live'` for its row in
/// `adventure_games`. See `game_engine/docs/ADDING_A_GAME.md`.
class Adventure {
  const Adventure(this.id, this.title, this.tagline, {this.live = false});

  final String id, title, tagline;
  final bool live;

  String get image => 'assets/images/adventures/$id.webp';
}

const adventures = [
  Adventure('school_visit', 'School Visit', 'Inspire young minds.', live: true),
  Adventure(
    'physical_verification',
    'Physical Verification',
    'Understand real stories.',
  ),
  Adventure(
    'admission_interview',
    'Admission Panel Interview',
    'Recognize potential.',
  ),
  Adventure('palm_plantation', 'Palm Plantation', 'Grow a greener tomorrow.'),
  Adventure('mock_interview', 'Mock Interview', 'Build confidence.'),
  Adventure('sangamam', 'Sangamam', 'Celebrate together.'),
];

Adventure? adventureById(String? id) {
  for (final a in adventures) {
    if (a.id == id) return a;
  }
  return null;
}

/// The name above the character: the signed-in volunteer's own, never a sample one.
String get playerName {
  final name = Live.on ? (AuthStore.I.profile?.name ?? '') : '';
  return name.trim().isEmpty ? 'Volunteer' : name.trim();
}

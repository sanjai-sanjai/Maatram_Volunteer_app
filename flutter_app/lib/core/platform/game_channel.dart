import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/mock_data.dart' show Json;

/// Shows and logs how smoothly the game runs. For development only:
/// `flutter run --profile --dart-define=GAME_PERF=true`.
const gamePerf = !kReleaseMode && bool.fromEnvironment('GAME_PERF');

/// What the app and the game may say to each other.
class GameChannel {
  /// Set by the view once the game can listen.
  void Function(String text)? post;

  void send(String type, [Json data = const {}]) =>
      post?.call(jsonEncode({'to': 'maatram-game', 'type': type, ...data}));

  static const _known = {
    'ready', 'initialized', 'loading', 'character', 'checkpoint', 'paused', //
    'resumed', 'exit', 'restart', 'completed', 'pass', 'settings', 'error',
  };

  /// The message, or null if it is not one of ours.
  static Json? read(Object? text) {
    if (text is! String || text.length > 200000) return null;
    try {
      final m = jsonDecode(text);
      if (m is! Map || m['from'] != 'maatram-game') return null;
      if (!_known.contains(m['type'])) return null;
      return m.cast<String, dynamic>();
    } on FormatException {
      debugPrint('Ignored an unreadable message.');
      return null;
    }
  }
}

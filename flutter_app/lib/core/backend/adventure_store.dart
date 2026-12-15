import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/mock_data.dart';
import 'auth_store.dart';
import 'live.dart';

/// Saved games and Priority Pass requests of the 3D adventures.
///
/// Every checkpoint is kept on this device first and then sent to the database.
/// What could not be sent waits here and goes out when the app is online again.
/// The database decides which of two saved games is further, and who already has
/// a pass. Nothing here ever counts as volunteering hours.
class AdventureStore extends ChangeNotifier {
  AdventureStore();

  static AdventureStore I = AdventureStore();

  String? _account;
  Json _server = const {};
  Json _waiting = {}; // game id → {save, score, restart, pass}
  Future<void> _queue = Future.value();

  /// The last reason the database could not be reached, for the dashboard.
  String? error;

  Json _of(String part, String game) =>
      ((_server[part] as Map?)?[game] as Map?)?.cast<String, dynamic>() ??
      const {};

  Json pass(String game) => _of('passes', game);
  Json achievement(String game) => _of('achievements', game);
  bool passWaiting(String game) => (_waiting[game] as Map?)?['pass'] == true;
  bool completed(String game) =>
      _of('progress', game)['completed'] == true ||
      achievement(game).isNotEmpty;

  /// True when there is an unfinished game to go on with.
  bool started(String game) {
    final s = saved(game)?['state'];
    return s != null && s != 'NOT_STARTED';
  }

  /// The saved game to continue with. The game itself compares it with the
  /// copy on the device and takes the one that is further.
  Json? saved(String game) =>
      ((_waiting[game] as Map?)?['save'] ?? _of('progress', game)['save'])
          as Json?;

  String get _key => 'adventures.${AuthStore.I.user?.id}';

  /// Loads the account's games; sends what is still waiting.
  Future<void> load() async {
    final id = AuthStore.I.user?.id;
    if (!Live.on || id == null) {
      if (_account != null) {
        _account = null;
        _server = const {};
        _waiting = {};
        notifyListeners();
      }
      return;
    }
    if (_account != id) {
      _account = id;
      _server = const {};
      _waiting = {};
      final text = (await SharedPreferences.getInstance()).getString(_key);
      if (text != null) {
        try {
          _waiting = (jsonDecode(text) as Map).cast<String, dynamic>();
        } on FormatException catch (e) {
          debugPrint('Waiting adventure data was unreadable: $e');
        }
      }
    }
    await sync();
  }

  /// Sends everything that is waiting, then reads the result.
  Future<void> sync() => _queue = _queue.then((_) => _sync());

  Future<void> _sync() async {
    final id = AuthStore.I.user?.id;
    if (!Live.on || id == null || id != _account) return;
    try {
      for (final game in _waiting.keys.toList()) {
        await _send(game);
        if (passWaiting(game)) await _sendPass(game);
      }
      _server = (await Live.I.call('my_adventures') as Map)
          .cast<String, dynamic>();
      error = null;
    } catch (e) {
      // Kept on the device; the next checkpoint or visit tries again.
      error = accountError(e);
      debugPrint('Adventures not synced: $e');
    }
    if (id == _account) notifyListeners();
  }

  Future<void> _keep() async => (await SharedPreferences.getInstance())
      .setString(_key, jsonEncode(_waiting));

  /// Keeps a checkpoint of [game]. [restart] replaces a further saved game.
  Future<void> save(
    String game,
    Json save, {
    int score = 0,
    bool restart = false,
  }) async {
    if (!Live.on || _account == null) return; // the demo keeps its own copy
    final w = (_waiting[game] as Map?)?.cast<String, dynamic>() ?? {};
    _waiting[game] = {
      ...w,
      'save': save,
      'score': score,
      'restart': restart || w['restart'] == true,
    };
    await _keep();
    await (_queue = _queue.then((_) async {
      try {
        await _send(game);
        error = null;
      } catch (e) {
        error = accountError(e);
        debugPrint('Checkpoint waits for the internet: $e');
      }
      notifyListeners();
    }));
  }

  Future<void> _send(String game) async {
    final w = (_waiting[game] as Map?)?.cast<String, dynamic>();
    if (w == null || w['save'] == null) return;
    final r = await Live.I.call('save_adventure', {
      'game_id': game,
      'save': w['save'],
      'score': w['score'] ?? 0,
      'restart': w['restart'] == true,
    });
    if (r is Map) {
      _server = {
        ..._server,
        'progress': {...?_server['progress'] as Map?, game: r},
      };
    }
    // A newer checkpoint may have arrived while this one was on its way.
    final now = (_waiting[game] as Map?)?.cast<String, dynamic>();
    if (now != null && identical(now['save'], w['save'])) {
      now
        ..remove('save')
        ..remove('score')
        ..remove('restart');
      now.isEmpty ? _waiting.remove(game) : _waiting[game] = now;
    } else if (now != null) {
      _waiting[game] = {...now}..remove('restart');
    }
    await _keep();
  }

  Future<Json> _sendPass(String game) async {
    final p =
        (await Live.I.call('request_priority_pass', {
                  'game_id': game,
                  'consent': true,
                })
                as Map)
            .cast<String, dynamic>();
    _server = {
      ..._server,
      'passes': {...?_server['passes'] as Map?, game: p},
    };
    final w = (_waiting[game] as Map?)?.cast<String, dynamic>();
    if (w != null) {
      w.remove('pass');
      w.isEmpty ? _waiting.remove(game) : _waiting[game] = w;
      await _keep();
    }
    return p;
  }

  /// Registers interest after the volunteer agreed. The answer says what really
  /// happened: stored in the database, waiting for the internet, or refused.
  Future<Json> requestPass(String game) async {
    if (!Live.on || _account == null) {
      return {
        'status': 'signin',
        'message': 'Please sign in to get your Priority Pass.',
      };
    }
    final result = Completer<Json>();
    _queue = _queue.then((_) async {
      try {
        await _send(game);
        final p = await _sendPass(game);
        result.complete(passMessage(p));
      } catch (e) {
        if (_offline(e)) {
          _waiting[game] = {...?_waiting[game] as Map?, 'pass': true};
          await _keep();
          result.complete({'status': 'pending'});
        } else {
          final missing =
              e is PostgrestException &&
              const {'PGRST202', 'PGRST205', '42P01'}.contains(e.code);
          result.complete({
            'status': 'error',
            'message': missing
                ? 'Priority Pass is not switched on yet. Please try again later.'
                : accountError(e),
          });
        }
      }
      notifyListeners();
    });
    return result.future;
  }

  /// A stored pass in the words of the game.
  static Json passMessage(Json p) => {
    'status': 'activated',
    'ref': p['ref'],
    'date': p['date'],
    'already': p['already'] == true,
  };

  static bool _offline(Object e) =>
      e is TimeoutException ||
      e is AuthRetryableFetchException ||
      '$e'.contains('SocketException') ||
      '$e'.contains('ClientException');
}

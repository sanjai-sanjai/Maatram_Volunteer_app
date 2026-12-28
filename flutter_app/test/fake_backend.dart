// A stand-in for Supabase that answers with recorded results of the real SQL
// functions (test/fixtures/live.json).
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maatram_volunteer_quest/core/backend/auth_store.dart';
import 'package:maatram_volunteer_quest/core/backend/live.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final liveFixture =
    jsonDecode(File('test/fixtures/live.json').readAsStringSync()) as Json;

/// Answers like Supabase, from the recorded data, and keeps every call.
class FakeBackend {
  FakeBackend(String who) : who = liveFixture[who] as Json;
  final Json who;
  final calls = <(String, Json)>[];
  final fail = <String, String>{};

  /// No internet: every call fails before it reaches the server.
  bool offline = false;

  Json get profile => who['profile'] as Json;
  late final client = SupabaseClient(
    'https://test.supabase.co',
    'key',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
  );

  Future<void> signIn() async {
    Live.I = Live(client);
    AuthStore.I = AuthStore(client);
    await AuthStore.I.signIn(profile['email'] as String, 'password');
  }

  Future<http.Response> _answer(http.Request q) async {
    http.Response send(Object? o, [int code = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(o)),
      code,
      request: q,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    if (offline) throw http.ClientException('No internet', q.url);
    final path = q.url.path;
    if (path.endsWith('/token')) {
      String part(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      return send({
        'access_token':
            '${part({'alg': 'HS256'})}.${part({'sub': profile['id'], 'exp': 4102444800})}.c2ln',
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': profile['id'],
          'aud': 'authenticated',
          'email': profile['email'],
          'created_at': '2026-12-13T00:00:00Z',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
        },
      });
    }
    if (path.endsWith('/profiles')) return send(profile);
    if (path.endsWith('/notifications')) {
      if (fail['notifications'] != null) {
        return send({'code': 'P0001', 'message': fail['notifications']}, 400);
      }
      final rows = who['notifications_rows'];
      if (rows != null) return send(rows);
      final snap = (who['rpc'] as Json?)?['my_snapshot'] as Json?;
      return send(snap?['notifications'] ?? const []);
    }
    if (path.contains('/rpc/')) {
      final fn = path.split('/').last;
      calls.add((fn, q.body.isEmpty ? {} : jsonDecode(q.body) as Json));
      if (fail[fn] != null) {
        return send({'code': 'P0001', 'message': fail[fn]}, 400);
      }
      if (fn == 'mark_notifications_read' && who['notifications_rows'] is List) {
        for (final row in who['notifications_rows'] as List) {
          if (row is Map) row['read'] = true;
        }
      }
      final rpc = who['rpc'] as Json;
      return rpc.containsKey(fn)
          ? send(rpc[fn])
          : http.Response('', 204, request: q);
    }
    return send({'signedURL': '/object/x?token=x'});
  }
}

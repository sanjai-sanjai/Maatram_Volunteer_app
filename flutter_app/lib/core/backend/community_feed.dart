import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/mock_data.dart';
import 'auth_store.dart';
import 'live.dart';

/// One community's chat, shared by the student and admin screens. New messages
/// arrive by themselves while the feed is open.
class CommunityFeed extends ChangeNotifier {
  CommunityFeed(this.id, {this.eventId}) {
    _channel = Live.I.watchCommunity(id, () {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 250), load);
    });
    load();
  }

  final String id;

  /// Set on the student side, to also load the Action Centre of this event.
  final String? eventId;

  List<Json> messages = const [];

  /// My attendance, proof, funds, issues, feedback and thank-you note.
  Json? desk;
  bool loaded = false;

  /// Why the last load failed, in plain words.
  String? error;

  late final RealtimeChannel _channel;
  Timer? _debounce;
  bool _closed = false;

  Future<void> load() async {
    try {
      final r = await Future.wait([
        Live.I.call('community_feed', {'community_id': id}),
        if (eventId != null)
          Live.I.call('action_centre', {'event_id': eventId}),
      ]);
      if (_closed) return;
      messages = jsonList(r.first);
      if (eventId != null) desk = r.last as Json;
      loaded = true;
      error = null;
    } catch (e) {
      if (_closed) return;
      error = accountError(e);
    }
    notifyListeners();
  }

  Future<void> send(
    String type, {
    String text = '',
    Json payload = const {},
  }) async {
    await Live.I.call('send_message', {
      'community_id': id,
      'type': type,
      'text': text,
      'payload': payload,
    });
    await load();
  }

  /// Uploads the file first, then posts it. [type] is media, voice or file.
  Future<void> sendFile(
    String type,
    String name,
    Uint8List bytes, {
    String text = '',
    Json extra = const {},
  }) async {
    if (bytes.length > 25 * 1024 * 1024) {
      throw const FormatException('Files can be up to 25 MB.');
    }
    final path = await Live.I.upload('community', name, bytes);
    await send(
      type,
      text: text,
      payload: {...extra, 'path': path, 'name': name, 'size': bytes.length},
    );
  }

  Future<void> vote(String messageId, String optionId) async {
    await Live.I.call('vote_poll', {
      'message_id': int.parse(messageId),
      'option_id': optionId,
    });
    await load();
  }

  @override
  void dispose() {
    _closed = true;
    _debounce?.cancel();
    Live.I.unwatch(_channel);
    super.dispose();
  }
}

/// Bytes of something just captured: a temp file, or a `blob:` URL on the web.
Future<Uint8List> readCaptured(String path) => XFile(path).readAsBytes();

String fileSize(num bytes) => bytes >= 1024 * 1024
    ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

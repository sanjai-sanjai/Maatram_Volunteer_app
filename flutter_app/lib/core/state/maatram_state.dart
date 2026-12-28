import 'package:flutter/foundation.dart';

import '../backend/live.dart';
import '../data/mock_data.dart';

/// Equivalent of the browser `sessionStorage` keys used by the React app.
/// Session-only (not persisted), exactly like the original.
class SessionStore extends ChangeNotifier {
  final Map<String, String> _values = {};

  String? get(String key) => _values[key];
  void set(String key, String value) {
    _values[key] = value;
    notifyListeners();
  }

  void remove(String key) {
    _values.remove(key);
    notifyListeners();
  }

  String get role => _values['maatram-role'] ?? 'student';

  /// "☰" shortcut used by Welcome and Login: jump straight to dashboard
  /// with the entrance animation and blast popup suppressed.
  void directToDashboard() {
    _values['maatram-role'] = 'student';
    _values['maatram-dashboard-entered'] = 'true';
    _values['maatram-blast-shown'] = 'true';
    _values.remove('maatram-blast-pending');
    notifyListeners();
  }

  /// Called by "Continue to Dashboard" on the verified screen.
  void armDashboardEntrance() {
    _values.remove('maatram-dashboard-entered');
    _values.remove('maatram-blast-shown');
    _values['maatram-blast-pending'] = 'true';
    notifyListeners();
  }
}

class VolunteerNotification {
  const VolunteerNotification({
    required this.id,
    required this.text,
    this.link,
    this.eventId,
    this.tier,
    this.read = false,
    this.time = '',
  });

  final String id;
  final String text;
  final String? link;
  final String? eventId;
  final int? tier;
  final bool read;
  final String time;

  VolunteerNotification copyWith({
    bool? read,
    String? eventId,
    int? tier,
    String? time,
  }) => VolunteerNotification(
    id: id,
    text: text,
    link: link,
    eventId: eventId ?? this.eventId,
    tier: tier ?? this.tier,
    read: read ?? this.read,
    time: time ?? this.time,
  );

  static String? eventIdFromLink(String? link) {
    if (link == null || link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    final segs = uri?.pathSegments ?? const <String>[];
    final idx = segs.indexOf('opportunities');
    if (idx != -1 && idx + 1 < segs.length && segs[idx + 1].isNotEmpty) {
      return segs[idx + 1];
    }
    return null;
  }

  static VolunteerNotification? fromJson(Json row) {
    final id = row['id']?.toString().trim() ?? '';
    final text = row['text']?.toString() ?? '';
    if (id.isEmpty || text.isEmpty) return null;
    final link = row['link']?.toString();
    final rawEventId = row['event_id']?.toString().trim();
    final eventId = (rawEventId != null && rawEventId.isNotEmpty)
        ? rawEventId
        : eventIdFromLink(link);
    final tier = (row['tier'] as num?)?.toInt();
    final time =
        row['time']?.toString() ?? row['created_at']?.toString() ?? '';
    return VolunteerNotification(
      id: id,
      text: text,
      link: (link != null && link.isNotEmpty) ? link : null,
      eventId: eventId,
      tier: tier,
      read: row['read'] == true,
      time: time,
    );
  }
}

enum MessageKind { text, poll, proof, file, voice, image }

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.text,
    this.kind = MessageKind.text,
    this.photoPath,
    this.audioPath,
    this.audioDuration,
  });

  final int id;
  final String text;
  final MessageKind kind;
  final String? photoPath;
  final String? audioPath;
  final String? audioDuration;
}

/// The volunteer's own activity. Signed in, it mirrors the database and every
/// action is a database call that may throw (show it with `accountError`).
/// Signed out it is a session-only demo on the sample data.
class MaatramState extends ChangeNotifier {
  MaatramState() {
    Live.I.addListener(_sync);
    _sync();
  }

  final Live _live = Live.I;

  final List<String> joined = [];
  final Set<String> attendedEvents = {};
  final List<ChatMessage> messages = [];
  FundRequestDraft? fundRequest;

  /// Reference number of the last fund request, e.g. FND-1001.
  String? fundReference;

  /// RESERVE waitlist + Fair Turn credits.
  final List<String> waitlisted = [];
  final Map<String, int> freedSlots = {};
  int credits = 0;
  final List<String> promoted = [];

  /// Volunteer notifications (deduplicated by notification ID).
  final List<VolunteerNotification> notifications = [];
  bool notificationsLoading = false;
  String? notificationsError;
  bool _hasLoadedNotifications = false;
  final Set<String> _demoReadNotificationIds = {};

  static List<VolunteerNotification> _dedupeNotifications(
    Iterable<VolunteerNotification> items,
  ) {
    final seen = <String>{};
    final out = <VolunteerNotification>[];
    for (final item in items) {
      if (seen.add(item.id)) out.add(item);
    }
    return out;
  }

  void _sync() {
    joined.clear();
    waitlisted.clear();
    promoted.clear();
    attendedEvents.clear();
    freedSlots.clear();
    final prevById = {for (final n in notifications) n.id: n};
    if (Live.on) {
      for (final MapEntry(:key, :value)
          in (_live.snapshot['registrations'] as Json).entries) {
        (value['status'] == 'confirmed' ? joined : waitlisted).add(key);
        if (value['promoted'] == true) promoted.add(key);
      }
      attendedEvents.addAll((_live.snapshot['attended'] as List).cast());
      if (_hasLoadedNotifications) {
        loadNotifications(silent: true);
      } else {
        notifications.clear();
        final snapNotes = <VolunteerNotification>[];
        for (final row in jsonList(_live.snapshot['notifications'])) {
          final parsed = VolunteerNotification.fromJson(row);
          if (parsed == null) continue;
          final prev = prevById[parsed.id];
          snapNotes.add(
            prev == null
                ? parsed
                : parsed.copyWith(
                    eventId: parsed.eventId ?? prev.eventId,
                    tier: parsed.tier ?? prev.tier,
                    time: parsed.time.isNotEmpty ? parsed.time : prev.time,
                  ),
          );
        }
        notifications.addAll(_dedupeNotifications(snapNotes));
      }
    } else {
      _hasLoadedNotifications = false;
      notifications.clear();
      final demoNotes =
          (MockData.I.mock['mockNotifications'] as List?)?.cast<String>() ??
          const <String>[];
      for (var i = 0; i < demoNotes.length; i++) {
        final id = 'demo-$i';
        notifications.add(
          VolunteerNotification(
            id: id,
            text: demoNotes[i],
            read: _demoReadNotificationIds.contains(id),
            time: 'Demo',
          ),
        );
      }
    }
    credits = (MockData.I.fairTurn['myCredits'] as num).toInt();
    notifyListeners();
  }

  int get unreadNotificationCount =>
      notifications.where((n) => !n.read).length;

  /// Loads the authenticated volunteer's notifications from Supabase (RLS-scoped)
  /// while preserving `id`, `event_id`, `tier`, `read`, `time`, and `link`.
  Future<void> loadNotifications({bool silent = false}) async {
    if (!Live.on) {
      _sync();
      return;
    }
    if (!silent) {
      notificationsLoading = true;
      notificationsError = null;
      notifyListeners();
    }
    try {
      final rows = await _live.db
          .from('notifications')
          .select('id, text, link, read, created_at, event_id, tier')
          .order('id', ascending: false)
          .limit(50);
      final parsed = <VolunteerNotification>[];
      for (final row in (rows as List)) {
        if (row is Map) {
          final item = VolunteerNotification.fromJson(
            Map<String, dynamic>.from(row),
          );
          if (item != null) parsed.add(item);
        }
      }
      notifications
        ..clear()
        ..addAll(_dedupeNotifications(parsed));
      _hasLoadedNotifications = true;
      notificationsError = null;
    } catch (e) {
      notificationsError = e.toString();
    } finally {
      notificationsLoading = false;
      notifyListeners();
    }
  }

  Future<void> markAllNotificationsRead() async {
    if (unreadNotificationCount == 0) return;
    if (!Live.on) {
      for (final n in notifications) {
        _demoReadNotificationIds.add(n.id);
      }
      _sync();
      return;
    }
    await _live.change('mark_notifications_read');
    for (var i = 0; i < notifications.length; i++) {
      notifications[i] = notifications[i].copyWith(read: true);
    }
    notifyListeners();
  }

  bool attended(String eventId) => attendedEvents.contains(eventId);

  Future<void> register(String id) async {
    if (Live.on) return _live.change('register_event', {'event_id': id});
    if (!joined.contains(id)) joined.add(id);
    notifyListeners();
  }

  Future<void> joinWaitlist(String id) async {
    if (Live.on) return _live.change('join_waitlist', {'event_id': id});
    if (!waitlisted.contains(id)) waitlisted.add(id);
    notifyListeners();
  }

  /// Leaves an event or its reserve list. The slot goes to the next in line.
  Future<void> cancel(String id) async {
    if (Live.on) return _live.change('cancel_registration', {'event_id': id});
    joined.remove(id);
    waitlisted.remove(id);
    promoted.remove(id);
    freedSlots[id] = 0;
    notifyListeners();
  }

  /// Demo only: pretends someone cancelled, so the slot goes to whoever is
  /// first in the Fair Turn queue.
  void freeSlot(String id) {
    final ahead = queueAhead(id, credits);
    final freed = (freedSlots[id] ?? 0) + 1;
    freedSlots[id] = freed;
    if (freed > ahead) {
      waitlisted.remove(id);
      if (!joined.contains(id)) joined.add(id);
      promoted.add(id);
      credits = 0; // credits are spent once your turn comes
    }
    notifyListeners();
  }

  /// Checks in with the phone's position; the server measures the distance.
  Future<Json> markAttendance(
    String eventId, {
    double lat = 0,
    double lng = 0,
    double accuracy = 0,
  }) async {
    if (Live.on) {
      return await _live.change('mark_attendance', {
            'event_id': eventId,
            'lat': lat,
            'lng': lng,
            'accuracy': accuracy,
          })
          as Json;
    }
    attendedEvents.add(eventId);
    notifyListeners();
    return const {};
  }

  /// Demo only: lets the sample attendance be tried again.
  void resetAttendance() {
    if (Live.on) return;
    attendedEvents.clear();
    notifyListeners();
  }

  /// Demo chat, used when signed out.
  void send(
    String text, {
    MessageKind kind = MessageKind.text,
    String? photoPath,
    String? audioPath,
    String? audioDuration,
  }) {
    messages.add(
      ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch,
        text: text,
        kind: kind,
        photoPath: photoPath,
        audioPath: audioPath,
        audioDuration: audioDuration,
      ),
    );
    notifyListeners();
  }

  Future<void> submitFund(FundRequestDraft draft, {String? eventId}) async {
    if (Live.on) {
      final receipts = [
        for (final f in draft.files)
          await _live.upload('receipts', f, draft.bytes[f]!),
      ];
      fundReference =
          await _live.change('submit_fund_request', {
                'request': {
                  'eventId': ?eventId,
                  'title': draft.title,
                  'description': draft.description.trim(),
                  'amount': draft.amount.trim(),
                  'category': draft.category,
                  'payment': draft.payment,
                  'upi': draft.reference,
                  'bankAccount': draft.bankAccount,
                  'ifsc': draft.ifsc,
                  'receipts': receipts,
                },
              })
              as String;
    }
    fundRequest = draft;
    notifyListeners();
  }

  @override
  void dispose() {
    _live.removeListener(_sync);
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/mock_data.dart';
import 'auth_store.dart';

/// Live data for a signed-in, verified account.
///
/// One database call returns everything the screens need. It is put into
/// [MockData.I] in the shape the screens already read, so the same screens show
/// sample data when signed out and real data when signed in.
///
/// All changes go through database functions, which check the rules (capacity,
/// GPS distance, who may approve). The app only asks.
class Live extends ChangeNotifier {
  Live([this._db]);

  static Live I = Live();

  final SupabaseClient? _db;
  bool _on = false;

  /// True while [MockData.I] holds this account's real data.
  static bool get on => I._on;

  SupabaseClient get db =>
      _db ?? (throw const AuthException('Please sign in first.'));

  Json snapshot = const {};
  Json admin = const {};
  final List<RealtimeChannel> _channels = [];
  Timer? _debounce;
  bool _hadDisconnect = false;
  final Map<String, int> _eventCountVersions = {};
  final Map<String, ({int confirmed, int capacity, bool cancelled, int version})>
  _liveCounts = {};

  /// Loads everything. Throws if the server can't be reached.
  Future<void> load({required bool isAdmin}) async {
    final mine = await call('my_snapshot') as Json;
    final adm = isAdmin
        ? await call('admin_snapshot') as Json
        : const <String, dynamic>{};
    snapshot = mine;
    admin = adm;
    _on = true;
    MockData.I = liveData(MockData.sample, snapshot, admin);
    _reconcileCachedVersions();
    _listen();
    notifyListeners();
  }

  void _reconcileCachedVersions() {
    for (final op in MockData.I.additionalOpportunities) {
      final id = op['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final incomingVer = (op['countVersion'] as num?)?.toInt() ?? 1;
      final knownVer = _eventCountVersions[id] ?? 0;
      if (incomingVer >= knownVer) {
        _eventCountVersions[id] = incomingVer;
        _liveCounts[id] = (
          confirmed: (op['joined'] as num?)?.toInt() ?? 0,
          capacity: (op['capacity'] as num?)?.toInt() ?? 0,
          cancelled: op['status'] == 'Cancelled',
          version: incomingVer,
        );
      } else {
        final newer = _liveCounts[id];
        if (newer != null) {
          op['joined'] = newer.confirmed;
          op['registered'] = newer.confirmed;
          op['capacity'] = newer.capacity;
          op['needed'] = newer.capacity;
          op['countVersion'] = newer.version;
          if (newer.cancelled) op['status'] = 'Cancelled';
        }
      }
    }
  }

  /// Applies a version-guarded live count update from Realtime or background FCM.
  /// Returns true if the update was newer and applied.
  bool applyCountUpdate(
    String eventId, {
    required int confirmedCount,
    required int capacity,
    required bool cancelled,
    required int countVersion,
  }) {
    if (!_on || eventId.isEmpty) return false;
    final prev = _eventCountVersions[eventId] ?? 0;
    if (countVersion <= prev) return false;

    _eventCountVersions[eventId] = countVersion;
    _liveCounts[eventId] = (
      confirmed: confirmedCount,
      capacity: capacity,
      cancelled: cancelled,
      version: countVersion,
    );

    void patchList(List<Json> list) {
      if (cancelled && !AuthStore.I.isAdmin) {
        list.removeWhere((o) => o['id']?.toString() == eventId);
        return;
      }
      for (final op in list) {
        if (op['id']?.toString() != eventId) continue;
        op['joined'] = confirmedCount;
        op['registered'] = confirmedCount;
        op['capacity'] = capacity;
        op['needed'] = capacity;
        op['countVersion'] = countVersion;
        if (cancelled) op['status'] = 'Cancelled';
      }
    }

    patchList(MockData.I.additionalOpportunities);
    if (MockData.I.mock['mockOpportunities'] is List) {
      patchList((MockData.I.mock['mockOpportunities'] as List).cast<Json>());
    }
    if (admin['adminEvents'] is List) {
      patchList((admin['adminEvents'] as List).cast<Json>());
    }
    notifyListeners();
    return true;
  }

  Future<void> refresh() => load(isAdmin: AuthStore.I.isAdmin);

  /// Runs a database function, then reloads so every screen shows the result.
  Future<dynamic> change(String fn, [Json args = const {}]) async {
    final r = await call(fn, args);
    await refresh();
    return r;
  }

  Future<dynamic> call(String fn, [Json args = const {}]) async => _tidy(
    await db.rpc(fn, params: args).timeout(const Duration(seconds: 25)),
  );

  /// Back to the sample-data demo.
  void stop() {
    for (final c in _channels) {
      db.removeChannel(c);
    }
    _channels.clear();
    _debounce?.cancel();
    _hadDisconnect = false;
    _eventCountVersions.clear();
    _liveCounts.clear();
    if (!_on) return;
    _on = false;
    snapshot = const {};
    admin = const {};
    MockData.I = MockData.sample;
    notifyListeners();
  }

  /// New notifications (approvals, freed slots, broadcasts) appear by themselves.
  void _listen() {
    final id = AuthStore.I.user?.id;
    if (_channels.isNotEmpty || id == null) return;
    _channels.add(
      db
          .channel('notifications-$id')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: id,
            ),
            callback: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 600), () async {
                try {
                  await refresh();
                } catch (e) {
                  // The next action or screen refresh reports a real problem.
                  debugPrint('Background refresh failed: $e');
                }
              });
            },
          )
          .subscribe((status, _) {
            if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut ||
                status == RealtimeSubscribeStatus.closed) {
              _hadDisconnect = true;
            } else if (status == RealtimeSubscribeStatus.subscribed &&
                _hadDisconnect) {
              _hadDisconnect = false;
              refresh().catchError(
                (Object e) => debugPrint('Reconnect refresh failed: $e'),
              );
            }
          }),
    );
    _channels.add(
      db
          .channel('event-counts-$id')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'event_registration_counts',
            callback: (payload) {
              final rec = payload.newRecord;
              if (rec.isEmpty) return;
              final eid = rec['event_id']?.toString() ?? '';
              final confirmed = (rec['confirmed_count'] as num?)?.toInt();
              final cap = (rec['capacity'] as num?)?.toInt();
              final ver = (rec['count_version'] as num?)?.toInt();
              if (eid.isEmpty ||
                  confirmed == null ||
                  cap == null ||
                  ver == null) {
                return;
              }
              applyCountUpdate(
                eid,
                confirmedCount: confirmed,
                capacity: cap,
                cancelled: rec['cancelled'] == true,
                countVersion: ver,
              );
            },
          )
          .subscribe(),
    );
  }

  /// Calls [onChange] whenever someone posts in this community.
  RealtimeChannel watchCommunity(String id, void Function() onChange) => db
      .channel('community-$id-${DateTime.now().microsecondsSinceEpoch}')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'community_id',
          value: id,
        ),
        callback: (_) => onChange(),
      )
      .subscribe();

  void unwatch(RealtimeChannel channel) => db.removeChannel(channel);

  // ---------------------------------------------------------------- files

  /// Uploads a file to this account's folder and returns its stored path.
  Future<String> upload(String bucket, String name, Uint8List bytes) async {
    if (bytes.isEmpty) throw const FormatException('That file is empty.');
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path =
        '${AuthStore.I.user!.id}/${DateTime.now().microsecondsSinceEpoch}_$safe';
    await db.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: _mime(safe)),
        );
    return path;
  }

  final _urls = <String, (DateTime, Future<String>)>{};

  /// A temporary link to a private file, reused while it is still valid.
  Future<String> fileUrl(String bucket, String path) {
    final key = '$bucket/$path';
    final hit = _urls[key];
    if (hit != null && hit.$1.isAfter(DateTime.now())) return hit.$2;
    final url = db.storage.from(bucket).createSignedUrl(path, 3600);
    _urls[key] = (DateTime.now().add(const Duration(minutes: 50)), url);
    url.then<void>(
      (_) {},
      onError: (Object _) {
        _urls.remove(key); // ask again next time
      },
    );
    return url;
  }

  String publicUrl(String bucket, String path) =>
      db.storage.from(bucket).getPublicUrl(path);

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

String _mime(String name) =>
    const {
      'png': 'image/png',
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'pdf': 'application/pdf',
      'm4a': 'audio/mp4',
      'webm': 'audio/webm',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'doc': 'application/msword',
      'docx':
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    }[name.split('.').last.toLowerCase()] ??
    'application/octet-stream';

/// Whole numbers arrive as 53.0; the screens expect 53.
dynamic _tidy(dynamic v) => switch (v) {
  double d when d == d.roundToDouble() && d.abs() < 1e15 => d.toInt(),
  Map m => <String, dynamic>{
    for (final e in m.entries) e.key as String: _tidy(e.value),
  },
  List l => l.map(_tidy).toList(),
  _ => v,
};

/// Shown when an event was removed or the link is wrong.
const missingOpportunity = <String, dynamic>{
  'id': '',
  'name': 'Opportunity not available',
  'category': '',
  'location': '—',
  'date': '—',
  'time': '—',
  'joined': 0,
  'capacity': 0,
  'photo': 'planting',
  'image': '/assets/dashboard/palm-seeds-opportunity.jpg',
  'trending': false,
  'description': 'It may have ended or been cancelled.',
  'status': 'Closed',
};

/// The five guide sections, from an event's stored guide.
List<Json> guideOf(Json op) {
  final g = op['guide'];
  if (g is! Map || g.isEmpty) return MockData.sample.eventGuide;
  String t(String k) => '${g[k] ?? ''}'
      .replaceAll(RegExp(r'^[•\s]+', multiLine: true), '')
      .trim();
  String or(String s, String other) => s.isEmpty ? other : s;
  return [
    {'title': 'Purpose', 'text': or(t('purpose'), '${op['description']}')},
    {
      'title': 'Responsibilities',
      'text': or(t('responsibilities'), 'Shared at the event briefing.'),
    },
    {
      'title': 'Preparation Requirements',
      'text': or(t('preparation'), 'Nothing special needed.'),
    },
    {
      'title': 'Schedule',
      'text': or(
        [
          for (final s in jsonList(g['schedule']))
            '${s['time']} — ${s['label']}',
        ].join('\n'),
        '${op['time']}',
      ),
    },
    {
      'title': 'Contact Details',
      'text': [
        [
          t('contactName'),
          t('contactRole'),
        ].where((s) => s.isNotEmpty).join(' · '),
        t('phone'),
        t('email'),
      ].where((s) => s.isNotEmpty).join('\n'),
    },
  ];
}

/// "R. Sanjai" -> "Sanjai": skips initials.
String givenName(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  return words.firstWhere(
    (w) => w.replaceAll('.', '').length > 2,
    orElse: () => name.trim(),
  );
}

/// Events still to come (soonest first), then finished ones (latest first).
/// [items] arrive in date order.
List<Json> _currentFirst(List<Json> items, Json Function(Json) event) {
  bool done(Json x) => event(x)['status'] == 'Completed';
  return [
    ...items.where((x) => !done(x)),
    ...items.where(done).toList().reversed,
  ];
}

/// Builds screen data from the database snapshots.
MockData liveData(MockData sample, Json s, Json adm) {
  final stats = s['stats'] as Json;
  final regs = s['registrations'] as Json;
  final ops = [
    for (final op in _currentFirst(jsonList(s['opportunities']), (o) => o))
      {
        ...op,
        'photo': op['image'],
        'joined': (op['joined'] as num).toInt(),
      },
  ];
  final byId = {for (final o in ops) o['id']: o};
  final open = ops.where((o) => o['status'] == 'Upcoming').toList();
  final next = [
    ...ops.where(
      (o) =>
          o['status'] != 'Completed' && regs[o['id']]?['status'] == 'confirmed',
    ),
    ...open,
  ];
  final trust = s['trust'] as Json;
  final mock = <String, dynamic>{
    ...sample.mock,
    'mockStudent': {
      ...s['student'] as Json,
      'firstName': givenName('${(s['student'] as Json)['name']}'),
    },
    'mockDashboard': {
      ...stats,
      'opportunities': open.length,
      'newOpportunities': open.where((o) => !regs.containsKey(o['id'])).length,
    },
    'impactArena': s['impact'],
    'additionalOpportunities': ops,
    'mockOpportunities': open.isEmpty ? [missingOpportunity] : open,
    'mockActive': next.isEmpty
        ? {
            'name': 'No event yet',
            'date': '—',
            'location': 'Register for an opportunity',
            'status': 'Nothing scheduled',
            'id': '',
          }
        : {
            ...next.first,
            'status': regs[next.first['id']]?['status'] == 'confirmed'
                ? 'Community Active'
                : 'Open for registration',
          },
    'additionalCommunities': [
      for (final c in _currentFirst(
        jsonList(s['communities']),
        (c) => byId[c['eventId']] ?? const {},
      ))
        {...c, 'photo': c['image']},
    ],
    'fairTurn': s['fairTurn'],
    'myTrust': trust,
    'mockNotifications': [
      for (final n in jsonList(s['notifications'])) n['text'],
    ],
  };
  if (adm.isEmpty) {
    return MockData.of(
      mock,
      sample.admin,
      sample.community,
      sample.volunteers,
      sample.assigned,
    );
  }

  final events = jsonList(adm['adminEvents']);
  int count(String st) => events.where((e) => e['status'] == st).length;
  final cats = jsonList(adm['categories']);
  final total = cats.fold<num>(0, (t, c) => t + (c['hours'] as num));
  const colors = [
    '#FFC900',
    '#F5B900',
    '#FFDF7E',
    '#0B1B3D',
    '#7C8AA5',
    '#D99A00',
  ];
  final hours = (adm['monthlyHours'] as List).cast<num>();
  final months = (adm['months'] as List).cast<String>();
  final counts = adm['volunteerCounts'] as Json;
  const avatar = '/assets/dashboard/avatar-generic.png';
  final top = jsonList(adm['topContributors']);
  final alumni = jsonList(adm['topAlumni']);
  String grouped(num n) => n
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
  final adminMap = <String, dynamic>{
    ...sample.admin,
    'adminStats': adm['adminStats'],
    'pendingActions': adm['pendingActions'],
    'adminEvents': events,
    'broadcastCounts': {
      'All': events.length,
      for (final k in ['Ongoing', 'Upcoming', 'Completed']) k: count(k),
    },
    'months': months,
    'contributionSeries': [
      for (var i = months.length - 5; i < months.length; i++)
        {'label': months[i], 'value': hours[i]},
    ],
    'contributionMax': _niceMax(hours.skip(months.length - 5)),
    'monthlyContribution': [
      for (final (i, m) in months.indexed) {'label': m, 'value': hours[i]},
    ],
    'monthlyEvents': adm['monthlyEvents'],
    'monthlyFunded': adm['monthlyFunded'],
    'contributionCategories': [
      for (final (i, c) in cats.indexed)
        {
          'name': c['name'],
          'share': total == 0 ? 0 : ((c['hours'] as num) / total * 100).round(),
          'color': colors[i % colors.length],
        },
      if (cats.isEmpty)
        {'name': 'No completed events yet', 'share': 100, 'color': '#E5E7EB'},
    ],
    'reportMetrics': [
      {
        'icon': 'volunteers',
        'value': grouped(counts['all'] as num),
        'label': 'Total Volunteers',
        'delta':
            '+${(adm['adminStats'] as Json)['newVolunteersWeek']} this week',
      },
      {
        'icon': 'calendar',
        'value': '${(adm['adminStats'] as Json)['activeEvents']}',
        'label': 'Current Events',
        'delta': '+${(adm['adminStats'] as Json)['newEventsWeek']} this week',
      },
      {
        'icon': 'report',
        'value': '${adm['completedEvents']}',
        'label': 'Events Completed',
        'delta': '${(adm['monthlyEvents'] as List).last} this month',
      },
      {
        'icon': 'rupee',
        'value': '₹${grouped(adm['fundedTotal'] as num)}',
        'label': 'Funded Amount for Volunteers',
        'delta':
            '₹${grouped((adm['monthlyFunded'] as List).last as num)} this month',
      },
    ],
    'topContributors': [
      for (final t in top.take(3))
        {...t, 'meta': '${t['college']} • ${t['year']}', 'avatar': avatar},
    ],
    'topContributors30': top,
    'topAlumni': [
      for (final t in alumni.take(3))
        {...t, 'meta': '${t['college']}', 'avatar': avatar},
    ],
    'alumniBoard': alumni,
    'inactiveStudents': adm['inactive'],
    'collegeContribution': adm['colleges'],
  };
  return MockData.of(
    mock,
    adminMap,
    {
      'mockAdminCommunities': adm['communities'],
      'mockAttendanceRecords': <String, dynamic>{},
      'mockProofSubmissions': <String, dynamic>{},
      'mockFundingRequests': <String, dynamic>{},
      'mockFeedbackItems': <String, dynamic>{},
      'mockCommunityChatMessages': <String, dynamic>{},
    },
    {'volunteers': <Json>[], 'volunteerCounts': counts},
    sample.assigned,
  );
}

/// A round chart maximum that leaves room above the tallest bar.
int _niceMax(Iterable<num> values) {
  final m = values.fold<num>(0, (a, b) => b > a ? b : a);
  if (m <= 0) return 10;
  var step = 1;
  while (step * 10 < m * 1.1) {
    step *= 10;
  }
  return ((m * 1.1) / step).ceil() * step;
}

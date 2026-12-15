import 'package:flutter/foundation.dart';

import '../backend/auth_store.dart';
import '../backend/community_feed.dart' show readCaptured;
import '../backend/live.dart';
import '../data/mock_data.dart';
import '../services/event_details.dart';

/// Port of `AdminState.tsx` + the helpers in `src/data/admin-mock.ts`.
///
/// React keeps this in `sessionStorage`; here it lives for the app session in
/// a provider above the router, which gives the same "survives navigation,
/// gone on restart" behaviour.

class ScheduleItem {
  ScheduleItem(this.time, this.label);
  String time;
  String label;
  ScheduleItem copy() => ScheduleItem(time, label);
}

class EventDraft {
  EventDraft({
    required this.type,
    required this.name,
    required this.location,
    required this.volunteers,
    required this.rawDescription,
    required this.description,
    required this.tags,
    required this.image,
    required this.date,
    required this.time,
    required this.purpose,
    required this.responsibilities,
    required this.preparation,
    required this.schedule,
    required this.contactName,
    required this.contactRole,
    required this.phone,
    required this.email,
  });

  /// A signed-in admin starts from an empty form, with their own contact details.
  factory EventDraft.blank() {
    final me = (Live.I.admin['me'] as Json?) ?? const {};
    return EventDraft(
      type: 'School Visits',
      name: '',
      location: '',
      volunteers: 20,
      rawDescription: '',
      description: '',
      tags: [],
      image: null,
      date: '',
      time: '',
      purpose: '',
      responsibilities: '',
      preparation: '',
      schedule: [
        ScheduleItem('', 'Reporting & Briefing'),
        ScheduleItem('', 'Main Activity'),
        ScheduleItem('', 'Wrap-up'),
      ],
      contactName: '${me['name'] ?? ''}',
      contactRole: 'Event Coordinator',
      phone: '${me['phone'] ?? ''}',
      email: AuthStore.I.user?.email ?? '',
    );
  }

  factory EventDraft.defaults() {
    if (Live.on) return EventDraft.blank();
    final d = MockData.I.admin['defaultDraft'] as Json;
    return EventDraft(
      type: d['type'] as String,
      name: d['name'] as String,
      location: d['location'] as String,
      volunteers: (d['volunteers'] as num).toInt(),
      rawDescription: d['rawDescription'] as String,
      description: d['description'] as String,
      tags: List<String>.from(d['tags'] as List),
      image: d['image'] as String?,
      date: d['date'] as String,
      time: d['time'] as String,
      purpose: d['purpose'] as String,
      responsibilities: d['responsibilities'] as String,
      preparation: d['preparation'] as String,
      schedule: [
        for (final s in jsonList(d['schedule']))
          ScheduleItem(s['time'] as String, s['label'] as String),
      ],
      contactName: d['contactName'] as String,
      contactRole: d['contactRole'] as String,
      phone: d['phone'] as String,
      email: d['email'] as String,
    );
  }

  String type,
      name,
      location,
      rawDescription,
      description,
      date,
      time,
      purpose,
      responsibilities,
      preparation,
      contactName,
      contactRole,
      phone,
      email;
  int volunteers;
  List<String> tags;

  /// Web asset path (`/src/assets/...`) or a local file path for an uploaded image.
  String? image;
  List<ScheduleItem> schedule;
}

class AdminEvent {
  AdminEvent({
    required this.id,
    required this.name,
    required this.category,
    required this.status,
    required this.date,
    required this.location,
    required this.fullLocation,
    required this.time,
    required this.registered,
    required this.needed,
    required this.image,
    required this.tags,
    this.description = '',
  });

  factory AdminEvent.fromJson(Json j) => AdminEvent(
    id: j['id'] as String,
    name: j['name'] as String,
    category: j['category'] as String,
    status: j['status'] as String,
    date: j['date'] as String,
    location: j['location'] as String,
    fullLocation: j['fullLocation'] as String,
    time: j['time'] as String,
    registered: (j['registered'] as num).toInt(),
    needed: (j['needed'] as num).toInt(),
    image: j['image'] as String,
    tags: List<String>.from(j['tags'] as List),
    description: (j['description'] as String?) ?? '',
  );

  final String id,
      name,
      category,
      status,
      date,
      location,
      fullLocation,
      time,
      image,
      description;
  final int registered, needed;
  final List<String> tags;
}

class SentBroadcast {
  const SentBroadcast(this.eventId, this.tier, this.count, [this.delivered]);
  final String eventId;
  final int tier;

  /// Volunteers in the chosen tier.
  final int count;

  /// How many of them have signed in and so received it (real accounts only).
  final int? delivered;
}

/// Shown for a wrong link, or when there are no events yet.
final missingAdminEvent = AdminEvent(
  id: '',
  name: 'No event yet',
  category: '',
  status: 'Upcoming',
  date: '—',
  location: '—',
  fullLocation: '—',
  time: '—',
  registered: 0,
  needed: 0,
  image: '/assets/dashboard/palm-seeds-opportunity.jpg',
  tags: const [],
);

class AdminState extends ChangeNotifier {
  AdminState() {
    Live.I.addListener(_onLive);
  }

  final Live _source = Live.I;
  bool _live = Live.on;
  EventDraft draft = EventDraft.defaults();
  final List<AdminEvent> _created = [];
  AdminEvent? _published;
  String? _publishedId;
  final List<SentBroadcast> _sent = [];

  /// Signing in or out swaps between real and sample data.
  void _onLive() {
    if (Live.on != _live) {
      _live = Live.on;
      draft = EventDraft.defaults();
      _created.clear();
      _sent.clear();
      _published = null;
      _publishedId = null;
    }
    _audience.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _source.removeListener(_onLive);
    super.dispose();
  }

  List<AdminEvent> get events => [
    ..._created,
    for (final e in jsonList(MockData.I.admin['adminEvents']))
      AdminEvent.fromJson(e),
  ];

  /// The event published last in this session.
  AdminEvent? get published => _publishedId == null
      ? _published
      : events.where((e) => e.id == _publishedId).firstOrNull;

  List<SentBroadcast> get sent => _live
      ? [
          for (final b in jsonList(Live.I.admin['broadcasts']))
            SentBroadcast(
              b['eventId'] as String,
              (b['tier'] as num).toInt(),
              (b['matched'] as num).toInt(),
              (b['delivered'] as num).toInt(),
            ),
        ]
      : _sent;

  // --------------------------------------------------------------- audience

  final _audience = <String, Json>{};

  /// Who an announcement about this event would reach, worked out from the
  /// student list. Null until [loadAudience] finishes.
  Json? audienceOf(String eventId) =>
      _live ? _audience[eventId] : MockData.I.admin;

  Future<void> loadAudience(String eventId) async {
    if (!_live || _audience.containsKey(eventId)) return;
    _audience[eventId] =
        await Live.I.call('admin_audience', {'event_id': eventId}) as Json;
    notifyListeners();
  }

  /// Sends the announcement. Returns what actually happened.
  Future<SentBroadcast> broadcast(String eventId, int tier) async {
    if (!_live) {
      final s = SentBroadcast(
        eventId,
        tier,
        recipientsFor(audienceOf(eventId), tier),
      );
      _sent.add(s);
      notifyListeners();
      return s;
    }
    final r =
        await Live.I.change('admin_send_broadcast', {
              'event_id': eventId,
              'tier': tier,
            })
            as Json;
    return SentBroadcast(
      eventId,
      tier,
      (r['matched'] as num).toInt(),
      (r['delivered'] as num).toInt(),
    );
  }

  /// `update(patch)` — mutate the draft then notify.
  void update(void Function(EventDraft d) patch) {
    patch(draft);
    notifyListeners();
  }

  void resetDraft() {
    draft = EventDraft.defaults();
    notifyListeners();
  }

  /// Saves the event so volunteers can see it, with its picture and map position.
  Future<void> publish() async {
    final d = draft;
    if (!_live) {
      _publishSample(d);
      return;
    }
    final span = parseEventSpan(d.date, d.time);
    if (span == null) {
      throw const FormatException('Choose the event date, start and end time.');
    }
    final at = await locateEvent(d.location);
    var image = d.image!;
    if (!image.startsWith('https://') && !image.startsWith('/')) {
      final bytes = await readCaptured(image);
      final png = bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final path = await Live.I.upload(
        'events',
        png ? 'event.png' : 'event.jpg',
        bytes,
      );
      // Kept, so trying again doesn't upload it twice.
      image = d.image = Live.I.publicUrl('events', path);
    }
    final id =
        await Live.I.call('admin_publish_event', {
              'event': {
                'name': d.name.trim(),
                'category': d.type,
                'description': d.description.trim(),
                'location': d.location.trim(),
                'lat': at.$1,
                'lng': at.$2,
                'startsAt': span.$1.toIso8601String(),
                'endsAt': span.$2.toIso8601String(),
                'capacity': d.volunteers,
                'image': image,
                'tags': [for (final t in d.tags) t.toLowerCase()],
                'guide': {
                  'purpose': d.purpose.trim(),
                  'responsibilities': d.responsibilities.trim(),
                  'preparation': d.preparation.trim(),
                  'schedule': [
                    for (final s in d.schedule)
                      {'time': s.time.trim(), 'label': s.label.trim()},
                  ],
                  'contactName': d.contactName.trim(),
                  'contactRole': d.contactRole.trim(),
                  'phone': d.phone.trim(),
                  'email': d.email.trim(),
                },
              },
            })
            as String;
    // Published: start the next event from a clean form.
    _publishedId = id;
    draft = EventDraft.defaults();
    await Live.I.refresh();
  }

  void _publishSample(EventDraft d) {
    final ev = AdminEvent(
      id: '${d.name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-')}-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
      name: d.name,
      category: d.type,
      status: 'Live',
      date: d.date,
      location: d.location.replaceAll('Tamil Nadu', 'TN'),
      fullLocation: d.location,
      time: d.time,
      registered: 0,
      needed: d.volunteers,
      image: d.image ?? EventDraft.defaults().image!,
      tags: d.tags.map((t) => t.toLowerCase()).toList(),
      description: d.description,
    );
    _created.insert(0, ev);
    _published = ev;
    notifyListeners();
  }

  /// The event with this id, or the one most relevant now.
  AdminEvent eventById(String? id) {
    final all = events;
    return all.where((e) => e.id == id).firstOrNull ??
        (_live
            ? missingAdminEvent
            : all.firstWhere((e) => e.id == 'palm-seeds'));
  }

  /// The event for the dashboard card: running now, else the next one.
  AdminEvent get current =>
      events
          .where((e) => e.status == 'Ongoing' || e.status == 'Live')
          .firstOrNull ??
      events.where((e) => e.status == 'Upcoming').firstOrNull ??
      missingAdminEvent;
}

// ---------------------------------------------------------------- helpers

int totalMatches(Json? audience) => jsonList(
  audience?['audienceTiers'],
).fold<int>(0, (s, t) => s + (t['count'] as num).toInt());

int recipientsFor(Json? audience, int tier) {
  for (final t in jsonList(audience?['audienceTiers'])) {
    if (t['tier'] == tier) return (t['count'] as num).toInt();
  }
  return 0;
}

int fillPercent(num registered, num needed) =>
    needed > 0 ? (registered / needed * 100).round() : 0;

typedef FieldErrors = Map<String, String>;

FieldErrors validateDetails(EventDraft d) {
  final e = <String, String>{};
  if (d.type.isEmpty) e['type'] = 'Select an event type.';
  if (d.name.trim().length < 3) {
    e['name'] = 'Enter an event name (at least 3 characters).';
  }
  if (d.location.trim().isEmpty) e['location'] = 'Enter a location.';
  final span = parseEventSpan(d.date, d.time);
  if (parseEventDate(d.date) == null) {
    e['when'] = 'Choose the event date.';
  } else if (span == null) {
    e['when'] = 'Choose a start time and a later end time.';
  } else if (Live.on && !span.$1.isAfter(DateTime.now())) {
    e['when'] = 'Choose a start time in the future.';
  }
  if (d.volunteers < 1) {
    e['volunteers'] = 'Enter the number of volunteers needed (at least 1).';
  }
  if (d.description.trim().isEmpty) {
    e['description'] = 'Add or generate an event description.';
  }
  if (d.image == null || d.image!.isEmpty) {
    e['image'] = 'Upload an event image.';
  }
  return e;
}

FieldErrors validateGuide(EventDraft d) {
  final e = <String, String>{};
  if (d.purpose.trim().isEmpty) e['purpose'] = 'Describe the purpose.';
  if (d.responsibilities.trim().isEmpty) {
    e['responsibilities'] = 'List volunteer responsibilities.';
  }
  if (d.preparation.trim().isEmpty) {
    e['preparation'] = 'List preparation requirements.';
  }
  if (d.schedule.isEmpty ||
      d.schedule.any((s) => s.time.trim().isEmpty || s.label.trim().isEmpty)) {
    e['schedule'] = 'Complete every schedule row.';
  }
  if (d.contactName.trim().isEmpty) {
    e['contact'] = 'Enter a contact name.';
  } else if (!RegExp(r'^\+?[\d\s]{10,15}$').hasMatch(d.phone)) {
    e['contact'] = 'Enter a valid phone number.';
  } else if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(d.email)) {
    e['contact'] = 'Enter a valid email.';
  }
  return e;
}

/// Simulated "AI" rewrite — same deterministic rules as `simulateAiDescription`.
({String description, List<String> tags}) simulateAiDescription(
  String raw, {
  required String type,
  required String name,
  required String location,
}) {
  final text = raw.trim();
  final lower = '$text $name $type'.toLowerCase();
  final tags = <String>[];
  if (RegExp('plant|tree|seed|green|clean|beach|environment').hasMatch(lower)) {
    tags.add('Environment');
  }
  if (RegExp('school|student|college|mentor').hasMatch(lower)) {
    tags.add('Student Engagement');
  }
  if (RegExp('plant|seed|tree|green|sustain').hasMatch(lower)) {
    tags.add('Sustainability');
  }
  if (RegExp('book|teach|educat').hasMatch(lower)) tags.add('Education');
  if (tags.isEmpty) tags.addAll(['Community', 'Volunteering']);
  final core = text.isNotEmpty
      ? '${text[0].toUpperCase()}${text.substring(1).replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.\s]*$'), '')}.'
      : '$name in ${location.split(',').first}.';
  var description =
      '$core Volunteers will work together as a team, follow the event guide and make a lasting difference for the community.';
  if (description.length > 500) description = description.substring(0, 500);
  return (description: description, tags: tags.take(3).toList());
}

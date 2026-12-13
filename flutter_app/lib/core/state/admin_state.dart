import 'package:flutter/foundation.dart';

import '../data/mock_data.dart';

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

  factory EventDraft.defaults() {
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
  );

  final String id,
      name,
      category,
      status,
      date,
      location,
      fullLocation,
      time,
      image;
  final int registered, needed;
  final List<String> tags;
}

class SentBroadcast {
  const SentBroadcast(this.eventId, this.tier, this.count);
  final String eventId;
  final int tier;
  final int count;
}

class AdminState extends ChangeNotifier {
  EventDraft draft = EventDraft.defaults();
  final List<AdminEvent> _created = [];
  AdminEvent? published;
  final List<SentBroadcast> sent = [];

  late final List<AdminEvent> _base = [
    for (final e in jsonList(MockData.I.admin['adminEvents']))
      AdminEvent.fromJson(e),
  ];

  List<AdminEvent> get events => [..._created, ..._base];

  /// `update(patch)` — mutate the draft then notify.
  void update(void Function(EventDraft d) patch) {
    patch(draft);
    notifyListeners();
  }

  void resetDraft() {
    draft = EventDraft.defaults();
    notifyListeners();
  }

  void recordSent(SentBroadcast s) {
    sent.add(s);
    notifyListeners();
  }

  AdminEvent publish() {
    final d = draft;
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
    );
    _created.insert(0, ev);
    published = ev;
    notifyListeners();
    return ev;
  }

  /// `useAdminEvent(id)` — falls back to the palm-seeds event like React.
  AdminEvent eventById(String? id) {
    final all = events;
    return all.firstWhere(
      (e) => e.id == id,
      orElse: () => all.firstWhere((e) => e.id == 'palm-seeds'),
    );
  }
}

// ---------------------------------------------------------------- helpers

int totalMatches() => jsonList(
  MockData.I.admin['audienceTiers'],
).fold<int>(0, (s, t) => s + (t['count'] as num).toInt());

int recipientsFor(int tier) {
  for (final t in jsonList(MockData.I.admin['audienceTiers'])) {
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

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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
    this.targetCity = '',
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
      targetCity: '',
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
      schedule: [],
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
      targetCity,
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
    this.targetCity = '',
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
    targetCity: (j['targetCity'] as String?) ?? '',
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
      targetCity,
      time,
      image,
      description;
  final int registered, needed;
  final List<String> tags;
}

class SentBroadcast {
  const SentBroadcast(
    this.eventId,
    this.tier,
    this.count, [
    this.delivered,
    this.eligible,
    this.reachable,
    this.alreadyDelivered,
    this.undelivered,
  ]);
  final String eventId;
  final int tier;

  /// Volunteers in the chosen tier.
  final int count;

  /// How many verified accounts received a new notification in this send.
  final int? delivered;

  /// Dynamic breakdown from migration 0010.
  final int? eligible;
  final int? reachable;
  final int? alreadyDelivered;
  final int? undelivered;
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
      _citiesLoaded = false;
      _citiesUnavailable = false;
      _citiesError = null;
      _secureBroadcastAvailable = false;
      _broadcastSending = false;
      _volunteerCities = const [];
      _cityAliases = const {};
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
          ..._sent,
          for (final b in jsonList(Live.I.admin['broadcasts']))
            if (!_sent.any(
              (s) =>
                  s.eventId == b['eventId'] &&
                  s.tier == (b['tier'] as num).toInt(),
            ))
              SentBroadcast(
                b['eventId'] as String,
                (b['tier'] as num).toInt(),
                (b['matched'] as num).toInt(),
                (b['delivered'] as num).toInt(),
                (b['eligible'] as num?)?.toInt(),
                (b['reachable'] as num?)?.toInt(),
                (b['alreadyDelivered'] as num?)?.toInt(),
                (b['undelivered'] as num?)?.toInt(),
              ),
        ]
      : _sent;

  // --------------------------------------------------------------- volunteer cities

  List<String> _volunteerCities = const [];
  Map<String, String> _cityAliases = const {};
  bool _citiesLoaded = false;
  bool _citiesUnavailable = false;
  bool _citiesLoading = false;
  String? _citiesError;

  /// Distinct normalized cities from `public.volunteers` (live mode only).
  List<String> get volunteerCities => _volunteerCities;
  Map<String, String> get cityAliases => _cityAliases;
  bool get citiesLoaded => _citiesLoaded;
  bool get citiesLoading => _citiesLoading;
  bool get citiesUnavailable => _citiesUnavailable;
  String? get citiesError => _citiesError;

  Future<void> loadVolunteerCities({bool force = false}) async {
    if (!_live || _citiesLoading || (_citiesLoaded && !force)) return;
    _citiesLoading = true;
    _citiesError = null;
    notifyListeners();
    try {
      final raw = await Live.I.call('admin_volunteer_cities');
      if (raw is! Map) {
        _citiesLoaded = false;
        _citiesError = 'Could not load volunteer cities. Please retry.';
        return;
      }
      final r = raw.cast<String, dynamic>();
      _volunteerCities = [
        for (final c in (r['cities'] as List? ?? const []))
          if ('$c'.trim().isNotEmpty) '$c'.trim(),
      ];
      _cityAliases = {
        for (final e in ((r['aliases'] as Map?) ?? const {}).entries)
          '${e.key}': '${e.value}',
      };
      _citiesLoaded = true;
      _citiesUnavailable = false;
      _citiesError = _volunteerCities.isEmpty
          ? 'No volunteer cities were returned from Supabase.'
          : null;
      if (draft.location.trim().isNotEmpty && draft.targetCity.trim().isEmpty) {
        final m = matchTargetingCity(draft.location);
        if (m.status == CityMatchStatus.matched) draft.targetCity = m.city!;
      }
    } on PostgrestException catch (e) {
      _citiesLoaded = false;
      _citiesUnavailable = e.code == 'PGRST202';
      _citiesError = 'Could not load volunteer cities (${e.message}).';
      debugPrint('Volunteer cities not loaded: $e');
    } catch (e) {
      _citiesLoaded = false;
      _citiesError = 'Could not load volunteer cities. Please retry.';
      debugPrint('Volunteer cities not loaded: $e');
    } finally {
      _citiesLoading = false;
      notifyListeners();
    }
  }

  /// Resolves [address] against loaded volunteer cities using server aliases.
  CityMatch matchTargetingCity(String address) => resolveTargetingCity(
    address,
    availableCities: _volunteerCities,
    aliases: _cityAliases,
  );

  /// Whether [ev] is ready to broadcast with a valid dynamic targeting city.
  /// Fails closed in live mode if cities failed to load or are empty.
  bool hasValidTargetCity(AdminEvent ev) {
    if (!_live) return true;
    if (!_citiesLoaded || _volunteerCities.isEmpty) return false;
    final key = normalizeCityText(ev.targetCity);
    if (key.isEmpty) return false;
    return _volunteerCities.any((c) => normalizeCityText(c) == key);
  }

  /// Assigns a validated targeting city to an existing event and invalidates
  /// any cached audience breakdown for that event.
  Future<void> setEventTargetCity(String eventId, String city) async {
    if (!_live) return;
    if (eventId.trim().isEmpty || city.trim().isEmpty) {
      throw const FormatException('Select a valid event and targeting city.');
    }
    _audience.remove(eventId);
    await Live.I.change('admin_set_event_target_city', {
      'event_id': eventId,
      'target_city': city.trim(),
    });
  }

  /// Updates [draft.location] while keeping [draft.targetCity] in sync.
  void setLocation(String address) {
    draft.location = address;
    if (_live && _citiesLoaded && _volunteerCities.isNotEmpty) {
      final m = matchTargetingCity(address);
      draft.targetCity = m.status == CityMatchStatus.matched ? m.city! : '';
    } else {
      draft.targetCity = '';
    }
    notifyListeners();
  }

  // --------------------------------------------------------------- audience

  final _audience = <String, Json>{};
  bool _secureBroadcastAvailable = false;
  bool _broadcastSending = false;

  bool get secureBroadcastAvailable => _secureBroadcastAvailable;
  bool get broadcastSending => _broadcastSending;

  Future<void> loadBroadcastCapabilities() async {
    if (!_live) {
      _secureBroadcastAvailable = false;
      return;
    }
    try {
      final raw = await Live.I.call('admin_broadcast_capabilities', const {});
      _secureBroadcastAvailable =
          raw is Map && raw['secureTierBroadcast'] == true;
    } catch (_) {
      _secureBroadcastAvailable = false;
    }
    notifyListeners();
  }

  /// Who an announcement about this event would reach, worked out from the
  /// student list. Null until [loadAudience] finishes.
  Json? audienceOf(String eventId) =>
      _live ? _audience[eventId] : MockData.I.admin;

  Future<void> loadAudience(String eventId, {bool force = false}) async {
    if (!_live ||
        eventId.trim().isEmpty ||
        (!force && _audience.containsKey(eventId))) {
      return;
    }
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
    if (eventId.trim().isEmpty) {
      throw const FormatException('Select a valid event before broadcasting.');
    }
    if (tier < 1 || tier > 3) {
      throw const FormatException('Select Tier 1, Tier 2, or Tier 3.');
    }
    if (_broadcastSending) {
      throw const FormatException('Announcement is already being sent.');
    }
    if (!_citiesLoaded) await loadVolunteerCities();
    if (!hasValidTargetCity(eventById(eventId))) {
      throw const FormatException(
        'Set a valid targeting city for this event before broadcasting.',
      );
    }
    _broadcastSending = true;
    notifyListeners();
    try {
      final r =
          await Live.I.change('admin_send_broadcast', {
                'event_id': eventId,
                'tier': tier,
              })
              as Json;
      final matched = (r['matched'] as num).toInt();
      final delivered = (r['delivered'] as num).toInt();
      final eligible = (r['eligible'] as num?)?.toInt() ?? matched;
      final reachable = (r['reachable'] as num?)?.toInt();
      final alreadyDelivered = (r['alreadyDelivered'] as num?)?.toInt();
      final undelivered = (r['undelivered'] as num?)?.toInt();
      if (delivered > 0) {
        try {
          await Live.I.db.functions.invoke(
            'send-tier-fcm',
            body: {'eventId': eventId, 'tier': tier},
          );
        } catch (_) {
          // Server-side FCM delivery is best-effort and never blocks the
          // already-recorded in-app broadcast & delivery ledger.
        }
      }
      final sent = SentBroadcast(
        eventId,
        tier,
        matched,
        delivered,
        eligible,
        reachable,
        alreadyDelivered,
        undelivered,
      );
      _sent.removeWhere((s) => s.eventId == eventId && s.tier == tier);
      _sent.add(sent);
      return sent;
    } finally {
      _broadcastSending = false;
      notifyListeners();
    }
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
    if (!_citiesLoaded) await loadVolunteerCities();
    if (!_citiesLoaded || _volunteerCities.isEmpty) {
      throw const FormatException(
        'Volunteer cities could not be loaded. Retry loading cities before publishing.',
      );
    }
    if (d.targetCity.trim().isEmpty ||
        !_volunteerCities.any(
          (c) => normalizeCityText(c) == normalizeCityText(d.targetCity),
        )) {
      throw const FormatException(
        'Confirm a valid targeting city before publishing.',
      );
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
                if (d.targetCity.trim().isNotEmpty)
                  'targetCity': d.targetCity.trim(),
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
                      if (s.time.trim().isNotEmpty && s.label.trim().isNotEmpty)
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

int linkedAccountsFor(Json? audience, int tier) {
  for (final t in jsonList(audience?['audienceTiers'])) {
    if (t['tier'] == tier) return (t['reachable'] as num?)?.toInt() ?? 0;
  }
  return 0;
}

/// Recommends Tier 1 when it has eligible volunteers; otherwise the next
/// non-empty tier (Tier 2, then Tier 3). Falls back to 1 when all are empty.
int recommendedTier(Json? audience) {
  for (final tier in const [1, 2, 3]) {
    if (recipientsFor(audience, tier) > 0) return tier;
  }
  return 1;
}

int fillPercent(num registered, num needed) =>
    needed > 0 ? (registered / needed * 100).round() : 0;

typedef FieldErrors = Map<String, String>;

FieldErrors validateDetails(EventDraft d, {bool requireTargetCity = false}) {
  final e = <String, String>{};
  if (d.type.isEmpty) e['type'] = 'Select an event type.';
  if (d.name.trim().length < 3) {
    e['name'] = 'Enter an event name (at least 3 characters).';
  }
  if (d.location.trim().isEmpty) {
    e['location'] = 'Enter a location.';
  } else if (requireTargetCity && d.targetCity.trim().isEmpty) {
    e['location'] = 'Confirm the targeting city for this location.';
  }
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

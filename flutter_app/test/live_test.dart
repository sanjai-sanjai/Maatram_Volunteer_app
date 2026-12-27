// Every screen with real-account data. test/fixtures/live.json was recorded by
// running supabase/migrations/*.sql, so a screen that reads a field the
// database doesn't send fails here.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/backend/auth_store.dart';
import 'package:maatram_volunteer_quest/core/backend/live.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/routing/router.dart'
    show AppErrorView, NotFoundScreen;
import 'package:maatram_volunteer_quest/core/services/event_details.dart';
import 'package:maatram_volunteer_quest/core/services/push_service.dart';
import 'package:maatram_volunteer_quest/core/services/qr_image.dart';
import 'package:maatram_volunteer_quest/core/services/report_pdf.dart';
import 'package:maatram_volunteer_quest/core/services/sound_service.dart';
import 'package:maatram_volunteer_quest/core/state/admin_community_state.dart';
import 'package:maatram_volunteer_quest/core/state/admin_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zxing2/qrcode.dart';

import 'fake_backend.dart';

const studentRoutes = [
  '/dashboard',
  '/opportunities',
  '/opportunities/palm-seeds',
  '/opportunities/palm-seeds/guide',
  '/opportunities/physical-verification',
  '/community',
  '/community/{c}',
  '/community/{c}/chat',
  '/fund-request?event=palm-seeds',
  '/impact',
  '/profile',
  '/notifications',
  '/account',
  '/adventures/school_visit',
];
const adminRoutes = [
  '/admin',
  '/admin/manage/events',
  '/admin/manage/pending',
  '/admin/opportunities/new',
  '/admin/opportunities/new/guide',
  '/admin/opportunities/new/review',
  '/admin/opportunities/published',
  '/admin/pulse',
  '/admin/pulse/targeting?event=palm-seeds',
  '/admin/pulse/success?event=palm-seeds&tier=1',
  '/admin/reports',
  '/admin/priority-passes',
  '/admin/volunteers',
  '/admin/volunteers?tab=all',
  '/admin/volunteers?tab=active',
  '/admin/volunteers?tab=tiers',
  '/admin/volunteers/MQ-2026-00001',
  '/admin/communities',
  '/admin/community/{c}',
  '/admin/community/{c}?view=attendance',
  '/admin/community/{c}?view=proofs',
  '/admin/community/{c}?view=funds',
  '/admin/community/{c}?view=feedback',
];

/// Text that only belongs to the signed-out demo.
final _demoOnly = RegExp(
  'Sujith|Aravind K|Nov 02, 2026|4,500|3,240|aravind@|simulated',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    await MockData.load();
    SoundService.I.enabled = false;
    // Recording needs a device.
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const ['com.llfbandit.record/messages']) {
      m.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });
  tearDown(() {
    Live.I.stop();
    Live.I = Live();
    AuthStore.I = AuthStore();
    MockData.I = MockData.sample;
  });

  for (final (who, routes) in [
    ('student', studentRoutes),
    ('admin', adminRoutes),
  ]) {
    for (final r in routes) {
      testWidgets('$who sees real data on $r', (t) async {
        t.view.physicalSize = const Size(412 * 3, 2400 * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        await t.runAsync(FakeBackend(who).signIn);
        expect(Live.on, isTrue);
        await t.pumpWidget(
          MaatramApp(
            initialLocation: r.replaceAll(
              '{c}',
              liveFixture['communityId'] as String,
            ),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 500));
        }
        expect(t.takeException(), isNull);
        expect(find.byType(NotFoundScreen), findsNothing);
        expect(find.byType(AppErrorView), findsNothing);
        for (final w in t.widgetList<Text>(find.byType(Text))) {
          final s = w.data ?? w.textSpan?.toPlainText() ?? '';
          expect(_demoOnly.hasMatch(s), isFalse, reason: 'demo text: $s');
          expect(s, isNot(matches(r'\bnull\b')), reason: r);
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 4));
      });
    }
  }

  testWidgets('community desk: refused actions say why and change nothing', (
    t,
  ) async {
    final b = FakeBackend('admin');
    await t.runAsync(b.signIn);
    await t.runAsync(() async {
      final st = AdminCommunityState(
        initialCommunityId: liveFixture['communityId'] as String,
      );
      await st.loadDesk();
      expect(st.proofsList.single['status'], 'pending');
      expect(
        (st.proofsList.single['photoUrls'] as List).single,
        startsWith('private:proofs/'),
      );
      b.fail['admin_review'] = 'This was already reviewed.';
      expect(
        await st.approveProof(st.proofsList.single['id'] as String),
        false,
      );
      expect(st.toastMessage, 'This was already reviewed.');
      b.fail.clear();
      expect(await st.approveProof(st.proofsList.single['id'] as String), true);
      final (fn, args) = b.calls.lastWhere((c) => c.$1 == 'admin_review');
      expect(fn, 'admin_review');
      expect(args['approve'], true);
      expect(args['id'], isA<int>());

      expect(
        await st.postAttendanceAnnouncement(
          eventName: 'Palm Seeds',
          location: st.selectedCommunity['eventLocation'] as String,
          radius: '1 kilometer',
          date: 'Dec 20, 2026',
          startTime: '9:00 AM',
          endTime: '1:00 PM',
          instructions: '',
        ),
        true,
      );
      final open = b.calls.lastWhere((c) => c.$1 == 'admin_open_attendance').$2;
      expect(open['radius'], 1000);
      expect(open['opens'], '2026-12-20T03:30:00.000Z');
      expect(open['closes'], '2026-12-20T07:30:00.000Z');
      st.dispose();
    });
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('broadcast reports matched and delivered, not a guess', (
    t,
  ) async {
    final b = FakeBackend('admin');
    (b.who['rpc'] as Json)['admin_send_broadcast'] = {
      'matched': 225,
      'delivered': 2,
    };
    await t.runAsync(b.signIn);
    await t.runAsync(() async {
      final s = AdminState();
      final r = await s.broadcast('palm-seeds', 1);
      expect((r.count, r.delivered), (225, 2));
      expect(s.draft.name, '');
      expect(validateDetails(s.draft).keys, containsAll(['name', 'when']));
      s.dispose();
    });
  });

  testWidgets('report PDFs build from real numbers', (t) async {
    await t.runAsync(FakeBackend('admin').signIn);
    for (final p in reportPeriods) {
      final bytes = await t.runAsync(() => ReportPdf.build(p));
      expect(bytes!.length, greaterThan(10000), reason: p);
    }
  });

  test('greetings skip initials', () {
    expect(givenName('R. Sanjai'), 'Sanjai');
    expect(givenName('Gayathri N'), 'Gayathri');
    expect(givenName('S K'), 'S K');
  });

  test('event dates, times and coordinates', () {
    expect(parseEventSpan('Nov 02, 2026', '9:00 AM – 12:00 PM'), (
      DateTime.utc(2026, 11, 2, 3, 30),
      DateTime.utc(2026, 11, 2, 6, 30),
    ));
    expect(parseEventSpan('Nov 02, 2026', '12:00 PM – 9:00 AM'), isNull);
    expect(parseEventSpan('', '9:00 AM – 12:00 PM'), isNull);
    expect(parseEventDate('Feb 31, 2026'), isNull);
    expect(parseEventTime('12:15 AM'), (0, 15));
    expect(parseEventTime('13:00 PM'), isNull);
    expect(formatEventTime(0, 5), '12:05 AM');
    expect(parseCoordinates('13.1485° N, 80.2312° E'), (13.1485, 80.2312));
    expect(parseCoordinates('200, 10'), isNull);
  });

  test('a QR photo gives the Maatram ID', () async {
    final m = Encoder.encode('MQ-2026-00001', ErrorCorrectionLevel.m).matrix!;
    const s = 8, quiet = 4;
    final size = (m.width + quiet * 2) * s;
    final pic = img.Image(width: size, height: size);
    img.fill(pic, color: img.ColorRgb8(255, 255, 255));
    for (var y = 0; y < m.height; y++) {
      for (var x = 0; x < m.width; x++) {
        if (m.get(x, y) == 1) {
          img.fillRect(
            pic,
            x1: (x + quiet) * s,
            y1: (y + quiet) * s,
            x2: (x + quiet + 1) * s - 1,
            y2: (y + quiet + 1) * s - 1,
            color: img.ColorRgb8(0, 0, 0),
          );
        }
      }
    }
    expect(await readQrFromImage(img.encodePng(pic)), 'MQ-2026-00001');
  });

  test('targeting city normalization, aliases and ambiguity', () {
    const cities = ['Chennai', 'Coimbatore', 'Tiruchirappalli'];
    const aliases = {
      'trichy': 'Tiruchirappalli',
      'cbe': 'Coimbatore',
      'madras': 'Chennai',
    };

    final exact = resolveTargetingCity(
      'Chembarambakkam Lake,  CHENNAI , Tamil Nadu',
      availableCities: cities,
      aliases: aliases,
    );
    expect(exact.status, CityMatchStatus.matched);
    expect(exact.city, 'Chennai');

    final aliased = resolveTargetingCity(
      'Thillai Nagar, Trichy, Tamil Nadu',
      availableCities: cities,
      aliases: aliases,
    );
    expect(aliased.status, CityMatchStatus.matched);
    expect(aliased.city, 'Tiruchirappalli');

    final ambiguous = resolveTargetingCity(
      'Highway between Chennai and CBE',
      availableCities: cities,
      aliases: aliases,
    );
    expect(ambiguous.status, CityMatchStatus.ambiguous);
    expect(ambiguous.city, isNull);
    expect(ambiguous.candidates, ['Chennai', 'Coimbatore']);

    final unmatched = resolveTargetingCity(
      'Somewhere Remote, Tamil Nadu',
      availableCities: cities,
      aliases: aliases,
    );
    expect(unmatched.status, CityMatchStatus.unmatched);
    expect(unmatched.city, isNull);
  });

  testWidgets('AdminState loads dynamic volunteer cities and guards broadcast', (
    t,
  ) async {
    final b = FakeBackend('admin');
    (b.who['rpc'] as Json)['admin_volunteer_cities'] = {
      'cities': ['Chennai', 'Coimbatore', 'Tiruchirappalli'],
      'aliases': {'trichy': 'Tiruchirappalli', 'cbe': 'Coimbatore'},
    };
    await t.runAsync(b.signIn);
    await t.runAsync(() async {
      final s = AdminState();
      await s.loadVolunteerCities();
      expect(s.citiesLoaded, isTrue);
      expect(s.volunteerCities, ['Chennai', 'Coimbatore', 'Tiruchirappalli']);

      s.setLocation('Main Road, Trichy, TN');
      expect(s.draft.location, 'Main Road, Trichy, TN');
      expect(s.draft.targetCity, 'Tiruchirappalli');

      s.setLocation('Chennai to Coimbatore corridor');
      expect(s.draft.targetCity, '');
      expect(
        validateDetails(s.draft, requireTargetCity: true)['location'],
        'Confirm the targeting city for this location.',
      );

      await expectLater(s.broadcast('', 1), throwsFormatException);
      await expectLater(s.broadcast('   ', 1), throwsFormatException);
      await expectLater(
        s.broadcast('physical-verification', 1),
        throwsFormatException,
      );
      await s.setEventTargetCity('physical-verification', 'Coimbatore');
      final setCall = b.calls.lastWhere(
        (c) => c.$1 == 'admin_set_event_target_city',
      );
      expect(setCall.$2, {
        'event_id': 'physical-verification',
        'target_city': 'Coimbatore',
      });
      expect(b.calls.where((c) => c.$1 == 'admin_send_broadcast'), isEmpty);
      s.dispose();
    });
  });

  testWidgets(
    'Pulse blocks announcement when targetCity is missing while dynamic cities are active',
    (t) async {
      final b = FakeBackend('admin');
      await t.runAsync(b.signIn);
      await t.pumpWidget(
        const MaatramApp(
          initialLocation: '/admin/pulse/targeting?event=physical-verification',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Targeting city required'), findsOneWidget);
      expect(find.text('Save Targeting City'), findsOneWidget);
      expect(find.text('Send Announcement'), findsNothing);
      expect(b.calls.where((c) => c.$1 == 'admin_audience'), isEmpty);
      expect(b.calls.where((c) => c.$1 == 'admin_send_broadcast'), isEmpty);
      await t.ensureVisible(find.text('Save Targeting City'));
      await t.tap(find.text('Save Targeting City'));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(
        b.calls.where((c) => c.$1 == 'admin_set_event_target_city').single.$2,
        {
          'event_id': 'physical-verification',
          'target_city': 'Coimbatore',
        },
      );
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  for (final badRoute in const [
    '/admin/pulse/targeting',
    '/admin/pulse/targeting?event=does-not-exist',
    '/admin/pulse/success',
    '/admin/pulse/success?event=does-not-exist',
  ]) {
    testWidgets('live mode rejects invalid Pulse route $badRoute safely', (
      t,
    ) async {
      final b = FakeBackend('admin');
      await t.runAsync(b.signIn);
      await t.pumpWidget(MaatramApp(initialLocation: badRoute));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Event not found'), findsOneWidget);
      expect(find.text('Palm Seeds Plantation'), findsNothing);
      expect(b.calls.where((c) => c.$1 == 'admin_audience'), isEmpty);
      expect(b.calls.where((c) => c.$1 == 'admin_send_broadcast'), isEmpty);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('demo mode preserves /admin/pulse/targeting default preview', (
    t,
  ) async {
    expect(Live.on, isFalse);
    await t.pumpWidget(
      const MaatramApp(initialLocation: '/admin/pulse/targeting'),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Palm Seeds Plantation'), findsOneWidget);
    expect(find.text('Event not found'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'targeting city validation fails closed when city RPC fails and live delivery is disabled in Pulse',
    (t) async {
      final b = FakeBackend('admin');
      b.fail['admin_volunteer_cities'] = 'RPC failed';
      await t.runAsync(b.signIn);
      await t.runAsync(() async {
        final s = AdminState();
        await s.loadVolunteerCities();
        expect(s.citiesLoaded, isFalse);
        expect(s.citiesError, isNotNull);
        expect(s.hasValidTargetCity(s.eventById('palm-seeds')), isFalse);
        s.draft
          ..name = 'Test Drive'
          ..location = 'Chennai, Tamil Nadu'
          ..targetCity = 'Chennai'
          ..date = 'Dec 30, 2026'
          ..time = '9:00 AM – 12:00 PM'
          ..description = 'Desc'
          ..image = '/assets/additional/planting-clean.jpg';
        await expectLater(s.publish(), throwsFormatException);
        s.dispose();
      });

      b.fail.clear();
      (b.who['rpc'] as Json)['admin_audience'] = {
        ...((b.who['rpc'] as Json)['admin_audience'] as Json),
        'conflicts': 2,
      };
      await t.pumpWidget(
        const MaatramApp(
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(
        find.textContaining('2 duplicate Maatram ID conflict(s)'),
        findsOneWidget,
      );
      expect(find.text('Delivery Disabled (Preview Only)'), findsOneWidget);
      await t.ensureVisible(find.text('Delivery Disabled (Preview Only)'));
      await t.tap(find.text('Delivery Disabled (Preview Only)'));
      await t.pump();
      expect(b.calls.where((c) => c.$1 == 'admin_send_broadcast'), isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Part 5: auto-recommends non-empty tier, supports manual tier & city change, and handles empty/error states',
    (t) async {
      final b = FakeBackend('admin');
      (b.who['rpc'] as Json)['admin_audience'] = {
        'audienceTiers': [
          {
            'tier': 1,
            'count': 0,
            'reachable': 0,
            'label': 'Best match – in targeting city and available.',
          },
          {
            'tier': 2,
            'count': 682,
            'reachable': 4,
            'label': 'Good match – in targeting city (currently unavailable).',
          },
          {
            'tier': 3,
            'count': 3818,
            'reachable': 11,
            'label': 'Wider reach – other locations.',
          },
        ],
        'conflicts': 0,
        'matchingInsights': {
          'location': 15,
          'experience': 0,
          'availability': 40,
          'relevance': 15,
        },
      };
      await t.runAsync(b.signIn);
      await t.pumpWidget(
        const MaatramApp(
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }

      // Tier 1 is empty -> Tier 2 is auto-recommended & selected
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('Total Matches: 4,500'), findsOneWidget);
      expect(find.textContaining('682 eligible volunteers (Tier 2)'), findsOneWidget);
      expect(find.textContaining('Targeting city: Chennai'), findsWidgets);
      expect(find.textContaining('Approved linked accounts in this tier: 4'), findsOneWidget);

      // Manual tier selection updates preview to Tier 3
      await t.ensureVisible(find.text('Tier 3'));
      await t.tap(find.text('Tier 3'));
      await t.pump();
      expect(find.textContaining('3,818 eligible volunteers (Tier 3)'), findsOneWidget);
      expect(find.textContaining('Approved linked accounts in this tier: 11'), findsOneWidget);

      // Change targeting city recalculates audience
      await t.ensureVisible(find.text('Change city'));
      await t.tap(find.text('Change city'));
      await t.pump();
      expect(find.text('Change targeting city'), findsOneWidget);
      await t.ensureVisible(find.text('Save Targeting City'));
      await t.tap(find.text('Save Targeting City'));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(
        b.calls.where((c) => c.$1 == 'admin_set_event_target_city').length,
        1,
      );
      expect(
        b.calls.where((c) => c.$1 == 'admin_audience').length,
        greaterThanOrEqualTo(2),
      );

      // Empty tiers state
      (b.who['rpc'] as Json)['admin_audience'] = {
        'audienceTiers': [
          {'tier': 1, 'count': 0, 'reachable': 0, 'label': 'T1'},
          {'tier': 2, 'count': 0, 'reachable': 0, 'label': 'T2'},
          {'tier': 3, 'count': 0, 'reachable': 0, 'label': 'T3'},
        ],
        'conflicts': 0,
        'matchingInsights': {
          'location': 0,
          'experience': 0,
          'availability': 0,
          'relevance': 0,
        },
      };
      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('empty'),
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.textContaining('No eligible volunteers found'), findsOneWidget);
      expect(find.text('Recommended'), findsNothing);

      // RPC error state
      b.fail['admin_audience'] = 'Audience RPC unavailable';
      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('error'),
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Audience RPC unavailable'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  testWidgets(
    'Part 7: enables Send Announcement only when secure backend is available and reports dynamic delivery counts',
    (t) async {
      final b = FakeBackend('admin');
      (b.who['rpc'] as Json)['admin_broadcast_capabilities'] = {
        'secureTierBroadcast': true,
        'requiresApprovedLink': true,
      };
      (b.who['rpc'] as Json)['admin_audience'] = {
        'audienceTiers': [
          {
            'tier': 1,
            'count': 225,
            'reachable': 15,
            'label': 'Best match – in targeting city and available.',
          },
          {
            'tier': 2,
            'count': 1233,
            'reachable': 0,
            'label': 'Good match – in targeting city (currently unavailable).',
          },
          {
            'tier': 3,
            'count': 2887,
            'reachable': 0,
            'label': 'Wider reach – other locations.',
          },
        ],
        'conflicts': 0,
        'matchingInsights': {
          'location': 34,
          'experience': 10,
          'availability': 52,
          'relevance': 34,
        },
      };
      (b.who['rpc'] as Json)['admin_send_broadcast'] = {
        'matched': 225,
        'eligible': 225,
        'reachable': 15,
        'delivered': 12,
        'alreadyDelivered': 3,
        'undelivered': 210,
        'tier': 1,
        'eventId': 'palm-seeds',
      };
      await t.runAsync(b.signIn);
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        const MaatramApp(
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Send Announcement'), findsOneWidget);
      expect(find.text('Delivery Disabled (Preview Only)'), findsNothing);

      await t.ensureVisible(find.text('Send Announcement'));
      await t.tap(find.text('Send Announcement'));
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      final sendCalls = b.calls.where((c) => c.$1 == 'admin_send_broadcast').toList();
      expect(sendCalls.length, 1);
      expect(sendCalls.single.$2, {'event_id': 'palm-seeds', 'tier': 1});

      // Advance PulseSuccessScreen timer to completion (25 ticks * 70ms)
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Announcement Sent Successfully! 🎉'), findsOneWidget);
      expect(
        find.textContaining('225 Tier 1 volunteers', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('15 reachable', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('210 undelivered', findRichText: true),
        findsOneWidget,
      );

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  testWidgets(
    'VolunteerNotificationsScreen renders live deduplicated cards, actions, mark-read, empty and error states',
    (t) async {
      final b = FakeBackend('student');
      final snap = b.who['rpc']['my_snapshot'] as Json;
      final ops = (snap['opportunities'] as List).cast<Json>();
      final regs = snap['registrations'] as Json;
      final targetOp = ops.firstWhere(
        (o) =>
            !regs.containsKey(o['id']) &&
            ((o['capacity'] as num).toInt() == 0 ||
                (o['joined'] as num).toInt() < (o['capacity'] as num).toInt()),
        orElse: () => ops.first,
      );
      final targetId = targetOp['id'] as String;
      final targetName = targetOp['name'] as String;
      final targetLoc = targetOp['location'] as String;
      final targetDate = targetOp['date'] as String;
      final targetJoined = (targetOp['joined'] as num).toInt();
      final targetCap = (targetOp['capacity'] as num).toInt();

      b.who['notifications_rows'] = [
        {
          'id': 101,
          'text': 'Urgent Tier 1 call for $targetName',
          'link': '/opportunities/$targetId',
          'event_id': targetId,
          'tier': 1,
          'read': false,
          'created_at': 'Dec 25, 10:00 AM',
        },
        {
          'id': 101,
          'text': 'Urgent Tier 1 call for $targetName',
          'link': '/opportunities/$targetId',
          'event_id': targetId,
          'tier': 1,
          'read': false,
          'created_at': 'Dec 25, 10:00 AM',
        },
      ];

      await t.runAsync(b.signIn);

      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('notif-error'),
          initialLocation: '/notifications',
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      // Deduplicated: only one New Opportunity card for id 101.
      expect(find.text('New Opportunity'), findsOneWidget);
      final targetDesc = targetOp['description']?.toString().trim() ?? '';
      if (targetDesc.isNotEmpty) {
        expect(find.text(targetDesc), findsOneWidget);
      }
      expect(find.text('Tier 1'), findsOneWidget);
      expect(find.text('1 unread'), findsOneWidget);
      expect(find.text(targetName), findsOneWidget);
      expect(find.text(targetLoc), findsOneWidget);
      expect(find.text(targetDate), findsOneWidget);
      expect(
        find.text('$targetJoined/$targetCap'),
        findsOneWidget,
      );

      // Live count sync updates notification card to Full badge when capacity is reached
      // and restores available count badge on cancellation.
      Live.I.applyCountUpdate(
        targetId,
        confirmedCount: targetCap,
        capacity: targetCap,
        cancelled: false,
        countVersion: 10,
      );
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('$targetCap/$targetCap Full'), findsOneWidget);
      expect(find.text('The event is now full.'), findsOneWidget);

      Live.I.applyCountUpdate(
        targetId,
        confirmedCount: targetCap - 1,
        capacity: targetCap,
        cancelled: false,
        countVersion: 11,
      );
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('${targetCap - 1}/$targetCap'), findsOneWidget);

      // Mark all read calls mark_notifications_read RPC.
      await t.tap(find.text('Mark all read'));
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(
        b.calls.any((c) => c.$1 == 'mark_notifications_read'),
        isTrue,
      );
      expect(find.text('All caught up'), findsOneWidget);

      // Register Now calls register_event RPC when unjoined and slots are open.
      if (!regs.containsKey(targetId) &&
          (targetCap == 0 || targetJoined < targetCap)) {
        await t.ensureVisible(find.text('Register Now'));
        await t.tap(find.text('Register Now'));
        for (var i = 0; i < 6; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(
          b.calls.any(
            (c) => c.$1 == 'register_event' && c.$2['event_id'] == targetId,
          ),
          isTrue,
        );
      }

      // View Details navigates to the opportunity detail route.
      await t.ensureVisible(find.text('View Details'));
      await t.tap(find.text('View Details'));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(targetName), findsWidgets);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  testWidgets(
    'VolunteerNotificationsScreen shows error and empty states',
    (t) async {
      final b = FakeBackend('student');
      final snap = b.who['rpc']['my_snapshot'] as Json;
      final savedNotes = snap['notifications'];
      addTearDown(() => snap['notifications'] = savedNotes);

      b.who['notifications_rows'] = <Json>[];
      snap['notifications'] = <Json>[];
      b.fail['notifications'] = 'Network error';
      await t.runAsync(b.signIn);

      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('notif-error'),
          initialLocation: '/notifications',
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Could not load notifications'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Empty state after retry succeeds with 0 rows.
      b.fail.remove('notifications');
      await t.tap(find.text('Retry'));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('No notifications yet'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  testWidgets('VolunteerNotificationsScreen preserves demo mode when signed out', (
    t,
  ) async {
    await t.pumpWidget(
      const MaatramApp(initialLocation: '/notifications'),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(
      find.text('Sample announcements (sign in for your live notifications).'),
      findsOneWidget,
    );
    final demoNotes =
        (MockData.I.mock['mockNotifications'] as List).cast<String>();
    if (demoNotes.isNotEmpty) {
      expect(find.text(demoNotes.first), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 26));
  });

  test('Part 9: PushService resolves notification tap routes and stays safe off-Android', () async {
    expect(
      PushService.routeFromData({
        'link': '/opportunities/palm-seeds',
        'event_id': 'other',
      }),
      '/opportunities/palm-seeds',
    );
    expect(
      PushService.routeFromData({'event_id': 'school-visit'}),
      '/opportunities/school-visit',
    );
    expect(PushService.routeFromData({}), '/notifications');

    await PushService.I.initialize();
    await PushService.I.syncSession();
    await PushService.I.clearToken();
  });

  testWidgets(
    'Part 10: uses exact server registration counts without double-counting, blocks stale countVersion, and handles cancelled events',
    (t) async {
      final b = FakeBackend('student');
      final snap = b.who['rpc']['my_snapshot'] as Json;
      final ops = (snap['opportunities'] as List).cast<Json>();
      final palm = ops.firstWhere((o) => o['id'] == 'palm-seeds');
      final serverJoined = (palm['joined'] as num).toInt();
      final capacity = (palm['capacity'] as num).toInt();

      await t.runAsync(b.signIn);

      // liveData must preserve the exact server joined count (no -1 subtraction)
      final livePalm = MockData.I.additionalOpportunities.firstWhere(
        (o) => o['id'] == 'palm-seeds',
      );
      expect(livePalm['joined'], serverJoined);

      // Render OpportunityDetailScreen and verify no +1 double-counting
      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('p10-detail'),
          initialLocation: '/opportunities/palm-seeds',
        ),
      );
      await t.pump(const Duration(milliseconds: 250));
      expect(find.text('$serverJoined / $capacity'), findsWidgets);

      // Newer countVersion updates count; stale countVersion is ignored
      final appliedNew = Live.I.applyCountUpdate(
        'palm-seeds',
        confirmedCount: serverJoined + 3,
        capacity: capacity,
        cancelled: false,
        countVersion: 5,
      );
      expect(appliedNew, isTrue);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('${serverJoined + 3} / $capacity'), findsWidgets);

      final appliedStale = Live.I.applyCountUpdate(
        'palm-seeds',
        confirmedCount: 0,
        capacity: capacity,
        cancelled: false,
        countVersion: 4,
      );
      expect(appliedStale, isFalse);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('${serverJoined + 3} / $capacity'), findsWidgets);

      // Older snapshot refresh (countVersion=1) must not overwrite newer version=5
      await t.runAsync(Live.I.refresh);
      expect(
        MockData.I.additionalOpportunities.firstWhere(
          (o) => o['id'] == 'palm-seeds',
        )['joined'],
        serverJoined + 3,
      );

      // Cancelled event removes itself from cached volunteer list
      final appliedCancel = Live.I.applyCountUpdate(
        'palm-seeds',
        confirmedCount: serverJoined + 3,
        capacity: capacity,
        cancelled: true,
        countVersion: 6,
      );
      expect(appliedCancel, isTrue);
      expect(
        MockData.I.additionalOpportunities.any((o) => o['id'] == 'palm-seeds'),
        isFalse,
      );

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );

  testWidgets(
    'Part 12: disables Send Announcement when reachable == 0 and resets loading with error banner on RPC failure',
    (t) async {
      final b = FakeBackend('admin');
      (b.who['rpc'] as Json)['admin_broadcast_capabilities'] = {
        'secureTierBroadcast': true,
        'requiresApprovedLink': true,
      };
      (b.who['rpc'] as Json)['admin_audience'] = {
        'audienceTiers': [
          {
            'tier': 1,
            'count': 225,
            'reachable': 15,
            'label': 'Best match – in targeting city and available.',
          },
          {
            'tier': 2,
            'count': 1233,
            'reachable': 0,
            'label': 'Good match – in targeting city (currently unavailable).',
          },
          {
            'tier': 3,
            'count': 2887,
            'reachable': 0,
            'label': 'Wider reach – other locations.',
          },
        ],
        'conflicts': 0,
        'matchingInsights': {
          'location': 34,
          'experience': 10,
          'availability': 52,
          'relevance': 34,
        },
      };
      // Tier 1 has 0 reachable recipients -> button must be disabled
      (b.who['rpc'] as Json)['admin_audience'] = {
        'audienceTiers': [
          {
            'tier': 1,
            'count': 1139,
            'reachable': 0,
            'label': 'Best match – in targeting city and available.',
          },
          {
            'tier': 2,
            'count': 918,
            'reachable': 1,
            'label': 'Good match – in targeting city (currently unavailable).',
          },
          {
            'tier': 3,
            'count': 2443,
            'reachable': 0,
            'label': 'Wider reach – other locations.',
          },
        ],
        'conflicts': 0,
        'matchingInsights': {
          'location': 46,
          'experience': 0,
          'availability': 46,
          'relevance': 46,
        },
      };
      await t.runAsync(b.signIn);
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        const MaatramApp(
          key: ValueKey('p12-zero-reach'),
          initialLocation: '/admin/pulse/targeting?event=palm-seeds',
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      // Auto-selects Tier 2 (since Tier 1 reachable is 0? No, Tier 1 count > 0 so Tier 1 is selected
      // and shows No Verified Recipients in Tier 1!)
      expect(
        find.text('No Verified Recipients in Tier 1'),
        findsOneWidget,
      );

      // Select Tier 2 (reachable = 1), simulate RPC statement timeout, verify loading resets and error banner renders
      await t.tap(find.text('Tier 2'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Send Announcement'), findsOneWidget);

      b.fail['admin_send_broadcast'] = 'canceling statement due to statement timeout';
      await t.ensureVisible(find.text('Send Announcement'));
      await t.tap(find.text('Send Announcement'));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      // Loading state must reset back to Send Announcement (not stuck on Sending Announcement…)
      expect(find.text('Send Announcement'), findsOneWidget);
      expect(find.text('Sending Announcement…'), findsNothing);
      expect(
        find.textContaining('canceling statement due to statement timeout'),
        findsOneWidget,
      );

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 26));
    },
  );
}

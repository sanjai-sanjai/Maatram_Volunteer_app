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
}

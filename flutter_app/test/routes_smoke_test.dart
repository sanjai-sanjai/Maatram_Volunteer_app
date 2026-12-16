// Every React file route resolves to a real Flutter screen (no NotFound),
// mirroring src/test/app-routing.test.tsx, and builds without exceptions.
import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/routing/router.dart'
    show AppErrorView, NotFoundScreen;
import 'package:material_ui/material_ui.dart';

const routes = [
  '/welcome',
  '/login',
  '/verification',
  '/verified',
  '/register/basic',
  '/register/volunteer',
  '/register/submitted',
  '/sign-in',
  '/sign-in?as=admin', //
  '/dashboard',
  '/adventures/school_visit',
  '/admin/priority-passes',
  '/opportunities',
  '/opportunities/palm-seeds',
  '/opportunities/palm-seeds/guide',
  '/opportunities/sangamam-2027',
  '/opportunities/sangamam-2027/guide',
  '/community/sangamam-2027',
  '/community', //
  '/community/sangamam',
  '/community/sangamam/chat',
  '/fund-request',
  '/fund-request/success',
  '/impact',
  '/profile', //
  '/admin',
  '/admin/manage/events',
  '/admin/manage/pending',
  '/admin/opportunities/new',
  '/admin/opportunities/new/guide', //
  '/admin/opportunities/new/review',
  '/admin/opportunities/published',
  '/admin/pulse',
  '/admin/pulse/targeting?event=palm-seeds', //
  '/admin/pulse/success?event=palm-seeds&tier=2',
  '/admin/reports',
  '/admin/volunteers',
  '/admin/volunteers?tab=all', //
  '/admin/volunteers?tab=tiers',
  '/admin/volunteers/review/VOL0834',
  '/admin/volunteers/VOL0833',
  '/admin/communities', //
  '/admin/community/sangamam',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => MockData.load());

  for (final r in routes) {
    testWidgets('route $r renders', (tester) async {
      tester.view.physicalSize = const Size(412 * 3, 915 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaatramApp(initialLocation: r));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.byType(NotFoundScreen), findsNothing, reason: r);
      // Dispose the tree so periodic timers (animations, progress) stop.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    });
  }

  testWidgets(
    'unknown ids fall back to the NotFound page like the React loaders',
    (tester) async {
      for (final r in ['/admin/volunteers/NOPE', '/admin/manage/nope']) {
        await tester.pumpWidget(
          MaatramApp(key: ValueKey(r), initialLocation: r),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(NotFoundScreen), findsOneWidget, reason: r);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a crashing page shows the root error view (errorComponent)', (
    tester,
  ) async {
    final old = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = old);
    ErrorWidget.builder = (d) => AppErrorView(details: d);
    await tester.pumpWidget(const MaterialApp(home: _Boom()));
    expect(tester.takeException(), isStateError);
    expect(find.text("This page didn't load"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Go home'), findsOneWidget);
  });
}

class _Boom extends StatelessWidget {
  const _Boom();
  @override
  Widget build(BuildContext context) => throw StateError('boom');
}

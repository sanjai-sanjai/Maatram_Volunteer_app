import 'dart:async';
import 'dart:ui' as ui;

// Guards for visual bugs found while comparing against the original app.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/data/candidate.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/services/sound_service.dart';
import 'package:maatram_volunteer_quest/features/admin/admin_ui.dart';
import 'package:maatram_volunteer_quest/features/chat/physical_verification_flow.dart';
import 'package:maatram_volunteer_quest/features/dashboard/dashboard_entrance.dart';
import 'package:maatram_volunteer_quest/features/dashboard/sangamam_card.dart';
import 'package:maatram_volunteer_quest/features/onboarding/splash_screen.dart';
import 'package:maatram_volunteer_quest/features/onboarding/welcome_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => MockData.load());

  Future<void> open(WidgetTester t, String route) async {
    t.view.physicalSize = const Size(412 * 3, 915 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaatramApp(initialLocation: route));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
  }

  testWidgets('progress bars paint their fill', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(width: 200, child: AdProgress(value: 84)),
        ),
      ),
    );
    final fill = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == Ad.green,
    );
    expect(t.getSize(fill).height, 8);
    expect(t.getSize(fill).width, closeTo(168, 1));
  });

  testWidgets(
    'the 4:5 Sangamam poster sits left, with details and button beside it',
    (t) async {
      t.view.physicalSize = const Size(412 * 3, 915 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final event = sangamamEvent(MockData.I.opportunities);
      expect(event, isNotNull);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: SangamamCard(event: event)),
          ),
        ),
      );
      expect(find.text('Sangamam 2027 Volunteering'), findsOneWidget);
      final art = t.getRect(find.byType(SangamamPortrait));
      final title = t.getRect(find.text('Sangamam 2027 Volunteering'));
      final button = t.getRect(
        find.ancestor(
          of: find.text('Contribute'),
          matching: find.byType(InkWell),
        ),
      );
      expect(art.width / art.height, closeTo(4 / 5, .001));
      expect(art.right, lessThan(title.left));
      expect(art.right, lessThan(button.left));
      expect(title.top, closeTo(art.top, 2));
      expect(button.bottom, closeTo(art.bottom, 2));
      // The bar's grey track runs the full width behind the yellow fill.
      final track = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            (w.decoration as BoxDecoration).color == const Color(0xFFEDE8DC),
      );
      expect(t.getSize(track).width, closeTo(button.width, 1));
    },
  );

  testWidgets('Sangamam without a published event shows no made-up numbers', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: SangamamCard(event: null)),
        ),
      ),
    );
    expect(find.text('Dates to be announced'), findsOneWidget);
    expect(find.textContaining('Joined'), findsNothing);
  });

  testWidgets('the splash waits for the account and data before it leaves', (
    t,
  ) async {
    final loaded = Completer<void>();
    SplashScreen.ready = loaded.future;
    addTearDown(() => SplashScreen.ready = Future.value());
    await open(t, '/');
    await t.pump(const Duration(seconds: 11));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SplashScreen), findsOneWidget);
    loaded.complete();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await close(t);
  });

  testWidgets('popup Cancel buttons are not squashed', (t) async {
    await open(t, '/admin/community/sangamam');
    await t.tap(find.text('Event Management'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.bySemanticsLabel('Admin Community Quick Actions'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Recruit Extra Volunteers'));
    await t.pump(const Duration(milliseconds: 600));
    expect(t.getSize(find.text('Cancel')).height, lessThan(30));
    await close(t);
  });

  testWidgets('notifications float over the page instead of pushing it', (
    t,
  ) async {
    await open(t, '/admin');
    final before = t.getTopLeft(find.text('Quick Actions'));
    await t.tap(find.bySemanticsLabel('Notifications'));
    await t.pump(const Duration(milliseconds: 400));
    expect(
      find.text('3 fund requests are waiting for approval'),
      findsOneWidget,
    );
    final panel = find.ancestor(
      of: find.text('3 fund requests are waiting for approval'),
      matching: find.byType(CompositedTransformFollower),
    );
    expect(t.getSize(panel).height, inInclusiveRange(120, 320));
    expect(t.getTopLeft(find.text('Quick Actions')), before);
    await close(t);
  });

  testWidgets('bottom bar returns to Volunteers from a volunteer profile', (
    t,
  ) async {
    await open(t, '/admin/volunteers/VOL0833');
    await t.tap(find.text('Volunteers').last);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Volunteer Verification'), findsOneWidget);
    await close(t);
  });

  testWidgets('dashboard entrance renders typed quote text with CourierPrime', (
    t,
  ) async {
    SoundService.I.enabled = false;
    addTearDown(() => SoundService.I.enabled = true);
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      MaterialApp(
        home: DashboardEntrance(initialStage: 'quote', onEnter: () {}),
      ),
    );

    // Advance past typing duration so both lines and Enter Dashboard appear.
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }

    final line1Finder = find.text('Be the hands that help.');
    final line2Finder = find.text('Be the change that lasts.');
    final btnFinder = find.text('Enter Dashboard');

    expect(line1Finder, findsOneWidget);
    expect(line2Finder, findsOneWidget);
    expect(btnFinder, findsOneWidget);

    final line1Rect = t.getRect(line1Finder);
    final line2Rect = t.getRect(line2Finder);
    final btnRect = t.getRect(btnFinder);
    expect(line1Rect.width, greaterThan(100));
    expect(line2Rect.width, greaterThan(100));
    expect(line2Rect.bottom, lessThan(btnRect.top));

    // Verify CourierPrime actually paints visible dark pixels inside line1.
    final renderView = t.binding.renderViews.first;
    final layer = renderView.debugLayer! as OffsetLayer;
    final bytes = await t.runAsync(() async {
      final img = await layer.toImage(const Rect.fromLTWH(0, 0, 412, 915));
      return img.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    final data = bytes!.buffer.asUint8List();
    var darkPixels = 0;
    for (var y = line1Rect.top.floor(); y < line1Rect.bottom.ceil(); y++) {
      for (var x = line1Rect.left.floor(); x < line1Rect.right.ceil(); x++) {
        final idx = (y * 412 + x) * 4;
        if (data[idx] < 90 && data[idx + 1] < 90 && data[idx + 2] < 90) {
          darkPixels++;
        }
      }
    }
    expect(darkPixels, greaterThan(100));

    await close(t);
  });

  testWidgets(
    'proceed to physical verification renders 3-step form, review & success cleanly',
    (t) async {
      t.view.physicalSize = const Size(360 * 2, 780 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);

      var submittedStatus = '';
      await t.pumpWidget(
        MaterialApp(
          home: PhysicalVerificationFlowScreen(
            candidate: Candidate.initial().first,
            onSubmitted: (report) => submittedStatus = report.remarks,
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 400));

      // Screen 1: Physical Verification Form
      expect(find.text('Physical Verification Form'), findsOneWidget);
      expect(
        find.text('1. Have you checked all the below data?'),
        findsOneWidget,
      );
      expect(find.text('10th Original Marksheet'), findsOneWidget);
      expect(find.textContaining('2. Property Type'), findsOneWidget);
      expect(find.text('3. Things noticed in the house'), findsOneWidget);
      expect(find.textContaining('4. Upload Photos'), findsOneWidget);
      expect(find.textContaining('5. Address Verified'), findsOneWidget);
      expect(find.textContaining('6. Verification Date'), findsOneWidget);
      expect(
        find.textContaining('7. Volunteer Recommendation'),
        findsOneWidget,
      );
      expect(find.textContaining('8. Remarks'), findsOneWidget);
      expect(find.text('9. Voice Recorder'), findsOneWidget);

      await t.tap(find.text('10th Original Marksheet'));
      await t.pump();

      // Tap Review & Submit -> Screen 2
      final reviewBtn = find.text('Review & Submit');
      await t.ensureVisible(reviewBtn);
      await t.pumpAndSettle();
      await t.tap(reviewBtn);
      await t.pumpAndSettle();

      expect(find.text('Verification Summary'), findsOneWidget);
      expect(find.text('All Details Verified ✓'), findsOneWidget);
      expect(find.text('Ready to Submit?'), findsOneWidget);

      // Tap Submit Physical Verification -> Screen 3
      final submitBtn = find.text('Submit Physical Verification');
      await t.ensureVisible(submitBtn);
      await t.pumpAndSettle();
      await t.tap(submitBtn);
      await t.pumpAndSettle();

      expect(find.textContaining('Submitted Successfully!'), findsOneWidget);
      expect(find.text('Submission Details'), findsOneWidget);
      expect(find.text('Physical Verification Completed'), findsOneWidget);
      expect(find.text("What's Next?"), findsOneWidget);
      expect(submittedStatus.isNotEmpty, isTrue);

      // Tap View Submitted Report -> Read-only report
      final reportBtn = find.text('View Submitted Report');
      await t.ensureVisible(reportBtn);
      await t.pumpAndSettle();
      await t.tap(reportBtn);
      await t.pumpAndSettle();
      expect(find.text('Submitted Verification Report'), findsOneWidget);

      await close(t);
    },
  );
}

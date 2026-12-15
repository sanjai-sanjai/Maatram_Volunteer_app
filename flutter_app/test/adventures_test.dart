// 3D adventures: the dashboard section, saving, and the Priority Pass.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/backend/adventure_store.dart';
import 'package:maatram_volunteer_quest/core/backend/auth_store.dart';
import 'package:maatram_volunteer_quest/core/backend/live.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/platform/game_channel.dart';
import 'package:maatram_volunteer_quest/core/routing/router.dart'
    show NotFoundScreen;
import 'package:maatram_volunteer_quest/features/adventures/adventure_screen.dart';
import 'package:maatram_volunteer_quest/features/adventures/adventures.dart';
import 'package:maatram_volunteer_quest/features/adventures/adventures_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

const _game = 'school_visit';
Json _save(String state) => {'v': 1, 'game': _game, 'state': state, 'done': []};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBackend b;

  setUp(() async {
    await MockData.load();
    SharedPreferences.setMockInitialValues({});
    AdventureStore.I = AdventureStore();
    b = FakeBackend('student');
    // Each test starts as a volunteer who has not played yet.
    (b.who['rpc'] as Json)['my_adventures'] = {
      'games': [],
      'progress': {},
      'passes': {},
      'achievements': {},
    };
    (b.who['rpc'] as Json)['save_adventure'] = {
      'state': 'TEAM_LOCATED',
      'save': _save('TEAM_LOCATED'),
      'score': 10,
      'completed': false,
    };
    (b.who['rpc'] as Json)['request_priority_pass'] = {
      'ref': 'MTP-SV-ABC234',
      'date': '14 Dec 2026',
      'status': 'registered',
      'already': false,
    };
  });
  tearDown(() {
    Live.I.stop();
    Live.I = Live();
    AuthStore.I = AuthStore();
    MockData.I = MockData.sample;
  });

  int calls(String fn) => b.calls.where((c) => c.$1 == fn).length;

  testWidgets('a checkpoint is stored in the database', (t) async {
    await t.runAsync(() async {
      await b.signIn();
      await AdventureStore.I.load();
      await AdventureStore.I.save(_game, _save('TEAM_LOCATED'), score: 10);
    });
    final sent = b.calls.lastWhere((c) => c.$1 == 'save_adventure').$2;
    expect(sent['game_id'], _game);
    expect((sent['save'] as Map)['state'], 'TEAM_LOCATED');
    expect(sent['restart'], false);
    expect(AdventureStore.I.started(_game), isTrue);
  });

  testWidgets('offline progress waits on the phone and is sent later', (
    t,
  ) async {
    await t.runAsync(() async {
      await b.signIn();
      await AdventureStore.I.load();
      b.offline = true;
      await AdventureStore.I.save(_game, _save('SCHOOL_ENTERED'), score: 30);
      expect(AdventureStore.I.error, isNotNull);

      // The app is closed and opened again, still offline.
      AdventureStore.I = AdventureStore();
      await AdventureStore.I.load();
      expect(AdventureStore.I.saved(_game)?['state'], 'SCHOOL_ENTERED');
      expect(calls('save_adventure'), 0);

      b.offline = false;
      await AdventureStore.I.sync();
      expect(calls('save_adventure'), 1);
      await AdventureStore.I.sync();
      expect(calls('save_adventure'), 1, reason: 'sent only once');
    });
  });

  testWidgets('a pass is only active after the database stored it', (t) async {
    await t.runAsync(() async {
      await b.signIn();
      await AdventureStore.I.load();
      b.offline = true;
      expect((await AdventureStore.I.requestPass(_game))['status'], 'pending');
      expect(AdventureStore.I.passWaiting(_game), isTrue);
      expect(AdventureStore.I.pass(_game), isEmpty);

      b.offline = false;
      await AdventureStore.I.sync();
      expect(AdventureStore.I.passWaiting(_game), isFalse);
      expect(calls('request_priority_pass'), 1);

      b.fail['request_priority_pass'] = 'Please finish the adventure first.';
      final no = await AdventureStore.I.requestPass(_game);
      expect(no['status'], 'error');
      expect(no['message'], 'Please finish the adventure first.');
      expect(AdventureStore.I.passWaiting(_game), isFalse);

      b.fail.clear();
      final yes = await AdventureStore.I.requestPass(_game);
      expect(yes['status'], 'activated');
      expect(yes['ref'], 'MTP-SV-ABC234');
    });
  });

  testWidgets('signed out: no pass, and nothing is stored', (t) async {
    await t.runAsync(() async {
      await AdventureStore.I.load();
      await AdventureStore.I.save(_game, _save('TEAM_LOCATED'));
      expect((await AdventureStore.I.requestPass(_game))['status'], 'signin');
    });
    expect(AdventureStore.I.saved(_game), isNull);
  });

  testWidgets('a device without WebView gets a clear message', (t) async {
    final sent = <Json>[];
    await t.pumpWidget(
      MaterialApp(home: AdventureScreen(adventure: adventures.first)),
    );
    await t.pump();
    expect(find.text('The adventure could not start'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // Nothing is running, so the back button may leave.
    final scope = t.widget(find.byWidgetPredicate((w) => w is PopScope));
    expect((scope as PopScope).canPop, isTrue);
    final s = t.state<AdventureScreenState>(find.byType(AdventureScreen));
    s.channel.post = (x) => sent.add(jsonDecode(x) as Json);
    s.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(sent.last['type'], 'pause');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('starting again replaces the further saved game', (t) async {
    final sent = <Json>[];
    await t.runAsync(() async {
      await b.signIn();
      await AdventureStore.I.load();
    });
    await t.pumpWidget(
      MaterialApp(home: AdventureScreen(adventure: adventures.first)),
    );
    final s = t.state<AdventureScreenState>(find.byType(AdventureScreen));
    s.channel.post = (x) => sent.add(jsonDecode(x) as Json);
    await t.runAsync(() async {
      s.onMessage({'type': 'restart'});
      s.onMessage({'type': 'ready'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      s.onMessage({
        'type': 'checkpoint',
        'save': _save('CHARACTER_SELECTED'),
        'score': 0,
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    final profile = sent.firstWhere((m) => m['type'] == 'profile')['profile'];
    expect(profile['name'], 'Aravind B');
    expect(profile['save'], isNull);
    // Nothing personal besides the name above the character's head.
    expect(jsonEncode(profile), isNot(contains('example.com')));
    expect(jsonEncode(profile), isNot(contains('MQ-2026')));
    expect(jsonEncode(profile), isNot(contains('${b.profile['id']}')));
    expect(
      b.calls.lastWhere((c) => c.$1 == 'save_adventure').$2['restart'],
      true,
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the dashboard shows six adventures, one open', (t) async {
    t.view.physicalSize = const Size(412 * 3, 2600 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaatramApp(initialLocation: '/dashboard'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.tap(find.text('Enter Dashboard')); // the welcome pop-up
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('Volunteer Adventures'), findsOneWidget);
    expect(
      find.text('Play. Experience. Learn. Create a Change.'),
      findsOneWidget,
    );
    expect(find.text('Play Now'), findsOneWidget);
    expect(t.takeException(), isNull);
    // Moved directly: another pop-up may lie over the page by now.
    final cards = t.state<ScrollableState>(
      find.descendant(
        of: find.byType(AdventuresSection),
        matching: find.byType(Scrollable),
      ),
    );
    cards.position.jumpTo(cards.position.maxScrollExtent);
    await t.pump();
    cards.position.jumpTo(cards.position.maxScrollExtent);
    await t.pump();
    expect(find.text('Celebrate together.'), findsOneWidget);
    expect(find.text('Coming Soon'), findsWidgets);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('adventures still being made have no page', (t) async {
    await t.pumpWidget(
      const MaatramApp(initialLocation: '/adventures/sangamam'),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(NotFoundScreen), findsOneWidget);
  });

  test('only messages of the game are understood', () {
    expect(
      GameChannel.read('{"from":"maatram-game","type":"exit"}'),
      isNotNull,
    );
    expect(GameChannel.read('{"from":"other","type":"exit"}'), isNull);
    expect(GameChannel.read('{"from":"maatram-game","type":"admin"}'), isNull);
    expect(GameChannel.read('not json'), isNull);
    expect(GameChannel.read(5), isNull);
    expect(GameChannel.read('x' * 300000), isNull);
  });

  test('every file of the game pack is part of the app', () {
    final yaml = File('pubspec.yaml').readAsStringSync().replaceAll('\r', '');
    final root = Directory('assets/game');
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      final dir = f.parent.path.replaceAll(r'\', '/');
      expect(yaml, contains('- $dir/\n'), reason: f.path);
    }
    for (final a in adventures) {
      expect(File(a.image).existsSync(), isTrue, reason: a.image);
      if (!a.live) continue;
      final pack = 'assets/game/packs/${a.id}';
      final m = jsonDecode(File('$pack/manifest.json').readAsStringSync());
      for (final f in m['files'] as List) {
        expect(
          File('$pack/${f['p']}').lengthSync(),
          f['s'],
          reason: '${f['p']}: run "npm run build" in game_engine',
        );
      }
    }
  });
}

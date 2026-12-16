import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/backend/auth_store.dart';
import 'package:maatram_volunteer_quest/core/backend/live.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/utils/maatram_id.dart';
import 'package:maatram_volunteer_quest/features/onboarding/otp_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '00000000-0000-0000-0000-00000000000a';
final _user = {
  'id': _uid,
  'aud': 'authenticated',
  'email': 'sanjai@example.com',
  'created_at': '2026-12-13T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
};

String _jwt() {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': _uid, 'exp': 4102444800})}.c2ln';
}

/// Answers like supabase/migrations/0001 and 0004 do.
class _Database {
  /// IDs that exist; those with a hint have an email on file.
  final students = <String, String?>{
    'MT4507': 'sa•••@gmail.com',
    'MT4508': null,
  };

  /// What asking for a code returns, in order; the last one repeats.
  List<Map<String, dynamic>> send = [
    {'status': 'sent', 'wait': 60},
  ];
  bool hasLoginCode = true, online = true;
  final log = <(String, Map<String, dynamic>)>[];
  Iterable<String> asked(String function) => [
    for (final (f, args) in log)
      if (f == function) '${args['maatram_id']}',
  ];

  late final store = AuthStore(
    SupabaseClient(
      'https://test.supabase.co',
      'key',
      httpClient: MockClient(_handle),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    ),
  );

  Future<http.Response> _handle(http.Request q) async {
    if (!online) throw http.ClientException('Failed to fetch', q.url);
    http.Response json(Object? o, [int code = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(o)),
      code,
      request: q,
      headers: {'content-type': 'application/json'},
    );
    final name = q.url.pathSegments.last;
    if (name == 'user') return json(_user);
    if (name == 'profiles') {
      return json({
        ..._user,
        'full_name': 'Sanjai R',
        'phone': '',
        'working_status': '',
        'location': '',
        'availability': '',
        'motivation': '',
        'role': 'volunteer',
        'verification':
            'pending', // keeps the dashboard data out of these tests
        'review_note': '',
        'student_id': 'MT4507',
      });
    }
    final args = jsonDecode(q.body) as Map<String, dynamic>;
    log.add((name, args));
    final id = args['maatram_id'];
    final known = students.containsKey(id);
    final student = {
      'maatramId': id,
      'firstName': 'Sanjai',
      'hint': students[id],
      'status': students[id] == null ? 'needs_email' : 'has_email',
    };
    switch (name) {
      case 'student_login_start':
        return json(known ? student : {'status': 'not_found'});
      case 'student_login_send' when hasLoginCode:
        final r = send.length > 1 ? send.removeAt(0) : send.first;
        return json({...student, ...r});
      case 'student_login_finish' when hasLoginCode:
        return json(
          args['code'] == '123456'
              ? {
                  'status': 'ok',
                  'session': {
                    'access_token': _jwt(),
                    'refresh_token': 'r',
                    'token_type': 'bearer',
                    'user': _user,
                  },
                }
              : {'status': 'wrong_code'},
        );
      case 'link_student':
        return json(null);
    }
    return json({'code': 'PGRST202', 'message': 'no such function'}, 404);
  }
}

/// A camera that shows whatever the test holds in front of it.
class _Camera extends MobileScannerPlatform {
  final _codes = StreamController<BarcodeCapture?>.broadcast();
  bool on = false, allowed = true;

  void show(String text) => _codes.add(
    BarcodeCapture(
      barcodes: [Barcode(rawValue: text)],
      size: const Size(1280, 720),
    ),
  );

  @override
  Stream<BarcodeCapture?> get barcodesStream => _codes.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    if (!allowed) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    on = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(1280, 720),
    );
  }

  @override
  Future<void> stop() async => on = false;
  @override
  Future<void> dispose() async => on = false;
  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);
}

void main() {
  late _Database db;
  late _Camera camera;
  final realCamera = MobileScannerPlatform.instance;
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await MockData.load();
    db = _Database();
    AuthStore.I = db.store;
    MobileScannerPlatform.instance = camera = _Camera();
  });
  tearDown(() {
    MobileScannerPlatform.instance = realCamera;
    AuthStore.I = AuthStore();
    Live.I = Live();
  });

  test('the ID is found in every kind of QR text', () {
    for (final (text, likely, guesses) in [
      ('MT4507', ['MT4507'], <String>[]),
      (' mt-4507\n', ['MT4507', 'MT-4507'], []),
      ('4507', ['4507', 'MT4507'], []),
      ('MQ-2026-00101', ['MQ-2026-00101'], []),
      ('mq 2026 00101', ['MQ-2026-00101', 'MQ 2026 00101'], []),
      ('https://maatram.org/v/MT4507?from=card', ['MT4507'], []),
      ('https://maatram.org/v?q=MT%204507', ['MT4507'], []),
      (
        'https://maatram.org/v?id=4507&batch=2024',
        ['4507', 'MT4507'],
        ['MT2024'],
      ),
      ('https://maatram.org/students/4507', [], ['MT4507']),
      ('{"name":"Sanjai","maatram_id":4507}', ['4507', 'MT4507'], []),
      (
        'Name: Sanjai\nMaatram ID : 4507\nPhone: 9876543210',
        ['4507', 'MT4507'],
        [],
      ),
      ('MAATRAM4507', ['MAATRAM4507'], ['MT4507']),
      ('MAA242508', ['MAA242508'], ['MT242508']),
      (' maa242508 ', ['MAA242508'], ['MT242508']),
      ('Batch 2024, card 4507', [], ['MT2024', 'MT4507']),
      ('100% cotton', [], ['MT100']),
      ('hello', [], []),
      ('', [], []),
    ]) {
      final ids = maatramIdsIn(text);
      expect(ids.likely, likely, reason: text);
      expect(ids.guesses, guesses, reason: text);
    }
  });

  test('the database decides which number is the ID', () async {
    Future<String?> who(String text) async =>
        (await db.store.findByCode(text)).maatramId;
    expect(await who('4507'), 'MT4507');
    expect(await who('https://maatram.org/students/4507?batch=2024'), 'MT4507');
    expect(await who('MT9999'), isNull);
    expect(await who('hello'), isNull);
    db.students['MT2024'] = null;
    expect(
      await who('Batch 2024, card 4507'),
      isNull,
      reason: 'two people fit',
    );
  });

  test('the code is emailed and checked by the database', () async {
    db.send = [
      {'status': 'busy'},
      {'status': 'sent', 'wait': 60},
    ];
    final s = await db.store.emailCode('MT4507');
    expect((s.status, s.hint, s.wait), ('sent', 'sa•••@gmail.com', 60));

    await expectLater(
      db.store.verifyEmailedCode('MT4507', '000000'),
      throwsA(
        predicate(
          (Object e) => accountError(e).contains('wrong or has expired'),
        ),
      ),
    );
    expect(db.store.signedIn, isFalse);
    await db.store.verifyEmailedCode('MT4507', '123456');
    expect(db.store.signedIn, isTrue);
    expect(db.asked('link_student'), ['MT4507']);
    expect(db.store.profile!.studentId, 'MT4507');
  });

  Future<void> wait(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(WidgetTester t, String path) async {
    t.view.physicalSize = const Size(390 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaatramApp(key: UniqueKey(), initialLocation: path));
    await wait(t, 1);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('keeps scanning until the QR belongs to a student', (t) async {
    await open(t, '/login');
    expect(camera.on, isFalse);
    await t.tap(find.text('Scan QR Code'));
    await wait(t, 1);
    expect(camera.on, isTrue);
    expect(find.text('Looking for a QR code…'), findsOneWidget);

    // Somebody else's QR code: say what it holds, look it up once, carry on.
    for (var i = 0; i < 5; i++) {
      camera.show('https://example.com/menu-77');
      await wait(t, 0.4);
    }
    expect(
      find.text('“https://example.com/menu-77” is not in the Maatram records.'),
      findsOneWidget,
    );
    expect(camera.on, isTrue);
    expect(db.log, isEmpty, reason: 'nothing in it could be an ID');
    for (var i = 0; i < 5; i++) {
      camera.show('MT9999');
      await wait(t, 0.4);
    }
    expect(find.textContaining('“MT9999” is not in the'), findsOneWidget);
    expect(
      db.asked('student_login_start').where((id) => id == 'MT9999').length,
      1,
    );

    // No connection: say so, then try the same code again.
    db.online = false;
    camera.show('4507');
    await wait(t, 0.6);
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    expect(camera.on, isTrue);
    db.online = true;
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    camera.show('4507');
    await wait(t, 0.6);
    expect(find.text('QR detected · MT4507'), findsOneWidget);
    await wait(t, 0.6);
    expect(camera.on, isFalse);

    // The code goes out without asking for the email.
    await wait(t, 1.6);
    expect(find.text('Sending a code to sa•••@gmail.com...'), findsOneWidget);
    await wait(t, 3);
    expect(db.asked('student_login_send'), ['MT4507']);
    expect(find.byType(OtpScreen), findsOneWidget);
    expect(
      find.textContaining('We sent a code to sa•••@gmail.com'),
      findsOneWidget,
    );
    expect(find.text('Send Code'), findsNothing);

    await t.enterText(find.byType(TextField), '111111');
    await t.pump();
    await t.tap(find.text('Verify & Log In'));
    await wait(t, 1);
    expect(find.textContaining('wrong or has expired'), findsOneWidget);
    await t.enterText(find.byType(TextField), '123456');
    await t.pump();
    await t.tap(find.text('Verify & Log In'));
    await wait(t, 0.6);
    expect(
      find.textContaining('Verified!', findRichText: true),
      findsOneWidget,
    );
    expect(db.store.signedIn, isTrue);
    await close(t);
  });

  testWidgets('a saved login can still log in again with a code', (t) async {
    await t.runAsync(() => db.store.verifyEmailedCode('MT4507', '123456'));
    expect(db.store.signedIn, isTrue);
    await open(t, '/login');
    await t.tap(find.text("Can't scan? Enter your Maatram ID"));
    await wait(t, 0.4);
    await t.enterText(find.byType(TextField), 'MT4507');
    await t.tap(find.text('Continue'));
    await wait(t, 6);
    expect(find.byType(OtpScreen), findsOneWidget);
    await t.enterText(find.byType(TextField), '123456');
    await t.pump();
    await t.tap(find.text('Verify & Log In'));
    await wait(t, 3);
    expect(find.text('Continue to Dashboard'), findsOneWidget);
    expect(db.store.scanned, isNull);
    await close(t);
  });

  testWidgets('a blocked camera says what to do and can be retried', (t) async {
    camera.allowed = false;
    await open(t, '/login');
    await t.tap(find.text('Scan QR Code'));
    await wait(t, 1);
    expect(find.textContaining('Camera access is off'), findsOneWidget);
    expect(find.text('Stop Camera'), findsNothing);
    camera.allowed = true;
    await t.tap(find.text('Try Again'));
    await wait(t, 1);
    expect(camera.on, isTrue);
    expect(find.text('Looking for a QR code…'), findsOneWidget);
    await t.tap(find.text('Stop Camera'));
    await wait(t, 0.6);
    expect(camera.on, isFalse);
    await close(t);
  });

  testWidgets('a typed ID is checked on the page', (t) async {
    await open(t, '/login');
    await t.tap(find.text("Can't scan? Enter your Maatram ID"));
    await wait(t, 0.4);
    Future<void> type(String id) async {
      await t.enterText(find.byType(TextField), id);
      await t.tap(find.text('Continue'));
      await wait(t, 0.6);
    }

    await type('hello');
    expect(find.textContaining('Enter the ID as printed'), findsOneWidget);
    await type('mt9999');
    expect(find.textContaining('“mt9999” is not in the'), findsOneWidget);
    await type('mt 4507');
    expect(find.text('QR detected · MT4507'), findsOneWidget);
    await close(t);
  });

  for (final (name, send, text) in [
    (
      'cannot be sent by itself',
      {'status': 'mail_failed'},
      "The code couldn't be sent by itself just now. Type your email to get it.",
    ),
    (
      'is not set up yet',
      null,
      'Enter the email on file for this ID: sa•••@gmail.com',
    ),
  ]) {
    testWidgets('the email is typed when the code $name', (t) async {
      if (send == null) {
        db.hasLoginCode = false;
      } else {
        db.send = [send];
      }
      await open(t, '/verification?id=MT4507');
      await wait(t, 5);
      expect(find.text('Send Code'), findsOneWidget);
      expect(find.text(text), findsOneWidget);
      await close(t);
    });
  }

  for (final (status, text) in [
    ('mail_limit', 'reached its limit'),
    ('no_inbox', "(sa•••@gmail.com) can't receive mail"),
  ]) {
    testWidgets('says why no code can be sent: $status', (t) async {
      db.send = [
        {'status': status},
      ];
      await open(t, '/verification?id=MT4507');
      await wait(t, 4);
      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      await close(t);
    });
  }

  testWidgets('waits when a code was used a moment ago', (t) async {
    db.send = [
      {'status': 'wait', 'wait': 5},
      {'status': 'sent', 'wait': 60},
    ];
    await open(t, '/verification?id=MT4507');
    await wait(t, 2);
    expect(find.textContaining('Sending a new code in'), findsOneWidget);
    await wait(t, 8);
    expect(find.textContaining('We sent a code to'), findsOneWidget);
    expect(find.textContaining('Send a new code in'), findsOneWidget);
    await close(t);
  });

  testWidgets('a student without an email types one', (t) async {
    await open(t, '/verification?id=MT4508');
    await wait(t, 5);
    expect(
      find.textContaining('No email is on file for this ID yet'),
      findsOneWidget,
    );
    expect(db.asked('student_login_send'), isEmpty);
    await close(t);
  });

  testWidgets('refreshing the code page does not send another code', (t) async {
    await open(t, '/otp?id=MT4507&sent=1');
    expect(
      find.textContaining('We sent a code to sa•••@gmail.com'),
      findsOneWidget,
    );
    expect(db.asked('student_login_send'), isEmpty);
    await t.tap(find.text('Send a new code'));
    await wait(t, 1);
    expect(db.asked('student_login_send'), ['MT4507']);
    expect(find.textContaining('Send a new code in'), findsOneWidget);
    await close(t);
  });
}

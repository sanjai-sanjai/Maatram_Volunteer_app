import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maatram_volunteer_quest/app.dart';
import 'package:maatram_volunteer_quest/core/backend/auth_store.dart';
import 'package:maatram_volunteer_quest/core/backend/live.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/routing/router.dart';
import 'package:maatram_volunteer_quest/features/dashboard/dashboard_entrance.dart';
import 'package:maatram_volunteer_quest/features/onboarding/splash_screen.dart';
import 'package:maatram_volunteer_quest/features/registration/reg_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '00000000-0000-0000-0000-00000000000a';

Map<String, dynamic> _row({
  String role = 'volunteer',
  String verification = 'pending',
  String? idDoc,
  String note = '',
}) => {
  'id': _uid,
  'email': 'asha@example.com',
  'full_name': 'Asha Kumar',
  'phone': '9876543210',
  'working_status': 'Student',
  'location': 'Madurai',
  'availability': 'Weekends',
  'motivation': 'I want to help.',
  'photo_path': null,
  'id_doc_path': idDoc,
  'voice_path': null,
  'role': role,
  'verification': verification,
  'review_note': note,
};

final _user = {
  'id': _uid,
  'aud': 'authenticated',
  'email': 'asha@example.com',
  'created_at': '2026-12-13T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'identities': [
    {
      'id': _uid,
      'user_id': _uid,
      'identity_id': _uid,
      'provider': 'email',
      'identity_data': <String, dynamic>{},
      'created_at': '2026-12-13T00:00:00Z',
      'last_sign_in_at': '2026-12-13T00:00:00Z',
    },
  ],
};

String _jwt() {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': _uid, 'exp': 4102444800})}.c2ln';
}

/// What the database returns for this call (see live_test.dart).
Object _live(String who, String path) =>
    (((jsonDecode(File('test/fixtures/live.json').readAsStringSync())
                    as Map)[who]
                as Map)['rpc']
            as Map)[path.split('/').last]
        as Object;

/// A stand-in Supabase server that records every request.
class _Server {
  _Server({
    Map<String, dynamic>? row,
    this.confirm = false,
    this.myLink,
    List<Map<String, dynamic>>? linkRequests,
  }) : row = row ?? _row(),
       linkRequests = linkRequests ?? <Map<String, dynamic>>[];
  Map<String, dynamic> row;
  final bool confirm;
  Map<String, dynamic>? myLink;
  List<Map<String, dynamic>> linkRequests;
  final log = <http.Request>[];

  late final AuthStore store = () {
    final client = SupabaseClient(
      'https://test.supabase.co',
      'key',
      httpClient: MockClient(_handle),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    Live.I = Live(client);
    return AuthStore(client);
  }();

  Future<http.Response> _handle(http.Request q) async {
    log.add(q);
    http.Response json(Object o, [int code = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(o)),
      code,
      request: q,
      headers: {'content-type': 'application/json'},
    );
    final session = {
      'access_token': _jwt(),
      'refresh_token': 'r',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': _user,
    };
    final path = q.url.path;
    if (path.endsWith('/signup')) return json(confirm ? _user : session);
    if (path.endsWith('/recover')) return json({});
    if (path.endsWith('/verify')) return json(session);
    if (path.endsWith('/user')) return json(_user);
    if (path.endsWith('/token')) {
      return (jsonDecode(q.body) as Map)['password'] == 'right-password'
          ? json(session)
          : json({
              'code': 'invalid_credentials',
              'error_code': 'invalid_credentials',
              'msg': 'Invalid login credentials',
            }, 400);
    }
    if (path.contains('/storage/')) return json({'Key': 'k', 'Id': 'i'});
    if (path.endsWith('/profiles')) {
      if (q.method == 'PATCH') {
        row = {...row, ...jsonDecode(q.body) as Map<String, dynamic>};
        return http.Response('', 204, request: q);
      }
      final one = q.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
      return json(one ? row : [row]);
    }
    if (path.endsWith('/rpc/my_snapshot')) return json(_live('student', path));
    if (path.endsWith('/rpc/admin_snapshot')) return json(_live('admin', path));
    if (path.endsWith('/rpc/my_volunteer_link')) {
      return json(myLink ?? <String, dynamic>{});
    }
    if (path.endsWith('/rpc/request_volunteer_link')) {
      final body = jsonDecode(q.body) as Map<String, dynamic>;
      myLink = {
        'id': 42,
        'profileId': _uid,
        'maatramId': body['maatram_id'],
        'status': 'pending',
        'linkMethod': 'id_card_upload',
        'idDocPath': body['id_doc_path'],
        'note': '',
        'requestedAt': 'just now',
        'reviewedAt': null,
        'volunteerName': 'Asha Kumar',
        'volunteerType': 'Student',
        'volunteerLocation': 'Chennai',
      };
      return json(myLink!);
    }
    if (path.endsWith('/rpc/admin_volunteer_link_requests')) {
      return json(linkRequests);
    }
    if (path.endsWith('/rpc/admin_review_volunteer_link')) {
      final body = jsonDecode(q.body) as Map<String, dynamic>;
      final id = (body['link_id'] as num).toInt();
      final approve = body['approve'] as bool;
      final note = body['note'] as String? ?? '';
      for (final r in linkRequests) {
        if ((r['id'] as num).toInt() == id) {
          r['status'] = approve ? 'approved' : 'rejected';
          r['note'] = note;
          r['revision'] = (r['revision'] as int? ?? 1) + 1;
        }
      }
      return json({});
    }
    if (path.endsWith('/rpc/admin_revoke_volunteer_link')) {
      final body = jsonDecode(q.body) as Map<String, dynamic>;
      final id = (body['link_id'] as num).toInt();
      final reason = body['reason'] as String? ?? '';
      for (final r in linkRequests) {
        if ((r['id'] as num).toInt() == id) {
          r['status'] = 'revoked';
          r['note'] = reason;
          r['revision'] = (r['revision'] as int? ?? 1) + 1;
        }
      }
      return json({});
    }
    return json({}, 404);
  }
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await MockData.load();
  });
  tearDown(() {
    Live.I.stop();
    Live.I = Live();
    AuthStore.I = AuthStore();
    RegDraft.name = RegDraft.mobile = RegDraft.email = RegDraft.password = null;
    RegDraft.confirmEmail = false;
  });

  final idProof = UploadFile('id.pdf', Uint8List.fromList([1, 2, 3]));
  Future<SignUpResult> signUp(AuthStore s) => s.signUp(
    email: 'asha@example.com',
    password: 'right-password',
    details: {'full_name': 'Asha Kumar'},
    files: {'id_doc_path': idProof},
  );

  test('sign-up uploads the ID privately and links it', () async {
    final server = _Server();
    expect(await signUp(server.store), SignUpResult.signedIn);
    final upload = server.log.singleWhere(
      (q) => q.url.path.contains('/storage/'),
    );
    expect(
      upload.url.path,
      contains('/object/verification/$_uid/id_doc_path_'),
    );
    expect(server.store.profile!.idDocPath, startsWith('$_uid/'));
    expect(server.store.home, '/account');
  });

  test('with email confirmation the ID is sent at first sign-in', () async {
    final server = _Server(confirm: true);
    expect(await signUp(server.store), SignUpResult.confirmEmail);
    expect(server.log.any((q) => q.url.path.contains('/storage/')), isFalse);
    await server.store.signIn('asha@example.com', 'right-password');
    expect(server.store.profile!.idDocPath, startsWith('$_uid/'));
  });

  test('wrong password gives a plain message', () async {
    final server = _Server();
    try {
      await server.store.signIn('asha@example.com', 'nope');
      fail('should not sign in');
    } catch (e) {
      expect(accountError(e), 'The email or password is incorrect.');
    }
    expect(server.store.signedIn, isFalse);
  });

  test('pages are limited by role', () async {
    expect(accountRedirect('/admin'), isNull, reason: 'signed-out demo');
    expect(accountRedirect('/admin/signups'), '/sign-in');
    expect(accountRedirect('/account'), '/sign-in');

    for (final (row, admin) in [
      (_row(), '/account'),
      (_row(verification: 'approved'), '/account'),
      (_row(role: 'admin'), null),
    ]) {
      AuthStore.I = _Server(row: row).store;
      await AuthStore.I.signIn('asha@example.com', 'right-password');
      // A saved login doesn't skip the role and login pages.
      for (final page in ['/welcome', '/login', '/sign-in']) {
        expect(accountRedirect(page), isNull);
      }
      // Only a login in progress has these steps.
      expect(accountRedirect('/verification'), '/login');
      expect(accountRedirect('/otp'), '/login');
      AuthStore.I.scanned = const StudentLogin('has_email');
      expect(accountRedirect('/otp'), isNull);
      expect(accountRedirect('/admin/reports'), admin);
      expect(accountRedirect('/admin/signups'), admin);
    }
  });

  test('unsuitable files are refused', () {
    expect(UploadFile('a.exe', Uint8List(4)).problem, contains('PDF'));
    expect(UploadFile('a.pdf', Uint8List(0)).problem, contains('empty'));
    expect(
      UploadFile('a.pdf', Uint8List(UploadFile.maxBytes + 1)).problem,
      contains('10 MB'),
    );
    expect(UploadFile('A.JPG', Uint8List(4)).problem, isNull);
  });

  Future<void> open(WidgetTester t, String path) async {
    t.view.physicalSize = const Size(390 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaatramApp(key: UniqueKey(), initialLocation: path));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('registration starts empty and checks each field', (t) async {
    await open(t, '/register/basic');
    expect(find.textContaining('@gmail.com'), findsNothing);
    final fields = find.byType(TextField);
    Future<void> next() async {
      await t.tap(find.text('Continue'));
      await t.pump();
    }

    await next();
    expect(find.text('Enter your full name.'), findsOneWidget);
    await t.enterText(fields.at(0), 'Asha');
    await t.enterText(fields.at(1), '9876543210');
    await t.enterText(fields.at(2), 'asha@example');
    await next();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await t.enterText(fields.at(2), 'asha@example.com');
    await t.enterText(fields.at(3), 'long-enough');
    await t.enterText(fields.at(4), 'different');
    await next();
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    await t.enterText(fields.at(4), 'long-enough');
    await next();
    await t.pump(const Duration(seconds: 1));
    expect(RegDraft.email, 'asha@example.com');
    expect(find.text('Know You Better'), findsOneWidget);

    await t.tap(find.text('Create Account'));
    await t.pump();
    expect(find.text('Choose your location.'), findsOneWidget);
  });

  testWidgets('sign-in screen shows a wrong-password message', (t) async {
    AuthStore.I = _Server().store;
    await open(t, '/sign-in');
    await t.enterText(find.byType(TextField).at(0), 'asha@example.com');
    await t.enterText(find.byType(TextField).at(1), 'nope');
    await t.tap(find.text('Sign In'));
    await t.pumpAndSettle();
    expect(find.text('The email or password is incorrect.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final (name, row, text) in [
    ('no ID', _row(), 'Upload ID Proof'),
    ('waiting', _row(idDoc: '$_uid/a.pdf'), 'Verification in progress'),
    (
      'rejected',
      _row(idDoc: '$_uid/a.pdf', verification: 'rejected', note: 'Blurry ID'),
      'Blurry ID',
    ),
    (
      'approved',
      _row(idDoc: '$_uid/a.pdf', verification: 'approved'),
      'Go to Dashboard',
    ),
    ('admin', _row(role: 'admin'), 'Review New Sign-ups'),
  ]) {
    testWidgets('account screen: $name', (t) async {
      await t.runAsync(() {
        AuthStore.I = _Server(row: row).store;
        return AuthStore.I.signIn('asha@example.com', 'right-password');
      });
      await open(t, '/account');
      expect(find.text(text), findsOneWidget);
      expect(t.takeException(), isNull);
      // The screen also refreshes the account; let its time limit pass.
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }

  testWidgets(
    'with a saved login: splash, Continue as, login, verified, video',
    (t) async {
      await t.runAsync(() {
        AuthStore.I = _Server(row: _row(verification: 'approved')).store;
        return AuthStore.I.signIn('asha@example.com', 'right-password');
      });
      Future<void> next() async {
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
      }

      await open(t, '/');
      expect(find.byType(SplashScreen), findsOneWidget);
      await t.pump(const Duration(seconds: 11));
      await next();
      expect(find.text('Continue as'), findsOneWidget);
      for (final role in ['Maatram Student', 'Alumni', 'Admin']) {
        expect(find.text(role), findsOneWidget);
      }
      expect(find.byType(DashboardEntrance), findsNothing);

      await t.tap(find.text('Maatram Student'));
      await next();
      expect(find.text('Scan QR Code'), findsOneWidget);

      final saved = find.text('Already logged in? Continue as Asha Kumar');
      await t.ensureVisible(saved);
      await t.tap(saved);
      await next();
      expect(find.byType(DashboardEntrance), findsNothing);

      final go = find.text('Continue to Dashboard');
      await t.ensureVisible(go);
      await t.tap(go);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(DashboardEntrance), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    },
  );

  testWidgets('an admin cannot approve a sign-up without an ID', (t) async {
    final server = _Server(row: _row(role: 'admin'));
    await t.runAsync(() {
      AuthStore.I = server.store;
      return AuthStore.I.signIn('asha@example.com', 'right-password');
    });
    server.row = _row();
    await open(t, '/admin/signups');
    expect(find.text('Asha Kumar'), findsOneWidget);
    expect(find.textContaining('No ID proof uploaded yet'), findsOneWidget);
    await t.tap(find.text('Approve'));
    await t.pump();
    expect(
      server.log.any((q) => q.url.path.contains('/rpc/review_volunteer')),
      isFalse,
    );
  });

  testWidgets('admin sign-in supports register and SQL promotion check', (
    t,
  ) async {
    final server = _Server(row: _row(role: 'volunteer'), confirm: true);
    AuthStore.I = server.store;
    await open(t, '/sign-in?as=admin');
    expect(find.text('New admin? Register with email & password'), findsOneWidget);
    await t.ensureVisible(
      find.text('New admin? Register with email & password'),
    );
    await t.tap(find.text('New admin? Register with email & password'));
    await t.pump();

    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'Admin User');
    await t.enterText(fields.at(1), 'admin@maatram.org');
    await t.enterText(fields.at(2), 'secret123');
    await t.enterText(fields.at(3), 'secret123');
    await t.ensureVisible(find.text('Create Admin Account'));
    await t.tap(find.text('Create Admin Account'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 200));

    expect(server.log.any((q) => q.url.path.endsWith('/signup')), isTrue);
    expect(
      find.textContaining("update public.profiles set role = 'admin'"),
      findsOneWidget,
    );
  });

  testWidgets('admin sign-in supports password reset with recovery code', (
    t,
  ) async {
    final server = _Server(row: _row(role: 'admin'));
    AuthStore.I = server.store;
    await open(t, '/sign-in?as=admin');
    await t.ensureVisible(find.text('Forgot password? Reset with email code'));
    await t.tap(find.text('Forgot password? Reset with email code'));
    await t.pump();

    await t.enterText(find.byType(TextField).first, 'admin@maatram.org');
    await t.ensureVisible(find.text('Send Reset Code'));
    await t.tap(find.text('Send Reset Code'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 200));

    expect(server.log.any((q) => q.url.path.endsWith('/recover')), isTrue);
    expect(find.text('Reset Password & Sign In'), findsOneWidget);

    final fields = find.byType(TextField);
    await t.enterText(fields.at(1), '123456');
    await t.enterText(fields.at(2), 'newpass123');
    await t.enterText(fields.at(3), 'newpass123');
    await t.ensureVisible(find.text('Reset Password & Sign In'));
    await t.tap(find.text('Reset Password & Sign In'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 200));

    expect(server.log.any((q) => q.url.path.endsWith('/verify')), isTrue);
    expect(server.log.any((q) => q.url.path.endsWith('/user')), isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  test(
    'requestVolunteerLink uploads private ID proof and calls request_volunteer_link',
    () async {
      final server = _Server(row: _row(verification: 'approved'));
      await server.store.signIn(
        'asha@example.com',
        'right-password',
      );
      final link = await server.store.requestVolunteerLink(
        maatramId: ' maa0012 ',
        idProof: idProof,
      );
      expect(link.maatramId, 'MAA0012');
      expect(link.status, VolunteerLinkStatus.pending);
      expect(server.store.volunteerLink?.maatramId, 'MAA0012');
      final upload = server.log.singleWhere(
        (q) => q.url.path.contains('/storage/'),
      );
      expect(upload.url.path, contains('/verification/$_uid/link_'));
      final rpc = server.log.singleWhere(
        (q) => q.url.path.endsWith('/rpc/request_volunteer_link'),
      );
      final body = jsonDecode(rpc.body) as Map<String, dynamic>;
      expect(body['maatram_id'], 'MAA0012');
      expect(body['id_doc_path'], startsWith('$_uid/link_'));
    },
  );

  for (final (status, expectedBadge, expectedSubmit) in [
    (null, 'Unlinked', true),
    ('pending', 'Pending Review', false),
    ('approved', 'Verified', false),
    ('rejected', 'Rejected', true),
    ('conflicting', 'Conflict', true),
    ('revoked', 'Revoked', true),
  ]) {
    testWidgets(
      'AccountScreen renders volunteer identity verification state: ${status ?? 'unlinked'}',
      (t) async {
        final server = _Server(
          row: _row(verification: 'approved'),
          myLink: status == null
              ? null
              : {
                  'id': 1,
                  'profileId': _uid,
                  'maatramId': 'MAA0012',
                  'status': status,
                  'linkMethod': 'id_card_upload',
                  'idDocPath': '$_uid/link_1.pdf',
                  'note': status == 'rejected'
                      ? 'Blurry photo'
                      : status == 'revoked'
                      ? 'Duplicate claim'
                      : status == 'conflicting'
                      ? 'Already claimed by another profile'
                      : '',
                  'requestedAt': 'today',
                  'revision': 1,
                  'volunteerName': 'Asha Kumar',
                  'volunteerType': 'Student',
                  'volunteerLocation': 'Chennai',
                },
        );
        await t.runAsync(
          () => server.store.signIn(
            'asha@example.com',
            'right-password',
          ),
        );
        AuthStore.I = server.store;
        await open(t, '/account');
        expect(find.text('Maatram Identity Verification'), findsOneWidget);
        expect(find.text(expectedBadge), findsOneWidget);
        expect(
          find.text('Submit Verification Request'),
          expectedSubmit ? findsOneWidget : findsNothing,
        );
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 30));
      },
    );
  }

  testWidgets(
    'AdminSignupsScreen approves, rejects, and revokes volunteer link requests',
    (t) async {
      final server = _Server(
        row: _row(role: 'admin', verification: 'approved'),
        linkRequests: [
          {
            'id': 10,
            'profileId': _uid,
            'maatramId': 'MAA0012',
            'status': 'pending',
            'linkMethod': 'id_card_upload',
            'idDocPath': '$_uid/link_10.pdf',
            'note': '',
            'requestedAt': 'today',
            'revision': 1,
            'profileName': 'Asha Kumar',
            'profileEmail': 'asha@example.com',
            'profileVerification': 'approved',
            'volunteerName': 'Asha Kumar',
            'volunteerType': 'Student',
            'volunteerLocation': 'Chennai',
          },
          {
            'id': 11,
            'profileId': _uid,
            'maatramId': 'MAA0099',
            'status': 'conflicting',
            'linkMethod': 'id_card_upload',
            'idDocPath': '$_uid/link_11.pdf',
            'note': 'Conflicts with existing verified link.',
            'requestedAt': 'today',
            'revision': 1,
            'profileName': 'Ravi M',
            'profileEmail': 'ravi@example.com',
            'profileVerification': 'approved',
            'volunteerName': 'Ravi M',
            'volunteerType': 'Alumni',
            'volunteerLocation': 'Coimbatore',
          },
        ],
      );
      await t.runAsync(
        () => server.store.signIn(
          'asha@example.com',
          'right-password',
        ),
      );
      AuthStore.I = server.store;
      await open(t, '/admin/signups');

      expect(find.text('Identity Links'), findsOneWidget);
      expect(find.textContaining('MAA0012 · Asha Kumar'), findsOneWidget);
      expect(find.textContaining('MAA0099 · Ravi M'), findsOneWidget);

      // Approve first pending request (MAA0012) — index 0 is the pending profile card
      await t.ensureVisible(find.text('Approve').at(1));
      await t.tap(find.text('Approve').at(1));
      await t.pump();
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await t.tap(find.text('Confirm & Approve'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 200));

      final reviewReq = server.log.singleWhere(
        (q) => q.url.path.endsWith('/rpc/admin_review_volunteer_link'),
      );
      final reviewBody = jsonDecode(reviewReq.body) as Map<String, dynamic>;
      expect(reviewBody['expected_revision'], 1);
      expect(reviewBody['confirmed_identity'], isTrue);
      expect(reviewBody['approve'], isTrue);
      expect(find.text('Revoke Verified Link'), findsOneWidget);

      // Reject the conflicting request (MAA0099)
      await t.ensureVisible(find.text('Reject').last);
      await t.tap(find.text('Reject').last);
      await t.pump();
      await t.enterText(
        find.byType(TextField).last,
        'Conflict resolved in favor of verified owner',
      );
      await t.tap(find.text('Reject').last);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Rejected'), findsOneWidget);

      // Revoke the newly approved link with a mandatory reason
      await t.ensureVisible(find.text('Revoke Verified Link'));
      await t.tap(find.text('Revoke Verified Link'));
      await t.pump();
      await t.enterText(find.byType(TextField).last, 'Wrong ID attached');
      await t.tap(find.text('Revoke'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 200));

      final revokeReq = server.log.singleWhere(
        (q) => q.url.path.endsWith('/rpc/admin_revoke_volunteer_link'),
      );
      final revokeBody = jsonDecode(revokeReq.body) as Map<String, dynamic>;
      expect(revokeBody['expected_revision'], 2);
      expect(revokeBody['reason'], 'Wrong ID attached');
      expect(find.text('Revoked'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    },
  );
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/push_service.dart';
import '../utils/maatram_id.dart';
import 'live.dart';

/// Public client settings. The publishable key is meant to ship in apps: what
/// it can reach is limited by the rules in `supabase/migrations`. Never put a
/// secret / service_role key here.
const supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://dvvqjmexpxpmpvoijidn.supabase.co',
);
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_vpxLhuxtGKzkQJfnw-XpfQ_MrD6V2sf',
);

enum Verification { pending, approved, rejected }

enum VolunteerLinkStatus { pending, approved, rejected, conflicting, revoked }

/// A row of `public.profile_volunteer_links` joined with volunteer & profile info.
class VolunteerLink {
  VolunteerLink.fromJson(Map<String, dynamic> j)
    : id = (j['id'] as num).toInt(),
      profileId = j['profileId'] as String,
      maatramId = j['maatramId'] as String,
      status = VolunteerLinkStatus.values.byName(j['status'] as String),
      linkMethod = j['linkMethod'] as String? ?? 'id_card_upload',
      idDocPath = j['idDocPath'] as String?,
      note = j['note'] as String? ?? '',
      requestedAt = j['requestedAt'] as String? ?? '',
      reviewedAt = j['reviewedAt'] as String?,
      revision = (j['revision'] as num?)?.toInt() ?? 1,
      profileName = j['profileName'] as String? ?? '',
      profileEmail = j['profileEmail'] as String? ?? '',
      profileVerification = j['profileVerification'] as String? ?? '',
      volunteerName = j['volunteerName'] as String? ?? '',
      volunteerType = j['volunteerType'] as String? ?? '',
      volunteerLocation = j['volunteerLocation'] as String? ?? '',
      studyYear = j['studyYear'] as String? ?? '';

  final int id;
  final String profileId;
  final String maatramId;
  final VolunteerLinkStatus status;
  final String linkMethod;
  final String? idDocPath;
  final String note;
  final String requestedAt;
  final String? reviewedAt;
  final int revision;
  final String profileName;
  final String profileEmail;
  final String profileVerification;
  final String volunteerName;
  final String volunteerType;
  final String volunteerLocation;
  final String studyYear;
}

/// A row of `public.profiles`.
class Profile {
  Profile.fromRow(Map<String, dynamic> r)
    : id = r['id'] as String,
      email = r['email'] as String,
      name = r['full_name'] as String,
      phone = r['phone'] as String,
      status = r['working_status'] as String,
      location = r['location'] as String,
      availability = r['availability'] as String,
      motivation = r['motivation'] as String,
      photoPath = r['photo_path'] as String?,
      idDocPath = r['id_doc_path'] as String?,
      voicePath = r['voice_path'] as String?,
      isAdmin = r['role'] == 'admin',
      verification = Verification.values.byName(r['verification'] as String),
      reviewNote = r['review_note'] as String,
      studentId = r['student_id'] as String?;

  final String id, email, name, phone, status, location, availability;
  final String motivation, reviewNote;
  final String? photoPath, idDocPath, voicePath;

  /// The linked Maatram ID, for accounts that signed in with their ID card.
  final String? studentId;
  final bool isAdmin;
  final Verification verification;
}

/// A file chosen during registration, held in memory until it can be uploaded.
class UploadFile {
  const UploadFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;

  static const maxBytes = 10 * 1024 * 1024;
  static const _types = {
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'm4a': 'audio/mp4',
    'webm': 'audio/webm',
  };

  String get ext => name.split('.').last.toLowerCase();
  String? get contentType => _types[ext];

  /// Why this file can't be uploaded, or null if it can.
  String? get problem => contentType == null
      ? 'Please choose a PDF, JPG or PNG file.'
      : bytes.isEmpty
      ? 'That file is empty.'
      : bytes.length > maxBytes
      ? 'That file is larger than 10 MB.'
      : null;
}

/// Files from the registration form, keyed by the profile column they fill.
typedef PendingFiles = Map<String, UploadFile>;

enum SignUpResult { signedIn, confirmEmail }

/// What the database says about a scanned Maatram ID.
class StudentLogin {
  const StudentLogin(
    this.status, {
    this.maatramId,
    this.firstName,
    this.hint,
    this.wait = 0,
  });
  StudentLogin.fromJson(Map<String, dynamic> j)
    : this(
        j['status'] as String,
        maatramId: j['maatramId'] as String?,
        firstName: j['firstName'] as String?,
        hint: j['hint'] as String?,
        wait: (j['wait'] as num?)?.toInt() ?? 0,
      );

  /// has_email | needs_email | no_email | not_found. After giving an email:
  /// ok | wrong_email | bad_email | email_in_use | too_many. After asking for a
  /// code: sent | wait | too_many_codes | mail_limit | no_inbox | mail_failed |
  /// busy | not_ready (the database can't send codes: run 0004_login_code.sql).
  final String status;
  final String? maatramId, firstName;

  /// The email on file with most of it hidden, such as sa•••@gmail.com.
  final String? hint;

  /// Seconds until another code can be asked for.
  final int wait;

  StudentLogin withStatus(String status) => StudentLogin(
    status,
    maatramId: maatramId,
    firstName: firstName,
    hint: hint,
  );

  bool get found => status == 'has_email' || status == 'needs_email';

  /// Whether the student should type the email instead, because the code could
  /// not be sent by itself.
  bool get mustTypeEmail =>
      status == 'mail_failed' || status == 'busy' || status == 'not_ready';

  String get message => switch (status) {
    'not_found' =>
      'This ID is not in the Maatram records. Please check it and try again.',
    'no_email' =>
      'No email is on file for this ID. Please contact the Maatram team.',
    'wrong_email' => 'This email does not match the one on file for this ID.',
    // The last two come back when the email box was left empty.
    'bad_email' || 'needs_email' || 'has_email' => 'Enter your email address.',
    'email_in_use' => 'This email already belongs to another Maatram ID.',
    'too_many' => 'Too many wrong attempts. Please try again in 15 minutes.',
    'too_many_codes' =>
      'Several codes were already sent to $hint. Enter the newest one, or try again in an hour.',
    'mail_limit' =>
      'The email service has reached its limit for now. Please try again in an hour.',
    'no_inbox' =>
      "The email on file for this ID ($hint) can't receive mail. Please contact the Maatram team.",
    'mail_failed' || 'busy' || 'not_ready' =>
      "The code couldn't be sent by itself just now. Type your email to get it.",
    _ => 'Something went wrong. Please scan your ID again.',
  };
}

/// The signed-in account, backed by Supabase Auth and `public.profiles`.
/// When nobody is signed in the app runs as a demo on the bundled sample data.
class AuthStore extends ChangeNotifier {
  AuthStore([this._db]);

  static AuthStore I = AuthStore();

  static const _bucket = 'verification';

  final SupabaseClient? _db;
  StreamSubscription<AuthState>? _sub;
  Profile? profile;
  VolunteerLink? volunteerLink;

  /// The last scanned ID, kept for the code screen until the login is done.
  StudentLogin? scanned;

  /// Chosen before the account had a session; sent at the first sign-in.
  PendingFiles _pending = {};
  String? _pendingEmail;

  static Future<void> start() async {
    final s = await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
    );
    I = AuthStore(s.client).._listen();
    Live.I = Live(s.client);
    if (I.signedIn) {
      try {
        await I.refresh();
      } catch (e) {
        // Offline or not set up yet: the account screen explains and retries.
        debugPrint('Account not loaded: $e');
      }
    }
  }

  SupabaseClient get _client =>
      _db ??
      (throw const AuthException('The account service could not be started.'));

  User? get user => _db?.auth.currentUser;
  bool get signedIn => user != null;
  bool get isAdmin => profile?.isAdmin ?? false;

  /// Where a signed-in account belongs.
  String get home => isAdmin
      ? '/admin'
      : profile?.verification == Verification.approved
      ? '/dashboard'
      : '/account';

  void _listen() {
    _sub = _client.auth.onAuthStateChange.listen(
      (s) {
        if (s.session == null) {
          profile = null;
          Live.I.stop();
        }
        notifyListeners();
      },
      // e.g. a refresh attempted while offline; screens report their own errors.
      onError: (Object e) => debugPrint('Auth session: $e'),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required Map<String, String> details,
    required PendingFiles files,
  }) async {
    final r = await _client.auth.signUp(
      email: email,
      password: password,
      data: details,
      emailRedirectTo: kIsWeb ? Uri.base.origin : null,
    );
    // With email confirmation on, Supabase hides "already registered" behind a
    // user that has no identities.
    if (r.user?.identities?.isEmpty ?? false) {
      throw const AuthException(
        'An account with this email already exists. Please sign in.',
      );
    }
    _pending = files;
    _pendingEmail = email.toLowerCase();
    if (r.session == null) return SignUpResult.confirmEmail;
    await _afterSignIn();
    return SignUpResult.signedIn;
  }

  Future<void> signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
    await _afterSignIn();
  }

  /// Sends a password recovery code/link to [email].
  Future<void> sendPasswordReset(String email) => _client.auth
      .resetPasswordForEmail(
        email.trim(),
        redirectTo: kIsWeb ? Uri.base.origin : null,
      );

  /// Verifies the recovery [code] sent to [email] and sets [newPassword].
  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _client.auth.verifyOTP(
      type: OtpType.recovery,
      email: email.trim(),
      token: code.trim(),
    );
    await _client.auth.updateUser(UserAttributes(password: newPassword));
    await refresh();
  }

  // --------------------------------------------- student login (QR + code)

  /// Finds the student that a QR code or typed ID belongs to. The database knows
  /// the real IDs, so every ID the text may stand for is looked up there.
  Future<StudentLogin> findByCode(String text) async {
    Future<List<StudentLogin>> known(Iterable<String> ids) async => [
      for (final s in await Future.wait(ids.map(findStudent)))
        if (s.status != 'not_found') s,
    ];
    final ids = maatramIdsIn(text);
    final sure = await known(ids.likely.take(6));
    if (sure.isNotEmpty) return sure.first;
    final maybe = await known(ids.guesses.take(10));
    return maybe.length == 1 ? maybe.single : const StudentLogin('not_found');
  }

  /// Looks up a Maatram ID; with [email], checks it belongs to that ID.
  Future<StudentLogin> findStudent(String maatramId, [String? email]) async {
    final r = await _client
        .rpc(
          'student_login_start',
          params: {'maatram_id': maatramId, 'email': ?email},
        )
        .timeout(const Duration(seconds: 25));
    return StudentLogin.fromJson(r as Map<String, dynamic>);
  }

  /// Has the database email a one-time code to the address on file. The app only
  /// ever sees that address masked.
  Future<StudentLogin> emailCode(String maatramId) async {
    for (var tries = 1; ; tries++) {
      try {
        final s = StudentLogin.fromJson(
          await _login('student_login_send', {'maatram_id': maatramId}),
        );
        if (s.status != 'busy' || tries == 4) return s;
      } on PostgrestException catch (e) {
        debugPrint('Code not sent by the database: $e');
        return (await findStudent(
          maatramId,
        )).withStatus(e.code == 'PGRST202' ? 'not_ready' : 'mail_failed');
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  /// Checks a code sent by [emailCode], then signs in and connects this account
  /// to the student record.
  Future<void> verifyEmailedCode(String maatramId, String code) async {
    final r = await _login('student_login_finish', {
      'maatram_id': maatramId,
      'code': code,
    });
    if (r['status'] != 'ok') {
      throw AuthException(switch (r['status']) {
        'wrong_code' =>
          'That code is wrong or has expired. Check it or ask for a new one.',
        'too_many' => 'Too many wrong codes. Please try again in 15 minutes.',
        _ => 'The code could not be checked just now. Please try again.',
      });
    }
    final session = r['session'] as Map<String, dynamic>;
    await _client.auth.setSession(
      session['refresh_token'] as String,
      accessToken: session['access_token'] as String,
    );
    await _link(maatramId);
  }

  /// These two wait for the email service, so they get more time.
  Future<Map<String, dynamic>> _login(
    String function,
    Map<String, dynamic> params,
  ) async =>
      await _client
              .rpc(function, params: params)
              .timeout(const Duration(seconds: 35))
          as Map<String, dynamic>;

  /// Emails a one-time code to an address the student typed.
  Future<void> sendCode(String email) =>
      _client.auth.signInWithOtp(email: email);

  /// Checks a code sent by [sendCode], then connects this account to the student
  /// record.
  Future<void> verifyCode({
    required String maatramId,
    required String email,
    required String code,
  }) async {
    await _client.auth.verifyOTP(
      type: OtpType.email,
      email: email,
      token: code,
    );
    await _link(maatramId);
  }

  Future<void> _link(String maatramId) async {
    try {
      await _client.rpc('link_student', params: {'maatram_id': maatramId});
    } catch (_) {
      // The code was right but this ID can't be used: don't stay half signed in.
      await signOut();
      rethrow;
    }
    await refresh();
    scanned = null;
  }

  // ------------------------------------------------------- contact details

  Future<void> updatePhone(String phone) async {
    await _client.rpc('update_my_phone', params: {'phone': phone});
    await refresh();
  }

  /// Sends a code to the new address. The email changes only once it is entered.
  Future<void> startEmailChange(String email) async {
    final free = await _client.rpc('email_available', params: {'email': email});
    if (free != true) {
      throw const AuthException(
        'This email is already used by another account.',
      );
    }
    await _client.auth.updateUser(UserAttributes(email: email));
  }

  /// Returns true once the change is complete. Projects with "Secure email
  /// change" also send a code to the current address: call again with that
  /// address after the first call returns false.
  Future<bool> confirmEmailChange({
    required String newEmail,
    required String sentTo,
    required String code,
  }) async {
    final r = await _client.auth.verifyOTP(
      type: OtpType.emailChange,
      email: sentTo,
      token: code,
    );
    // Accepted, but the other address still has to confirm.
    if (r.session == null) return false;
    final now = (await _client.auth.getUser()).user?.email?.toLowerCase();
    if (now != newEmail.toLowerCase()) return false;
    await refresh();
    return true;
  }

  Future<void> _afterSignIn() async {
    if (_pending.isNotEmpty && _pendingEmail == user?.email?.toLowerCase()) {
      try {
        await upload(_pending);
        _pending = {};
      } catch (e) {
        // The account itself is fine: the account screen shows the missing ID
        // and offers the upload again.
        debugPrint('Registration files not uploaded: $e');
      }
    }
    await refresh();
  }

  SupabaseClient get client => _client;

  Future<void> signOut() async {
    await PushService.I.clearToken();
    if (signedIn) await _client.auth.signOut(scope: SignOutScope.local);
    profile = null;
    volunteerLink = null;
    Live.I.stop();
    notifyListeners();
  }

  Future<void> refresh() async {
    final id = user?.id;
    if (id == null) return;
    // Someone else logged in over a saved login: drop the other account's data.
    if (profile != null && profile!.id != id) {
      profile = null;
      volunteerLink = null;
      Live.I.stop();
      unawaited(PushService.I.clearNativeNotifications());
    }
    profile = Profile.fromRow(
      await _client.from('profiles').select().eq('id', id).single(),
    );
    if (!isAdmin) {
      try {
        final raw = await _client.rpc('my_volunteer_link', params: const {});
        volunteerLink = raw is Map && raw['id'] != null
            ? VolunteerLink.fromJson(Map<String, dynamic>.from(raw))
            : null;
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202' && e.code != 'PGRST205' && e.code != '42P01') {
          rethrow;
        }
        volunteerLink = null;
      }
    } else {
      volunteerLink = null;
    }
    if (isAdmin || profile!.verification == Verification.approved) {
      await Live.I.load(isAdmin: isAdmin);
    } else {
      Live.I.stop();
    }
    if (!isAdmin) {
      unawaited(PushService.I.syncSession());
    }
    notifyListeners();
  }

  /// Stores [files] privately and links them to the signed-in profile.
  Future<void> upload(PendingFiles files) async {
    final id = user!.id;
    final paths = <String, String>{};
    for (final MapEntry(key: column, value: f) in files.entries) {
      final path =
          '$id/${column}_${DateTime.now().millisecondsSinceEpoch}.${f.ext}';
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            f.bytes,
            fileOptions: FileOptions(contentType: f.contentType),
          );
      paths[column] = path;
    }
    await _client.from('profiles').update(paths).eq('id', id);
  }

  // ------------------------------------------------------------ admin only
  // (also enforced by the database, whatever the app does)

  Future<List<Profile>> pendingVolunteers() async {
    final rows = await _client
        .from('profiles')
        .select()
        .eq('role', 'volunteer')
        .eq('verification', 'pending')
        .order('created_at', ascending: true);
    return [for (final r in rows) Profile.fromRow(r)];
  }

  Future<void> review(String id, {required bool approve, String note = ''}) =>
      _client.rpc(
        'review_volunteer',
        params: {'volunteer': id, 'approve': approve, 'note': note},
      );

  /// A link to a private file that stops working after five minutes.
  Future<String> fileUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 300);

  /// Uploads an ID proof to private storage and submits a one-time volunteer
  /// identity link request via `request_volunteer_link`.
  Future<VolunteerLink> requestVolunteerLink({
    required String maatramId,
    required UploadFile idProof,
  }) async {
    final id = user!.id;
    final cleanId = asMaatramId(maatramId) ?? maatramId.trim().toUpperCase();
    final path =
        '$id/link_${DateTime.now().millisecondsSinceEpoch}.${idProof.ext}';
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          idProof.bytes,
          fileOptions: FileOptions(contentType: idProof.contentType),
        );
    final raw = await _client.rpc(
      'request_volunteer_link',
      params: {'maatram_id': cleanId, 'id_doc_path': path},
    );
    final link = VolunteerLink.fromJson(
      Map<String, dynamic>.from(raw as Map),
    );
    volunteerLink = link;
    notifyListeners();
    return link;
  }

  Future<List<VolunteerLink>> volunteerLinkRequests() async {
    try {
      final raw = await _client.rpc(
        'admin_volunteer_link_requests',
        params: const {},
      );
      final list = raw as List? ?? const [];
      return [
        for (final item in list)
          VolunteerLink.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && e.code != 'PGRST205' && e.code != '42P01') {
        rethrow;
      }
      return const <VolunteerLink>[];
    }
  }

  Future<void> reviewVolunteerLink(
    int linkId, {
    required bool approve,
    required int expectedRevision,
    required bool confirmedIdentity,
    String note = '',
  }) => _client.rpc(
    'admin_review_volunteer_link',
    params: {
      'link_id': linkId,
      'approve': approve,
      'expected_revision': expectedRevision,
      'confirmed_identity': confirmedIdentity,
      'note': note,
    },
  );

  Future<void> revokeVolunteerLink(
    int linkId, {
    required String reason,
    required int expectedRevision,
  }) => _client.rpc(
    'admin_revoke_volunteer_link',
    params: {
      'link_id': linkId,
      'reason': reason,
      'expected_revision': expectedRevision,
    },
  );
}

const _offline =
    "Couldn't reach the server. Check your internet connection and try again.";

/// Plain-language message for a failed account request.
String accountError(Object e) => switch (e) {
  AuthRetryableFetchException() => _offline,
  AuthException(code: 'invalid_credentials') =>
    'The email or password is incorrect.',
  AuthException(code: 'email_not_confirmed') =>
    'Please confirm your email first, using the link we sent you.',
  AuthException(code: 'user_already_exists' || 'email_exists') =>
    'An account with this email already exists. Please sign in.',
  AuthException(code: 'over_email_send_rate_limit') =>
    'Too many emails were sent. Please wait a while and try again.',
  AuthException(code: 'otp_expired') =>
    'That code is wrong or has expired. Check it or ask for a new one.',
  AuthException(code: 'over_request_rate_limit') =>
    'Too many attempts. Please wait a minute and try again.',
  AuthException(:final message) => message,
  PostgrestException(code: 'PGRST202' || 'PGRST205' || '42P01') =>
    'The database is not set up yet (run the files in supabase/migrations).',
  PostgrestException(:final message) => message,
  FormatException(:final message) => message,
  TimeoutException() => _offline,
  StorageException(:final message) => 'Upload failed: $message',
  _ =>
    '$e'.contains('SocketException') || '$e'.contains('ClientException')
        ? _offline
        : 'Something went wrong: $e',
};

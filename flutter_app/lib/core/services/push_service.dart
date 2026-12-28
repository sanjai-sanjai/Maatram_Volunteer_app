import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../backend/auth_store.dart';
import '../backend/live.dart';
import '../routing/router.dart' show activeRouter;

/// Background isolate handler for FCM messages received when the Android app
/// is backgrounded or terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase native config (google-services.json) may not be present yet.
  }
}

/// Manages Firebase Cloud Messaging (FCM) initialization, permission requests,
/// Supabase device token registration/refresh/logout cleanup, foreground banners,
/// and tap navigation (including terminated-app launches).
///
/// Safe no-op on Flutter Web, desktop/widget tests, and signed-out demo mode.
class PushService {
  PushService._();
  static final PushService I = PushService._();
  static const _navChannel = MethodChannel('org.maatram/push_nav');

  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  bool _initialized = false;
  bool _firebaseAvailable = false;
  String? _lastToken;
  String? _pendingInitialRoute;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Resolves the in-app GoRouter path for an FCM notification payload.
  static String routeFromData(Map<String, dynamic> data) {
    final link = data['link']?.toString().trim() ?? '';
    if (link.startsWith('/')) return link;
    final eventId = data['event_id']?.toString().trim() ?? '';
    if (eventId.isNotEmpty) return '/opportunities/$eventId';
    return '/notifications';
  }

  /// Returns and clears any route queued from a terminated-app notification tap.
  String? consumePendingRoute() {
    final next = _pendingInitialRoute;
    _pendingInitialRoute = null;
    return next;
  }

  /// Initializes Firebase Messaging on supported Android builds.
  /// Never throws if `google-services.json` is missing or on Web/tests.
  Future<void> initialize() async {
    if (_initialized || !isSupportedPlatform) return;
    _initialized = true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final fbProjectId = Firebase.app().options.projectId;
      if (supabaseUrl.contains('dvvqjmexpxpmpvoijidn') &&
          fbProjectId != 'maatram-volunteer-production') {
        _firebaseAvailable = false;
        debugPrint(
          'FCM blocked: production Supabase cannot use Firebase project "$fbProjectId".',
        );
        return;
      }
      if (supabaseUrl.contains('sxmgpbapzmxisbrazxhx') &&
          fbProjectId != 'maatram-volunteer-test') {
        _firebaseAvailable = false;
        debugPrint(
          'FCM blocked: test Supabase cannot use Firebase project "$fbProjectId".',
        );
        return;
      }
      _firebaseAvailable = true;
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      _onMessageSub = FirebaseMessaging.onMessage.listen(_handleForeground);
      _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(_handleTap);

      _navChannel.setMethodCallHandler((call) async {
        if (call.method == 'onLink') {
          final link = call.arguments?.toString() ?? '';
          if (link.startsWith('/')) {
            _navigate(link);
          }
        }
      });

      try {
        final nativeInitial = await _navChannel.invokeMethod<String>(
          'consumeInitialLink',
        );
        if (nativeInitial != null && nativeInitial.startsWith('/')) {
          _navigate(nativeInitial);
        }
      } catch (_) {}

      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        _handleTap(initial);
      }
    } catch (e) {
      _firebaseAvailable = false;
      debugPrint('FCM disabled until Firebase is configured: $e');
    }
  }

  void _handleForeground(RemoteMessage message) {
    if (Live.on && message.data['type'] == 'count_sync') {
      final eid = message.data['event_id']?.toString() ?? '';
      final confirmed = int.tryParse(
        message.data['confirmed_count']?.toString() ?? '',
      );
      final cap = int.tryParse(message.data['capacity']?.toString() ?? '');
      final ver = int.tryParse(
        message.data['count_version']?.toString() ?? '',
      );
      if (eid.isNotEmpty && confirmed != null && cap != null && ver != null) {
        Live.I.applyCountUpdate(
          eid,
          confirmedCount: confirmed,
          capacity: cap,
          cancelled: message.data['cancelled']?.toString() == 'true',
          countVersion: ver,
        );
      }
      return;
    }
    if (Live.on) {
      Live.I.refresh();
    }
    final title = message.notification?.title ?? 'New Volunteering Update';
    final body = message.notification?.body ?? '';
    final label = body.isNotEmpty ? '$title — $body' : title;
    final target = routeFromData(message.data);
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => activeRouter?.go(target),
        ),
      ),
    );
  }

  void _handleTap(RemoteMessage message) {
    _navigate(routeFromData(message.data));
  }

  void _navigate(String target) {
    final router = activeRouter;
    if (router != null) {
      router.go(target);
    } else {
      _pendingInitialRoute = target;
    }
  }

  /// Requests notification permission (Android 13+), fetches the current FCM
  /// token, registers it with Supabase via `register_push_token`, and listens
  /// for token rotation.
  Future<void> syncSession() async {
    if (!isSupportedPlatform || !AuthStore.I.signedIn) return;
    if (!_initialized) await initialize();
    if (!_firebaseAvailable) return;

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _registerToken(token);
      }

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        if (newToken.isNotEmpty && AuthStore.I.signedIn) {
          _registerToken(newToken);
        }
      });
    } catch (e) {
      debugPrint('FCM session sync skipped: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    _lastToken = token;
    await AuthStore.I.client.rpc(
      'register_push_token',
      params: {'p_token': token, 'p_platform': 'android'},
    );
  }

  /// Deactivates the current device token in Supabase before signing out and
  /// deletes the local FCM registration token.
  Future<void> clearToken() async {
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    if (!isSupportedPlatform || !_firebaseAvailable) {
      _lastToken = null;
      return;
    }
    try {
      final token = _lastToken ?? await FirebaseMessaging.instance.getToken();
      if (AuthStore.I.signedIn) {
        await AuthStore.I.client.rpc(
          'unregister_push_token',
          params: {'p_token': token},
        );
      }
      await FirebaseMessaging.instance.deleteToken();
      await clearNativeNotifications();
    } catch (_) {
      // Best-effort cleanup; never block signOut when offline.
    } finally {
      _lastToken = null;
    }
  }

  /// Clears displayed Android tray notifications and cached FCM count versions
  /// on logout or account switch.
  Future<void> clearNativeNotifications() async {
    if (!isSupportedPlatform) return;
    try {
      await _navChannel.invokeMethod<void>('clearNotifications');
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();
  }
}

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'app.dart';
import 'core/backend/auth_store.dart';
import 'core/data/mock_data.dart';
import 'core/routing/router.dart' show AppErrorView;
import 'core/services/push_service.dart';
import 'features/onboarding/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web: clean URLs (/admin/reports), same as before. No-op on phones.
  usePathUrlStrategy();
  // Pages opened on top of another also update the address bar (refresh/share).
  GoRouter.optionURLReflectsImperativeAPIs = true;
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  // Root errorComponent equivalent: a crashing page shows a recoverable error view.
  ErrorWidget.builder = (details) => AppErrorView(details: details);
  final loaded = _load();
  // The splash video needs none of it, so it starts at once and waits for the
  // rest at its end. A link to another page needs everything first.
  if (PlatformDispatcher.instance.defaultRouteName == '/') {
    SplashScreen.ready = loaded;
  } else {
    await loaded;
  }
  runApp(const MaatramApp());
}

Future<void> _load() async {
  await MockData.load();
  await PushService.I.initialize();
  try {
    await AuthStore.start();
  } catch (e, st) {
    // The sample-data demo still works; sign-in reports that it is unavailable.
    FlutterError.reportError(
      FlutterErrorDetails(exception: e, stack: st, library: 'accounts'),
    );
  }
}

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'app.dart';
import 'core/backend/auth_store.dart';
import 'core/data/mock_data.dart';
import 'core/routing/router.dart' show AppErrorView;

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
  await MockData.load();
  try {
    await AuthStore.start();
  } catch (e, st) {
    // The sample-data demo still works; sign-in reports that it is unavailable.
    FlutterError.reportError(
      FlutterErrorDetails(exception: e, stack: st, library: 'accounts'),
    );
  }
  runApp(const MaatramApp());
}

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/routing/router.dart';
import 'core/services/push_service.dart';
import 'core/state/admin_state.dart';
import 'core/state/maatram_state.dart';
import 'core/theme/tokens.dart';

class MaatramApp extends StatefulWidget {
  const MaatramApp({super.key, this.initialLocation = '/'});
  final String initialLocation;

  @override
  State<MaatramApp> createState() => _MaatramAppState();
}

class _MaatramAppState extends State<MaatramApp> {
  late final GoRouter _router = buildRouter(
    initialLocation:
        PushService.I.consumePendingRoute() ?? widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SessionStore()),
        ChangeNotifierProvider(create: (_) => MaatramState()),
        // `/admin` layout provider (AdminState.tsx); session-scoped like sessionStorage.
        ChangeNotifierProvider(create: (_) => AdminState()),
      ],
      child: MaterialApp.router(
        title: 'Maatram Volunteer Quest',
        scaffoldMessengerKey: PushService.I.messengerKey,
        debugShowCheckedModeBanner: false,
        routerConfig: _router,
        scrollBehavior: const MaatramScrollBehavior(),
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: MqFonts.poppins,
          // CSS text has no tracking by default; Material 3 adds 0.1–0.5px.
          textTheme: _noTracking,
          scaffoldBackgroundColor: MqColors.white,
          colorScheme: ColorScheme.fromSeed(
            seedColor: MqColors.yellow,
            primary: MqColors.yellow,
            onPrimary: MqColors.ink,
          ),
          textSelectionTheme: const TextSelectionThemeData(
            selectionColor: MqColors.yellowSoft,
            cursorColor: MqColors.ink,
          ),
          splashFactory: InkRipple.splashFactory,
        ),
      ),
    );
  }
}

const _zero = TextStyle(letterSpacing: 0);
const _noTracking = TextTheme(
  displayLarge: _zero,
  displayMedium: _zero,
  displaySmall: _zero,
  headlineLarge: _zero,
  headlineMedium: _zero,
  headlineSmall: _zero,
  titleLarge: _zero,
  titleMedium: _zero,
  titleSmall: _zero,
  bodyLarge: _zero,
  bodyMedium: _zero,
  bodySmall: _zero,
  labelLarge: _zero,
  labelMedium: _zero,
  labelSmall: _zero,
);

/// Web-like scrolling: no Android 12+ stretch effect (which visibly squashes
/// and expands page content at the scroll edges) and no glow — scrolling
/// simply stops at the top/bottom, matching the React app in a browser.
class MaatramScrollBehavior extends MaterialScrollBehavior {
  const MaatramScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}

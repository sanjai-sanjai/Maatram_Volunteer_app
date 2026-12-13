import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/dashboard_screen.dart';
import '../../features/onboarding/login_screen.dart';
import '../../features/onboarding/splash_screen.dart';
import '../../features/onboarding/verification_screen.dart';
import '../../features/onboarding/verified_screen.dart';
import '../../features/onboarding/welcome_screen.dart';
import '../../features/registration/register_basic_screen.dart';
import '../../features/registration/register_submitted_screen.dart';
import '../../features/registration/register_volunteer_screen.dart';
import 'route_table.dart';

/// Same URL paths as the TanStack file routes.
/// The live router, used by [AppErrorView] (which renders outside any route).
GoRouter? activeRouter;

GoRouter buildRouter({String initialLocation = '/'}) {
  return activeRouter = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(
        path: '/verification',
        builder: (c, s) => const VerificationScreen(),
      ),
      GoRoute(path: '/verified', builder: (c, s) => const VerifiedScreen()),
      GoRoute(
        path: '/register/basic',
        builder: (c, s) => const RegisterBasicScreen(),
      ),
      GoRoute(
        path: '/register/volunteer',
        builder: (c, s) => const RegisterVolunteerScreen(),
      ),
      GoRoute(
        path: '/register/submitted',
        builder: (c, s) => const RegisterSubmittedScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (c, s) => DashboardScreen(query: s.uri.queryParameters),
      ),
      ...featureRoutes,
    ],
    errorBuilder: (context, state) => const NotFoundScreen(),
  );
}

/// Port of the root `NotFoundComponent`.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '404',
                style: TextStyle(fontSize: 72, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              const Text(
                'Page not found',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                "The page you're looking for doesn't exist or has been moved.",
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.go('/'),
                child: const Text('Go home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Port of the root `ErrorComponent`: replaces a widget subtree whose build
/// threw (installed as [ErrorWidget.builder] in `main.dart`). The error itself
/// is still reported through [FlutterError.onError], like `console.error`.
class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key, required this.details});
  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "This page didn't load",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Something went wrong on our end. You can try refreshing or head back home.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      // router.invalidate() + reset(): rebuild the current route.
                      onPressed: () => activeRouter?.refresh(),
                      child: const Text('Try again'),
                    ),
                    OutlinedButton(
                      onPressed: () => activeRouter?.go('/'),
                      child: const Text('Go home'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

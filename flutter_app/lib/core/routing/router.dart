import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/account_screen.dart';
import '../../features/account/admin_signups_screen.dart';
import '../../features/account/sign_in_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/onboarding/login_screen.dart';
import '../../features/onboarding/otp_screen.dart';
import '../../features/onboarding/splash_screen.dart';
import '../../features/onboarding/verification_screen.dart';
import '../../features/onboarding/verified_screen.dart';
import '../../features/onboarding/welcome_screen.dart';
import '../../features/registration/register_basic_screen.dart';
import '../../features/registration/register_submitted_screen.dart';
import '../../features/registration/register_volunteer_screen.dart';
import '../backend/auth_store.dart';
import '../utils/maatram_id.dart';
import 'route_table.dart';

/// Same URL paths as the TanStack file routes.
/// The live router, used by [AppErrorView] (which renders outside any route).
GoRouter? activeRouter;

/// Only admins open /admin, and account pages need a login. Signed-out visitors
/// still see the sample-data demo. Every opening of the app goes splash video →
/// "Continue as" → login, even with a saved login (see [SavedLogin]). This only
/// decides which page to show; real data is protected by the database rules.
String? accountRedirect(String path) {
  final auth = AuthStore.I;
  if (!auth.signedIn) {
    return path == '/account' || path == '/admin/signups' ? '/sign-in' : null;
  }
  // Going back to a finished login must not email another code.
  if ((path == '/verification' || path == '/otp') && auth.scanned == null) {
    return '/login';
  }
  if (path.startsWith('/admin') && !auth.isAdmin) return '/account';
  return null;
}

/// The login steps only make sense for a scanned ID.
String? _needsId(BuildContext c, GoRouterState s) =>
    _id(s) == null ? '/login' : null;

String? _id(GoRouterState s) => asMaatramId(s.uri.queryParameters['id']);

GoRouter buildRouter({String initialLocation = '/'}) {
  return activeRouter = GoRouter(
    initialLocation: initialLocation,
    redirect: (c, s) => accountRedirect(s.uri.path),
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (c, s) =>
            SignInScreen(admin: s.uri.queryParameters['as'] == 'admin'),
      ),
      GoRoute(path: '/account', builder: (c, s) => const AccountScreen()),
      GoRoute(
        path: '/admin/signups',
        builder: (c, s) => const AdminSignupsScreen(),
      ),
      GoRoute(path: '/', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(
        path: '/verification',
        redirect: _needsId,
        builder: (c, s) => VerificationScreen(maatramId: _id(s)!),
      ),
      GoRoute(
        path: '/otp',
        redirect: _needsId,
        builder: (c, s) => OtpScreen(
          maatramId: _id(s)!,
          sent: s.uri.queryParameters['sent'] == '1',
        ),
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

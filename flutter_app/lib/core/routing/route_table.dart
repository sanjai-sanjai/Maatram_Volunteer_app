import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../features/admin/admin_dashboard.dart';
import '../../features/admin/admin_manage.dart';
import '../../features/admin/admin_priority_passes.dart';
import '../../features/admin/admin_published.dart';
import '../../features/adventures/adventure_screen.dart';
import '../../features/adventures/adventures.dart';
import '../../features/admin/admin_pulse.dart';
import '../../features/admin/admin_reports.dart';
import '../../features/admin/community/admin_community_dashboard.dart';
import '../../features/admin/community/admin_community_list.dart';

import '../../features/admin/volunteers_screens.dart';
import '../../features/account/admin_signups_screen.dart';
import '../../features/admin/volunteers_ui.dart' show getVolunteer;
import '../backend/live.dart';
import '../../features/admin/admin_wizard.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/community/community_screens.dart';
import '../../features/fund/fund_screens.dart';
import '../../features/impact/impact_screen.dart';
import '../../features/notifications/volunteer_notifications_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/opportunities/opportunity_screens.dart';
import '../state/admin_community_state.dart';
import 'router.dart' show NotFoundScreen;

/// Routes for features migrated after the onboarding flow. Each feature adds
/// its GoRoutes here as it is migrated (see docs/FEATURE_CHECKLIST.md).
final List<RouteBase> featureRoutes = [
  // 3D Volunteer Adventures; the ones still being made have no page yet.
  GoRoute(
    path: '/adventures/:id',
    builder: (c, s) {
      final a = adventureById(s.pathParameters['id']);
      return a == null || !a.live
          ? const NotFoundScreen()
          : AdventureScreen(adventure: a);
    },
  ),
  GoRoute(
    path: '/admin/priority-passes',
    builder: (c, s) => const AdminPriorityPassesScreen(),
  ),
  // Opportunities (src/routes/explore.tsx, opportunities.*.tsx)
  GoRoute(path: '/explore', builder: (c, s) => const OpportunitiesScreen()),
  GoRoute(
    path: '/opportunities',
    builder: (c, s) => const OpportunitiesScreen(),
  ),
  GoRoute(
    path: '/opportunities/:id',
    builder: (c, s) => DetailsScreen(id: s.pathParameters['id']!),
  ),
  GoRoute(
    path: '/opportunities/:id/guide',
    builder: (c, s) => GuideScreen(id: s.pathParameters['id']!),
  ),
  // Communities (src/routes/community.tsx, community_.$communityId.tsx)
  GoRoute(path: '/community', builder: (c, s) => const CommunitiesScreen()),
  GoRoute(
    path: '/community/:communityId',
    builder: (c, s) => CommunityScreen(id: s.pathParameters['communityId']!),
  ),
  // src/routes/community_.$communityId_.chat.tsx (?tab=action|assigned, ?student=)
  GoRoute(
    path: '/community/:communityId/chat',
    builder: (c, s) => ChatScreen(
      key: ValueKey(s.uri.toString()),
      id: s.pathParameters['communityId']!,
      tab: s.uri.queryParameters['tab'],
      student: s.uri.queryParameters['student'],
    ),
  ),
  // src/routes/fund-request.tsx, fund-request_.success.tsx
  GoRoute(
    path: '/fund-request',
    builder: (c, s) => FundScreen(eventId: s.uri.queryParameters['event']),
  ),
  GoRoute(
    path: '/fund-request/success',
    builder: (c, s) =>
        FundSuccessScreen(eventId: s.uri.queryParameters['event']),
  ),
  // src/routes/impact.tsx
  GoRoute(path: '/impact', builder: (c, s) => const ImpactScreen()),
  // src/routes/profile.tsx
  GoRoute(path: '/profile', builder: (c, s) => const ProfileScreen()),
  // ---------------------------------------------------------------- admin
  // src/routes/admin.index.tsx
  GoRoute(path: '/admin', builder: (c, s) => const AdminDashboard()),
  // src/routes/admin.manage.$section.tsx (beforeLoad redirects + notFound)
  GoRoute(
    path: '/admin/manage/:section',
    redirect: (c, s) => switch (s.pathParameters['section']) {
      'reports' => '/admin/reports',
      'volunteers' => '/admin/volunteers',
      'communities' => '/admin/communities',
      _ => null,
    },
    builder: (c, s) {
      final section = s.pathParameters['section']!;
      if (!adminManageSections.containsKey(section)) {
        return const NotFoundScreen();
      }
      return AdminManageScreen(
        key: ValueKey(s.uri.toString()),
        section: section,
        item: s.uri.queryParameters['item'],
      );
    },
  ),
  // src/routes/admin.opportunities.new.{index,guide,review}.tsx, .published.tsx
  GoRoute(
    path: '/admin/opportunities/new',
    builder: (c, s) => EventDetailsScreen(
      key: ValueKey(s.uri.toString()),
      focus: s.uri.queryParameters['focus'],
    ),
  ),
  GoRoute(
    path: '/admin/opportunities/new/guide',
    builder: (c, s) => const EventGuideScreen(),
  ),
  GoRoute(
    path: '/admin/opportunities/new/review',
    builder: (c, s) => const ReviewPublishScreen(),
  ),
  GoRoute(
    path: '/admin/opportunities/published',
    builder: (c, s) => const PublishedScreen(),
  ),
  // src/routes/admin.pulse.{index,targeting,success}.tsx (validateSearch defaults)
  GoRoute(path: '/admin/pulse', builder: (c, s) => const PulseScreen()),
  GoRoute(
    path: '/admin/pulse/targeting',
    builder: (c, s) => PulseTargetingScreen(
      key: ValueKey(s.uri.toString()),
      eventId: s.uri.queryParameters['event'] ?? (Live.on ? '' : 'palm-seeds'),
    ),
  ),
  GoRoute(
    path: '/admin/pulse/success',
    builder: (c, s) {
      final t = int.tryParse(s.uri.queryParameters['tier'] ?? '');
      return PulseSuccessScreen(
        key: ValueKey(s.uri.toString()),
        eventId: s.uri.queryParameters['event'] ?? (Live.on ? '' : 'palm-seeds'),
        tier: const [1, 2, 3].contains(t) ? t! : 1,
      );
    },
  ),
  // src/routes/admin.reports.tsx
  GoRoute(path: '/admin/reports', builder: (c, s) => const ReportsScreen()),
  // src/routes/admin.volunteers.{index,review.$id,$id}.tsx (loader → notFound)
  GoRoute(
    path: '/admin/volunteers',
    builder: (c, s) {
      final t = s.uri.queryParameters['tab'];
      return VolunteersScreen(
        tab: volunteerTabs.contains(t) ? t! : 'verification',
      );
    },
  ),
  GoRoute(
    path: '/admin/volunteers/review/:id',
    builder: (c, s) {
      if (Live.on) return const AdminSignupsScreen();
      final v = getVolunteer(s.pathParameters['id']!);
      return v == null
          ? const NotFoundScreen()
          : VolunteerReviewScreen(key: ValueKey(v['id']), v: v);
    },
  ),
  GoRoute(
    path: '/notifications',
    builder: (c, s) => const VolunteerNotificationsScreen(),
  ),
  GoRoute(
    path: '/admin/volunteers/:id',
    builder: (c, s) {
      final id = s.pathParameters['id']!;
      if (Live.on) return LiveVolunteerProfile(key: ValueKey(id), id: id);
      final v = getVolunteer(id);
      return v == null
          ? const NotFoundScreen()
          : VolunteerProfileScreen(key: ValueKey(v['id']), v: v);
    },
  ),
  // src/routes/admin.communities.index.tsx / admin.community.$communityId.tsx —
  // each route wraps its own AdminCommunityProvider (fresh session state).
  GoRoute(
    path: '/admin/communities',
    builder: (c, s) => ChangeNotifierProvider(
      create: (_) => AdminCommunityState(),
      child: const AdminCommunityListScreen(),
    ),
  ),
  GoRoute(
    path: '/admin/community/:communityId',
    builder: (c, s) => ChangeNotifierProvider(
      key: ValueKey(s.pathParameters['communityId']),
      create: (_) => AdminCommunityState(
        initialCommunityId: s.pathParameters['communityId']!,
        view:
            const {
              'attendance',
              'proofs',
              'funds',
              'feedback',
            }.contains(s.uri.queryParameters['view'])
            ? s.uri.queryParameters['view']
            : null,
      ),
      child: const AdminCommunityDashboard(),
    ),
  ),
];

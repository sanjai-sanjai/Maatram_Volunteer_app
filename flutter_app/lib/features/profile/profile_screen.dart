import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';
import '../opportunities/fair_turn.dart' show TrustLadder;
import 'edit_profile.dart';

/// Port of `profile-screen.tsx` (`/profile`), styled from `src/styles/profile.css`.

const _danger = Color(0xFFC33131);
const _amber = Color(0xFFD97706);
const _amberDark = Color(0xFFB45309);
const _brown = Color(0xFF713F12);
const _slate = Color(0xFF1E293B);
const _slate900 = Color(0xFF0F172A);

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.ink,
  double? height,
}) => mqText(size: size, weight: weight, color: color, height: height);

const _recentActivity = [
  ('Palm Seeds Plantation', 'Nov 02, 2026', '3 hrs', 'palm-team.jpg'),
  ('School Visit – Govt. Middle School', 'Oct 14, 2026', '5 hrs', 'school.jpg'),
  (
    'Physical Verification – Admissions',
    'Oct 28, 2026',
    '8 hrs',
    'verification-team.jpg',
  ),
];

const _achievements = [
  ('10 Hours Club', 'Completed your first 10 volunteer hours.'),
  ('Eco Warrior', 'Recognized for a greener environment.'),
  ('Education Supporter', 'Supported students and their education.'),
];

const _certificates = [
  ('Palm Seeds Plantation', 'Volunteer participation · Nov 02, Chennai'),
  ('Physical Verification', 'Community service · Oct 28, Coimbatore'),
];

final _confetti = List.generate(30, (i) {
  const colors = [
    Color(0xFFFEC802),
    Color(0xFFFFD000),
    Color(0xFF20B83A),
    Color(0xFFFF8A00),
    Color(0xFF2B4EBC),
    Color(0xFFE53935),
  ];
  final angle = (i / 30) * math.pi * 2;
  final dist = 95 + (i % 5) * 30.0;
  return ConfettiPiece(
    tx: math.cos(angle) * dist,
    ty: math.sin(angle) * dist - 26,
    rot: ((i * 47) % 360).toDouble(),
    delay: (i % 7) * 0.035,
    color: colors[i % colors.length],
    w: 6 + (i % 3) * 3.0,
    h: 10 + (i % 4) * 3.0,
  );
});

enum _Dialog { menu, notifications, privacy, about }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _available = !Live.on || MockData.I.student['available'] == true;
  String _tab = 'activity';

  Future<void> _toggleAvailable() async {
    final turningOn = !_available;
    setState(() => _available = turningOn);
    if (Live.on) {
      final ok = await attempt(
        context,
        () => Live.I.change('set_available', {'available': turningOn}),
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _available = !turningOn);
        return;
      }
    }
    if (turningOn) _celebrate();
  }

  Future<void> _celebrate() async {
    final prefs = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (ctx, _, _) => const _CelebrateDialog(),
    );
    if (prefs == true && mounted) _open(_Dialog.notifications);
  }

  void _open(_Dialog d) {
    if (d == _Dialog.notifications) markNotificationsRead(context);
    final title = switch (d) {
      _Dialog.menu => 'Menu',
      _Dialog.notifications => 'Notifications',
      _Dialog.privacy => 'Privacy & Security',
      _Dialog.about => 'About Maatram',
    };
    showMaModal<void>(
      context,
      title: title,
      builder: (ctx) {
        Widget para(String s) => Text(s, style: _t(12, height: 1.5));
        final body = <Widget>[
          Text(title, style: _t(20, weight: FontWeight.w800)),
          const SizedBox(height: 8),
        ];
        switch (d) {
          case _Dialog.menu:
            body.add(para('Quick links'));
            body.add(const SizedBox(height: 10));
            for (final (label, to) in const [
              ('Home', '/dashboard'),
              ('Explore Opportunities', '/explore'),
              ('My Communities', '/community'),
              ('Impact Arena', '/impact'),
              ('Fund Request', '/fund-request'),
            ]) {
              body.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: MqColors.surfaceWarm,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        navTo(context, to);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Text(
                          label,
                          style: _t(13, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
          case _Dialog.notifications:
            final notes = MockData.I.mock['mockNotifications'] as List;
            if (notes.isEmpty) body.add(para('Nothing new yet.'));
            for (final note in notes) {
              body.add(
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: MqColors.borderSoft),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Lucide(
                          'BellDot',
                          size: 16,
                          color: MqColors.gold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('$note', style: _t(12, height: 1.5)),
                      ),
                    ],
                  ),
                ),
              );
            }
          case _Dialog.privacy:
            body.add(
              para(
                'Your name and photo are visible only to event coordinators. On the Impact leaderboard you appear as an anonymous volunteer number.',
              ),
            );
          case _Dialog.about:
            body.add(
              para(
                'Maatram Foundation connects student volunteers with schools and communities — guiding students, creating opportunities and building a brighter future.',
              ),
            );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: body,
        );
      },
    );
  }

  Widget _sectionTitle(
    String text, {
    EdgeInsets margin = const EdgeInsets.fromLTRB(0, 22, 0, 12),
  }) => Padding(
    padding: margin,
    child: Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: MqColors.yellow,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            style: _t(16, weight: FontWeight.w800, color: _slate900),
          ),
        ),
      ],
    ),
  );

  Widget _pillButton({
    required Widget child,
    required VoidCallback onTap,
    String? label,
  }) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: MqColors.surface,
      shape: const StadiumBorder(
        side: BorderSide(color: MqColors.border, width: 1.5),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: DefaultTextStyle.merge(
            style: _t(11, weight: FontWeight.w700),
            child: child,
          ),
        ),
      ),
    ),
  );

  Widget _circleIcon(
    String icon,
    String label,
    VoidCallback onTap, {
    bool dot = false,
  }) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: MqColors.surface,
          shape: BoxShape.circle,
          boxShadow: MqShadows.xs,
        ),
        child: Stack(
          children: [
            Center(child: Lucide(icon, size: 19)),
            if (dot)
              Positioned(
                top: 7,
                right: 9,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _danger,
                    shape: BoxShape.circle,
                    border: Border.all(color: MqColors.surface, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Rebuild when the database data is refreshed.
    context.watch<MaatramState>();
    final s = MockData.I.student;
    final dash = MockData.I.dashboard;
    final narrow = MediaQuery.sizeOf(context).width <= 360;
    final stats = [
      (
        'CalendarDays',
        dash[Live.on ? 'contributed' : 'opportunities'],
        'Events Participated',
      ),
      ('Clock3', dash['volunteerHours'], 'Volunteer Hours'),
      (
        'HeartHandshake',
        Live.on
            ? jsonList(Live.I.snapshot['certificates']).length
            : dash['contributed'],
        Live.on ? 'Thank You Notes' : 'Volunteering Contributed',
      ),
      ('ChartNoAxesColumnIncreasing', dash['impactPoints'], 'Impact Points'),
    ];
    return MaPage(
      active: 'Profile',
      padding: EdgeInsets.fromLTRB(
        narrow ? 12 : 16,
        24 + MediaQuery.paddingOf(context).top,
        narrow ? 12 : 16,
        140 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        // header
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(
            children: [
              _circleIcon('Menu', 'Open menu', () => _open(_Dialog.menu)),
              Expanded(
                child: Center(
                  child: Image.asset(
                    a('brand/maatram-foundation-logo.png'),
                    height: 42,
                    fit: BoxFit.contain,
                    semanticLabel: 'Maatram Foundation',
                  ),
                ),
              ),
              _circleIcon(
                'Bell',
                'Notifications',
                () => _open(_Dialog.notifications),
                dot: hasUnread(),
              ),
            ],
          ),
        ),
        // identity
        Semantics(
          label: 'Volunteer identity',
          container: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: narrow ? 84 : 90,
                      height: narrow ? 84 : 90,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: MqColors.yellow, width: 3),
                        boxShadow: [
                          cssShadow(0, 4, 12, rgba(217, 154, 0, 0.28)),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          a(
                            Live.on
                                ? 'dashboard/avatar-generic.png'
                                : 'dashboard/student-avatar-clean.jpg',
                          ),
                          fit: BoxFit.cover,
                          semanticLabel: 'Portrait of ${s['firstName']}',
                        ),
                      ),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Semantics(
                        button: true,
                        label: 'Edit phone number and email',
                        child: Material(
                          color: MqColors.yellow,
                          shape: const CircleBorder(
                            side: BorderSide(color: Colors.white, width: 2.5),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => showEditProfile(context),
                            child: const SizedBox(
                              width: 32,
                              height: 32,
                              child: Center(child: Lucide('Pencil', size: 14)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              Live.on ? '${s['name']}' : '${s['firstName']} R',
                              style: _t(
                                20,
                                weight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _pillButton(
                            onTap: () => showEditProfile(context),
                            child: const Gap([
                              Lucide('Pencil', size: 12),
                              Text('Edit Profile'),
                            ], gap: 5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            '${s['category']} ·',
                            style: _t(12, weight: FontWeight.w700),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: MqColors.yellow,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '${s['maatramId']}',
                              style: _t(
                                11,
                                weight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Lucide(
                              'GraduationCap',
                              size: 14,
                              color: _amberDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${s['college']}',
                              style: _t(11, color: MqColors.navy, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide('MapPin', size: 13, color: _amber),
                              const SizedBox(width: 4),
                              Text(
                                '${s['collegeLocation']}',
                                style: _t(
                                  11,
                                  color: MqColors.navy,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: MqColors.successSoft,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: rgba(16, 185, 129, 0.2),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Lucide(
                                  'CheckCircle2',
                                  size: 12,
                                  color: MqColors.white,
                                  fill: MqColors.success,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Verified Volunteer',
                                  style: _t(
                                    10,
                                    weight: FontWeight.w700,
                                    color: MqColors.successDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // availability
        Semantics(
          label: 'Volunteer availability',
          container: true,
          child: Container(
            margin: const EdgeInsets.only(top: 20),
            padding: const EdgeInsets.all(16),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFF7DF), Color(0xFFFFE9A6)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: rgba(245, 158, 11, 0.2)),
              boxShadow: [cssShadow(0, 3, 12, rgba(217, 154, 0, 0.12))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Image.asset(
                      asset('/src/assets/profile/hand-heart-icon.png'),
                      width: narrow ? 76 : 52,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Volunteer Availability',
                            style: _t(
                              16,
                              weight: FontWeight.w800,
                              color: _slate,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Let Maatram know when you're ready to contribute.",
                            style: _t(11, color: _brown, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Transform.translate(
                      offset: const Offset(8, 0),
                      child: Image.asset(
                        asset('/src/assets/profile/calendar-megaphone.png'),
                        width: narrow ? 124 : 96,
                      ),
                    ),
                  ],
                ),
                Container(
                  margin: const EdgeInsets.only(top: 14),
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: rgba(180, 83, 9, 0.14)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "I'm Available to Volunteer",
                          style: _t(14, weight: FontWeight.w800, color: _slate),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Semantics(
                        toggled: _available,
                        label: 'Available to volunteer',
                        child: GestureDetector(
                          onTap: _toggleAvailable,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 50,
                            height: 28,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: _available
                                  ? MqColors.yellow
                                  : const Color(0xFFCBD5E1),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: AnimatedAlign(
                              duration: const Duration(milliseconds: 200),
                              alignment: _available
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    cssShadow(0, 1, 3, rgba(0, 0, 0, 0.25)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: rgba(255, 255, 255, 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: rgba(245, 158, 11, 0.25)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1.5),
                        child: Lucide('Info', size: 14, color: _amberDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "When enabled, you'll be considered for relevant volunteering opportunities and receive event notifications.",
                          style: _t(
                            10.5,
                            weight: FontWeight.w500,
                            color: _brown,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _sectionTitle('My Volunteer Stats'),
        Semantics(
          label: 'Volunteer statistics',
          container: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            decoration: BoxDecoration(
              color: MqColors.surface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: MqShadows.sm,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (icon, value, label)) in stats.indexed) ...[
                    if (i > 0)
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Color(0xFFF1F5F9),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Center(
                                child: Lucide(icon, size: 17, color: _amber),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$value',
                              style: _t(
                                20,
                                weight: FontWeight.w800,
                                color: MqColors.navy,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 26),
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: _t(
                                  9.5,
                                  weight: FontWeight.w600,
                                  color: MqColors.muted,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        _sectionTitle('My Trust Level'),
        const TrustLadder(),
        _sectionTitle('My Impact at Maatram'),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: MqShadows.sm,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset(
              asset('/src/assets/profile/making-a-real-difference.png'),
              width: double.infinity,
              fit: BoxFit.fitWidth,
              semanticLabel:
                  'Making a Real Difference! Students supported, awareness created and green initiatives at Maatram',
            ),
          ),
        ),
        // tabs
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Row(
            children: [
              for (final (i, (key, icon, label)) in const [
                ('activity', 'CalendarDays', 'My Activity'),
                ('achievements', 'Trophy', 'Achievements'),
                ('certificates', 'FileBadge2', 'Certificates'),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    selected: _tab == key,
                    button: true,
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = key),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _tab == key
                              ? MqColors.yellow
                              : MqColors.surface,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: _tab == key
                              ? [cssShadow(0, 2, 8, rgba(217, 154, 0, 0.25))]
                              : MqShadows.xs,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Lucide(icon, size: 14),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _t(
                                  narrow ? 10 : 11.5,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_tab == 'activity') ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 22, 0, 12),
            child: Row(
              children: [
                Expanded(
                  child: _sectionTitle(
                    'Recent Volunteering',
                    margin: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(width: 10),
                _pillButton(
                  onTap: () => navTo(context, '/impact'),
                  child: const Text('View All →'),
                ),
              ],
            ),
          ),
          Semantics(
            label: 'Recent volunteering',
            container: true,
            child: Column(
              children: [
                for (final (i, (name, date, hours, photo))
                    in (Live.on
                            ? [
                                for (final h in jsonList(
                                  Live.I.snapshot['history'],
                                ).take(5))
                                  (
                                    '${h['event']}',
                                    '${h['date']}',
                                    '${h['hours']} hrs',
                                    '${h['image']}',
                                  ),
                              ]
                            : _recentActivity)
                        .indexed) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: MqColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MqColors.borderSoft),
                      boxShadow: MqShadows.xs,
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: EventPhoto(
                            photo.contains('/')
                                ? photo
                                : '/src/assets/additional/$photo',
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            semanticLabel: name,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: _t(
                                  12.5,
                                  weight: FontWeight.w700,
                                  color: _slate900,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                children: [
                                  _meta('CalendarDays', date),
                                  Text(
                                    '|',
                                    style: _t(
                                      11,
                                      color: const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  _meta('Clock3', hours),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide(
                                'CheckCircle2',
                                size: 12,
                                color: Colors.white,
                                fill: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Completed',
                                style: _t(
                                  10,
                                  weight: FontWeight.w700,
                                  color: const Color(0xFF047857),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_tab == 'achievements')
          _rows('Achievements', 'Trophy', Live.on ? _earned() : _achievements),
        if (_tab == 'certificates')
          _rows(
            'Certificates',
            'FileBadge2',
            Live.on
                ? [
                    for (final c in jsonList(Live.I.snapshot['certificates']))
                      ('${c['event']}', '${c['code']} · ${c['date']}'),
                  ]
                : _certificates,
          ),
        _sectionTitle('Account & Preferences'),
        Semantics(
          label: 'Account and preferences',
          container: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: MqColors.surface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: MqShadows.sm,
            ),
            child: Column(
              children: [
                for (final (i, (icon, label, sub, d)) in const [
                  (
                    'User',
                    'Personal Information',
                    'View and manage your details',
                    null,
                  ),
                  (
                    'Bell',
                    'Notification Preferences',
                    'Choose what updates you want to receive',
                    _Dialog.notifications,
                  ),
                  (
                    'ShieldCheck',
                    'Privacy & Security',
                    'Manage your account and data',
                    _Dialog.privacy,
                  ),
                  (
                    'Info',
                    'About Maatram',
                    'Know more about our mission and work',
                    _Dialog.about,
                  ),
                ].indexed)
                  _accountRow(
                    icon,
                    label,
                    sub,
                    () => d == null ? showEditProfile(context) : _open(d),
                    first: i == 0,
                  ),
                _accountRow(
                  'LogOut',
                  'Logout',
                  null,
                  () => logOut(context),
                  danger: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Badges the recorded hours and activities have earned.
  List<(String, String)> _earned() {
    final hours = MockData.I.dashboard['volunteerHours'] as num;
    final done = {
      ...(MockData.I.student['activities'] as List).cast<String>(),
      for (final h in jsonList(Live.I.snapshot['history'])) '${h['category']}',
    };
    return [
      if (hours >= 10) _achievements[0],
      if (hours >= 50) ('50 Hours Club', 'Completed 50 hours of volunteering.'),
      if (done.any(
        const {'Tree Plantation', 'Beach Clean-up', 'Environment'}.contains,
      ))
        _achievements[1],
      if (done.any(
        const {
          'Tutoring',
          'Mentoring Juniors',
          'Career Guidance Session',
          'Digital Literacy Class',
          'Library Setup',
          'School Visits',
          'Mock Interviews',
        }.contains,
      ))
        _achievements[2],
    ];
  }

  Widget _meta(String icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Lucide(icon, size: 12, color: const Color(0xFF64748B)),
      const SizedBox(width: 4),
      Text(text, style: _t(10.5, color: MqColors.muted)),
    ],
  );

  Widget _rows(
    String label,
    String icon,
    List<(String, String)> items,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Semantics(
      label: label,
      container: true,
      child: Column(
        children: [
          if (items.isEmpty)
            Text(
              'Nothing here yet. Join an opportunity to get started.',
              style: _t(11, color: MqColors.muted),
            ),
          for (final (i, (name, detail)) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MqColors.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: MqShadows.xs,
              ),
              child: Row(
                children: [
                  Lucide(icon, size: 20, color: MqColors.gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: _t(12, weight: FontWeight.w800, height: 1.35),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: _t(10, color: MqColors.muted, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Lucide(
                    'ChevronRight',
                    size: 16,
                    color: MqColors.subtle,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _accountRow(
    String icon,
    String label,
    String? sub,
    VoidCallback onTap, {
    bool first = false,
    bool danger = false,
  }) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: MqColors.borderSoft)),
      ),
      child: Row(
        children: [
          Lucide(icon, size: 21, color: danger ? _danger : MqColors.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: _t(
                    13,
                    weight: FontWeight.w700,
                    color: danger ? _danger : MqColors.ink,
                    height: 1.35,
                  ),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: _t(10, color: MqColors.muted, height: 1.45)),
                ],
              ],
            ),
          ),
          if (!danger) ...[
            const SizedBox(width: 12),
            const Lucide('ChevronRight', size: 17, color: MqColors.subtle),
          ],
        ],
      ),
    ),
  );
}

/// `.ma-celebrate` availability popup. Pops `true` for "Update Preferences".
class _CelebrateDialog extends StatefulWidget {
  const _CelebrateDialog();

  @override
  State<_CelebrateDialog> createState() => _CelebrateDialogState();
}

class _CelebrateDialogState extends State<_CelebrateDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * 1.5;
        final fade = (t / 0.25).clamp(0.0, 1.0);
        final pop = const Cubic(
          0.2,
          1.4,
          0.4,
          1,
        ).transform((t / 0.45).clamp(0.0, 1.0));
        final badge = const Cubic(
          0.2,
          1.6,
          0.4,
          1,
        ).transform(((t - 0.1) / 0.6).clamp(0.0, 1.0));
        return Material(
          color: Color.fromRGBO(10, 12, 20, 0.45 * fade),
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            label: 'Availability enabled',
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Opacity(
                  opacity: pop.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - pop)),
                    child: Transform.scale(
                      scale: 0.82 + 0.18 * pop,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 340,
                          maxHeight: MediaQuery.sizeOf(context).height - 40,
                        ),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: MqColors.surface,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: MqShadows.md,
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                left: -34,
                                right: -34,
                                bottom: -34,
                                height: 74,
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: MqColors.yellow,
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.elliptical(400, 74),
                                    ),
                                  ),
                                ),
                              ),
                              SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  26,
                                  20,
                                  46,
                                ),
                                child: Column(
                                  children: [
                                    SizedBox(
                                      width: 158,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.center,
                                        children: [
                                          Opacity(
                                            opacity: badge.clamp(0.0, 1.0),
                                            child: Transform.rotate(
                                              angle:
                                                  -12 *
                                                  math.pi /
                                                  180 *
                                                  (1 - badge),
                                              child: Transform.scale(
                                                scale: 0.4 + 0.6 * badge,
                                                child: Image.asset(
                                                  asset(
                                                    '/src/assets/profile/golden-checkmark-badge.png',
                                                  ),
                                                  width: 158,
                                                ),
                                              ),
                                            ),
                                          ),
                                          ConfettiBurst(
                                            pieces: _confetti,
                                            elapsed: t,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      "You're Now Available\nfor Volunteering!",
                                      textAlign: TextAlign.center,
                                      style: _t(
                                        20,
                                        weight: FontWeight.w800,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Transform(
                                      transform: Matrix4.skewX(-0.314),
                                      alignment: Alignment.center,
                                      child: Container(
                                        width: 120,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: MqColors.yellow.withValues(
                                            alpha: 0.9,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Maatram will now notify you about relevant volunteering opportunities, events, and initiatives.',
                                      textAlign: TextAlign.center,
                                      style: _t(
                                        11.5,
                                        color: MqColors.muted,
                                        height: 1.55,
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(top: 16),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: MqColors.surfaceYellow,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: IntrinsicHeight(
                                        child: Row(
                                          children: [
                                            for (final (i, (icon, label))
                                                in const [
                                                  (
                                                    'BellRing',
                                                    'Get Event Alerts',
                                                  ),
                                                  (
                                                    'Users',
                                                    'Be Part of Initiatives',
                                                  ),
                                                  (
                                                    'HeartHandshake',
                                                    'Make a Real Impact',
                                                  ),
                                                ].indexed) ...[
                                              if (i > 0)
                                                VerticalDivider(
                                                  width: 1,
                                                  thickness: 1,
                                                  color: rgba(120, 90, 0, 0.14),
                                                ),
                                              Expanded(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4,
                                                      ),
                                                  child: Column(
                                                    children: [
                                                      Lucide(
                                                        icon,
                                                        size: 24,
                                                        color: MqColors.gold,
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        label,
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: _t(
                                                          9,
                                                          weight:
                                                              FontWeight.w700,
                                                          height: 1.3,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: MaPrimary(
                                        minHeight: 46,
                                        fontSize: 14,
                                        onTap: () =>
                                            Navigator.of(context).pop(false),
                                        child: const Text('Got It!'),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Material(
                                      color: MqColors.surface,
                                      shape: const StadiumBorder(
                                        side: BorderSide(
                                          color: MqColors.border,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: InkWell(
                                        customBorder: const StadiumBorder(),
                                        onTap: () =>
                                            Navigator.of(context).pop(true),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                            vertical: 9,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Lucide('Pencil', size: 13),
                                              const SizedBox(width: 7),
                                              Text(
                                                'Update Preferences',
                                                style: _t(
                                                  11.5,
                                                  weight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                top: 12,
                                right: 12,
                                child: Semantics(
                                  button: true,
                                  label: 'Close',
                                  child: GestureDetector(
                                    onTap: () =>
                                        Navigator.of(context).pop(false),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: MqColors.surface,
                                        shape: BoxShape.circle,
                                        boxShadow: MqShadows.sm,
                                      ),
                                      child: const Center(
                                        child: Lucide('X', size: 16),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

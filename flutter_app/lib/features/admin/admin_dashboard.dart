import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/admin_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../impact/impact_screen.dart' show formatEnIn;
import '../account/account_ui.dart';
import 'admin_ui.dart';
import '../../shared/widgets/floating_panel.dart';

/// Port of `src/routes/admin.index.tsx` (`/admin`).
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool _bell = false;

  void _openMenu() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: rgba(16, 17, 22, 0.4),
      pageBuilder: (ctx, _, _) => const _AdminDrawer(),
      transitionBuilder: (ctx, a, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(-1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final stats = MockData.I.admin['adminStats'] as Json;
    final ongoing = admin.current;
    final pct = fillPercent(ongoing.registered, ongoing.needed);
    final notes = [
      if (admin.published != null)
        '“${admin.published!.name}” is live for volunteers',
      for (final s in admin.sent)
        'Announcement sent to ${formatEnIn(s.count)} volunteers',
      if (Live.on) ...[
        for (final p in jsonList(MockData.I.admin['pendingActions']))
          if ((p['count'] as num) > 0) '${p['title']}: ${p['count']}',
        for (final n in jsonList(Live.I.admin['notifications'])) '${n['text']}',
      ] else ...[
        '8 new proofs uploaded for Palm Seeds Plantation',
        '3 fund requests are waiting for approval',
        'Book Donation Drive opens registrations on Nov 10',
      ],
    ];
    if (notes.isEmpty) notes.add('Nothing new right now.');
    final registered = stats['registered'] as num;
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= 720;
    final small = w <= 560;

    return AdminFrame(
      nav: 'Home',
      wide: true,
      children: [
        // header
        Row(
          children: [
            AdRoundBtn(icon: 'Menu', label: 'Open menu', onTap: _openMenu),
            const SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: Ad.border),
                boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.04))],
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/src/admin/maatram-logo-badge.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Maatram Foundation',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Maatram Foundation',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: adText(18, weight: FontWeight.w700, height: 1.2),
                  ),
                  Text('Admin Dashboard', style: adText(14, color: Ad.navy)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AdRoundBtn(
              icon: 'Bell',
              label: 'Notifications',
              onTap: () {
                setState(() => _bell = !_bell);
                if (_bell) markNotificationsRead(context);
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Lucide('Bell', size: 24, color: Ad.ink),
                  if (hasUnread())
                    Positioned(
                      top: -2,
                      right: -1,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Ad.danger,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: 'Admin profile menu',
              child: GestureDetector(
                onTap: _openMenu,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: Ad.yellow, width: 2),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/src/admin/admin-profile-avatar.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_bell)
          FloatingPanel(
            offset: const Offset(0, 8),
            child: Semantics(
              label: 'Notifications',
              container: true,
              child: Container(
                width: w * 0.9 < 320 ? w * 0.9 : 320,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Ad.border),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Notifications',
                            style: adText(14, weight: FontWeight.w700),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Close notifications',
                          child: GestureDetector(
                            onTap: () => setState(() => _bell = false),
                            child: const Lucide('X', size: 18, color: Ad.ink),
                          ),
                        ),
                      ],
                    ),
                    for (final n in notes) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Ad.cream,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Lucide('Bell', size: 16, color: Ad.navy),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(n, style: adText(14, color: Ad.navy)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        _welcome(wide, small),
        // KPIs
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, k) in [
                (
                  'CalendarDays',
                  '${stats['activeEvents']}',
                  'Active Events',
                  AdChip(
                    '+${stats['newEventsWeek']} this week',
                    tone: ChipTone.green,
                    icon: 'ArrowUp',
                    fontSize: wide ? 11 : 8.5,
                    padding: _kpiChipPad(wide),
                  ),
                  '/admin/manage/events',
                  false,
                ),
                (
                  'UsersRound',
                  '${stats['registered']}',
                  'Registered Volunteers',
                  AdChip(
                    '+${stats['newVolunteersWeek']} this week',
                    tone: ChipTone.green,
                    icon: 'ArrowUp',
                    fontSize: wide ? 11 : 8.5,
                    padding: _kpiChipPad(wide),
                  ),
                  '/admin/volunteers',
                  false,
                ),
                (
                  'ShieldCheck',
                  '${stats['verified']}',
                  'Verified Volunteers',
                  AdChip(
                    '${registered == 0 ? 0 : ((stats['verified'] as num) / registered * 100).round()}% of total',
                    tone: ChipTone.blue,
                    fontSize: wide ? 11 : 8.5,
                    padding: _kpiChipPad(wide),
                  ),
                  '/admin/volunteers',
                  true,
                ),
                (
                  'Hourglass',
                  '${stats['pending']}',
                  'Pending Actions',
                  AdChip(
                    stats['pending'] == 0 ? 'All Clear' : 'Needs Attention',
                    fontSize: wide ? 11 : 8.5,
                    padding: _kpiChipPad(wide),
                  ),
                  '/admin/manage/pending',
                  false,
                ),
              ].indexed) ...[
                if (i > 0) SizedBox(width: wide ? 12 : 8),
                Expanded(
                  child: AdCard(
                    radius: wide ? 18 : 16,
                    padding: EdgeInsets.all(
                      wide ? 16 : 10,
                    ).copyWith(top: wide ? 16 : 12, bottom: wide ? 16 : 12),
                    onTap: () => navTo(context, k.$5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdIconTile(
                          size: wide ? 44 : 34,
                          radius: wide ? 14 : 11,
                          background: k.$6 ? Ad.greenSoft : Ad.yellowSoft,
                          child: Lucide(
                            k.$1,
                            size: wide ? 22 : 17,
                            color: k.$6 ? Ad.greenDark : Ad.ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          k.$2,
                          style: adText(
                            wide ? 30 : 22,
                            weight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 5),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (wide ? 13 : 11) * 2.5,
                          ),
                          child: Text(
                            k.$3,
                            style: adText(
                              wide ? 13 : 11,
                              color: Ad.navy,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        wide
                            ? k.$4
                            : SizedBox(
                                width: double.infinity,
                                child: Center(child: k.$4),
                              ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        // Quick actions
        _block(
          title: const _BlockTitle('Quick Actions'),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, q) in const [
                  (
                    'Plus',
                    'Create\nOpportunity',
                    null,
                    '/admin/opportunities/new',
                    true,
                  ),
                  (
                    'Radio',
                    'Pulse',
                    '(Send\nNotification)',
                    '/admin/pulse',
                    false,
                  ),
                  (
                    'UsersRound',
                    'Manage\nCommunities',
                    null,
                    '/admin/manage/communities',
                    false,
                  ),
                  (
                    'ChartNoAxesColumnIncreasing',
                    'View Reports',
                    null,
                    '/admin/reports',
                    false,
                  ),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      color: q.$5 ? Ad.yellowSoft : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: q.$5 ? Ad.yellow : Ad.border),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => navTo(context, q.$4),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: small ? 12 : 18,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Lucide(
                                q.$1,
                                size: small ? 26 : 30,
                                color: Ad.ink,
                              ),
                              const SizedBox(height: 8),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  q.$2,
                                  textAlign: TextAlign.center,
                                  style: adText(
                                    small ? 11.5 : 13,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (q.$3 != null)
                                Text(
                                  q.$3!,
                                  textAlign: TextAlign.center,
                                  style: adText(
                                    small ? 11.5 : 13,
                                    color: Ad.navy,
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
        ),
        // Ongoing events
        _block(
          title: Row(
            children: [
              const Expanded(child: _BlockTitle('Ongoing Events')),
              _AdLink('View All', () => navTo(context, '/admin/manage/events')),
            ],
          ),
          child: InkWell(
            onTap: () => navTo(context, '/admin/manage/events'),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: adImage(
                    ongoing.image,
                    width: w >= 700 ? 120 : 92,
                    height: w >= 700 ? 120 : 92,
                    semanticLabel: ongoing.name,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ongoing.name,
                              style: adText(16, weight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AdChip(ongoing.status, tone: ChipTone.green),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          const Lucide('MapPin', size: 15, color: Ad.navy),
                          Text(
                            ongoing.location,
                            style: adText(13, color: Ad.navy),
                          ),
                          Text('•', style: adText(13, color: Ad.navy)),
                          const Lucide(
                            'CalendarDays',
                            size: 15,
                            color: Ad.navy,
                          ),
                          Text(ongoing.date, style: adText(13, color: Ad.navy)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Lucide('UsersRound', size: 15, color: Ad.navy),
                          const SizedBox(width: 6),
                          Text(
                            '${ongoing.registered} / ${ongoing.needed} Volunteers',
                            style: adText(13, color: Ad.navy),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(child: AdProgress(value: pct)),
                          const SizedBox(width: 8),
                          Text(
                            '$pct% Filled',
                            style: adText(13, weight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Lucide('ChevronRight', size: 22, color: Ad.muted),
              ],
            ),
          ),
        ),
        // Pending actions
        _block(
          title: Row(
            children: [
              Expanded(
                child: _BlockTitle(
                  'Pending Actions',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Ad.danger,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${stats['pending']}',
                      style: adText(
                        12,
                        color: Colors.white,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              _AdLink(
                'View All',
                () => navTo(context, '/admin/manage/pending'),
              ),
            ],
          ),
          child: Column(
            children: [
              for (final (i, p) in jsonList(
                MockData.I.admin['pendingActions'],
              ).indexed)
                InkWell(
                  onTap: () =>
                      navTo(context, '/admin/manage/pending?item=${p['id']}'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: Ad.border)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: Ad.yellowSoft,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Lucide(
                              switch (p['icon']) {
                                'image' => 'Image',
                                'rupee' => 'IndianRupee',
                                'attendance' => 'UserCheck',
                                'profile' => 'UserPlus',
                                _ => 'Hourglass',
                              },
                              size: 21,
                              color: Ad.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p['title']}',
                                style: adText(15, weight: FontWeight.w700),
                              ),
                              Text(
                                '${p['sub']}',
                                style: adText(13, color: Ad.navy),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Ad.yellowSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${p['count']}',
                            style: adText(14, weight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Lucide('ChevronRight', size: 22, color: Ad.ink),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  EdgeInsets _kpiChipPad(bool wide) => wide
      ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
      : const EdgeInsets.symmetric(horizontal: 4, vertical: 3);

  Widget _block({required Widget title, required Widget child}) => AdCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [title, const SizedBox(height: 14), child],
    ),
  );

  Widget _welcome(bool wide, bool small) {
    return Container(
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(
        minHeight: wide
            ? 152
            : small
            ? 112
            : 132,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment(-0.9, -0.4),
          end: Alignment(0.9, 0.4),
          colors: [Ad.cream1, Ad.cream2, Ad.cream3],
          stops: [0, 0.46, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            top: null,
            child: LayoutBuilder(
              builder: (context, c) => SizedBox(
                height:
                    (wide
                        ? 152
                        : small
                        ? 112
                        : 132) *
                    0.6,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _WavesPainter(),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide
                  ? 30
                  : small
                  ? 16
                  : 24,
              vertical: wide
                  ? 24
                  : small
                  ? 16
                  : 20,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: wide
                                ? 38
                                : small
                                ? 28
                                : 34,
                            height: wide
                                ? 38
                                : small
                                ? 28
                                : 34,
                            decoration: BoxDecoration(
                              color: Ad.badge,
                              borderRadius: BorderRadius.circular(
                                wide
                                    ? 12
                                    : small
                                    ? 9
                                    : 11,
                              ),
                            ),
                            child: Center(
                              child: Lucide(
                                'Crown',
                                size: wide
                                    ? 20
                                    : small
                                    ? 15
                                    : 18,
                                color: Ad.crown,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Welcome back, Admin! 👋',
                              style: adText(
                                wide
                                    ? 25
                                    : small
                                    ? 18
                                    : 22,
                                weight: FontWeight.w700,
                                color: Ad.headline,
                                letterSpacingEm: -0.01,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Here’s the overview of today’s volunteering operations.',
                        style: adText(
                          wide
                              ? 15
                              : small
                              ? 12.5
                              : 14,
                          color: Ad.subtext,
                        ),
                      ),
                      SizedBox(height: small ? 12 : 16),
                      Container(
                        width: small ? 46 : 62,
                        height: small ? 6 : 8,
                        decoration: BoxDecoration(
                          color: Ad.gold,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: wide
                      ? 22
                      : small
                      ? 10
                      : 16,
                ),
                ExcludeSemantics(
                  child: Image.asset(
                    'assets/src/admin/analytics-3d-icon.png',
                    width: wide
                        ? 250
                        : small
                        ? 118
                        : 210,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 600, sy = size.height / 120;
    final a = Path()
      ..moveTo(0, 120 * sy)
      ..lineTo(0, 116 * sy)
      ..cubicTo(110 * sx, 114 * sy, 200 * sx, 102 * sy, 300 * sx, 78 * sy)
      ..cubicTo(400 * sx, 54 * sy, 480 * sx, 64 * sy, 600 * sx, 30 * sy)
      ..lineTo(600 * sx, 120 * sy)
      ..close();
    final b = Path()
      ..moveTo(0, 120 * sy)
      ..cubicTo(130 * sx, 118 * sy, 230 * sx, 112 * sy, 330 * sx, 96 * sy)
      ..cubicTo(430 * sx, 80 * sy, 520 * sx, 88 * sy, 600 * sx, 62 * sy)
      ..lineTo(600 * sx, 120 * sy)
      ..close();
    canvas.drawPath(a, Paint()..color = Ad.goldSoft);
    canvas.drawPath(b, Paint()..color = Ad.goldDeep);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _BlockTitle extends StatelessWidget {
  const _BlockTitle(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 5,
        height: 22,
        decoration: BoxDecoration(
          color: Ad.yellow,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(text, style: adText(18, weight: FontWeight.w700)),
      ),
      if (trailing != null) ...[const SizedBox(width: 10), trailing!],
    ],
  );
}

class _AdLink extends StatelessWidget {
  const _AdLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: adText(14, weight: FontWeight.w600, color: Ad.gold),
          ),
          const SizedBox(width: 4),
          const Lucide('ArrowRight', size: 16, color: Ad.gold),
        ],
      ),
    ),
  );
}

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer();

  @override
  Widget build(BuildContext context) {
    final me = Live.I.admin['me'] as Json?;
    void go(String to) {
      if (to == '/welcome' && Live.on) {
        // Signs out first: the drawer's context is gone once it closes.
        logOut(context);
        return;
      }
      Navigator.of(context).pop();
      if (to == '/admin') return;
      if (to == '/welcome') {
        navReplace(context, to);
      } else {
        navTo(context, to);
      }
    }

    final w = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: 'Admin menu',
        scopesRoute: true,
        explicitChildNodes: true,
        child: Material(
          color: Colors.white,
          child: Container(
            width: w * 0.86 < 320 ? w * 0.86 : 320,
            height: double.infinity,
            padding: EdgeInsets.fromLTRB(
              20,
              20 + MediaQuery.paddingOf(context).top,
              20,
              20 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        'assets/src/admin/admin-profile-avatar.png',
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (me?['name'] as String?) ?? 'Admin',
                            style: adText(14, weight: FontWeight.w700),
                          ),
                          Text(
                            'Maatram Foundation',
                            style: adText(13, color: Ad.navy),
                          ),
                        ],
                      ),
                    ),
                    AdRoundBtn(
                      icon: 'X',
                      label: 'Close menu',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final (label, to) in [
                  ('Dashboard', '/admin'),
                  ('Create Opportunity', '/admin/opportunities/new'),
                  ('Pulse – Event Broadcasting', '/admin/pulse'),
                  ('Events', '/admin/manage/events'),
                  ('Communities', '/admin/manage/communities'),
                  ('Volunteers', '/admin/volunteers'),
                  ('Reports', '/admin/reports'),
                  if (Live.on) ('Volunteer Sign-ups', '/admin/signups'),
                  if (Live.on) ('Priority Pass', '/admin/priority-passes'),
                ])
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => go(to),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        label,
                        style: adText(16, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => go('/welcome'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Lucide('LogOut', size: 18, color: Ad.danger),
                        const SizedBox(width: 8),
                        Text(
                          Live.on ? 'Sign out' : 'Switch role',
                          style: adText(
                            14,
                            weight: FontWeight.w600,
                            color: Ad.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

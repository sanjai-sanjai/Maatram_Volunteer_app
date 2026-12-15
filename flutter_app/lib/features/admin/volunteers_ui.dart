import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../impact/impact_screen.dart' show formatEnIn;
import 'admin_ui.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/floating_panel.dart';

/// Port of `src/components/admin/volunteers.tsx` + `src/styles/volunteers.css`
/// (scoped `vl-*` design) and `src/data/volunteers-mock.ts` helpers.

class Vl {
  static const y = Color(0xFFFFC900);
  static const y2 = Color(0xFFFFD84D);
  static const cream = Color(0xFFFFF8E1);
  static const cream2 = Color(0xFFFFFBEF);
  static const ink = Color(0xFF101116);
  static const navy = Color(0xFF1F2B7A);
  static const border = Color(0xFFECEDF1);
  static const orange = Color(0xFFC25E00);
  static const green = Color(0xFF16A34A);
  static const gold = Color(0xFFE3A008);
  static const red = Color(0xFFEF2B2B);
  static List<BoxShadow> get shadow => [
    cssShadow(0, 4, 16, rgba(16, 17, 22, 0.07)),
  ];
}

TextStyle vlText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = Vl.ink,
  double? height,
  FontStyle? style,
  double? letterSpacingEm,
}) => adText(
  size,
  weight: weight,
  color: color,
  height: height,
  letterSpacingEm: letterSpacingEm,
).copyWith(fontStyle: style);

// ------------------------------------------------------------------ data

List<Json> get allVolunteers => jsonList(MockData.I.volunteers['volunteers']);
Json get volunteerCounts => MockData.I.volunteers['volunteerCounts'] as Json;
Json? getVolunteer(String id) =>
    allVolunteers.where((v) => v['id'] == id).firstOrNull;

String formatDuration(num s) =>
    '${s ~/ 60}:${(s % 60).floor().toString().padLeft(2, '0')}';

bool matchesSearch(Json v, String q) {
  final t = q.trim().toLowerCase();
  if (t.isEmpty) return true;
  return [
    'name',
    'email',
    'location',
    'id',
    'status',
  ].any((k) => (v[k] as String).toLowerCase().contains(t));
}

/// Fills in what the volunteer cards show for a real student record.
Json rosterVolunteer(Json s) {
  final hours = s['hours'] as num;
  final names = (s['activityNames'] as List).cast<String>();
  const avatar = '/assets/dashboard/avatar-generic.png';
  return {
    ...s,
    'email': s['email'] ?? '',
    'phone': s['phone'] ?? '',
    'avatar': avatar,
    'photo': avatar,
    'tier': hours >= 40
        ? 'Tier 1 Volunteer'
        : (hours >= 15 ? 'Tier 2 Volunteer' : 'Tier 3 Volunteer'),
    'joined': s['joined'] ?? 'Not signed in yet',
    'availability': s['available'] == false
        ? 'Not available right now'
        : 'Available',
    'about': [
      if (s['department'] != null) '${s['department']}',
      if (s['year'] != null) '${s['year']}',
      if (names.isEmpty)
        'No activities recorded yet.'
      else
        'Activities: ${names.join(', ')}.',
    ].join(' • '),
    'recent': s['recent'] ?? const <Json>[],
    'pending': false,
  };
}

/// Session-only volunteer store (React: module-level `approved` list +
/// `useSyncExternalStore`). Also keeps session edits made from the profile.
class VolunteerStore extends ChangeNotifier {
  VolunteerStore._();
  static final I = VolunteerStore._();

  final List<String> approved = [];
  final Map<String, Json> _edits = {};
  final Map<String, String> tiers = {};

  void approve(String id) {
    if (!approved.contains(id)) {
      approved.add(id);
      notifyListeners();
    }
  }

  Json withEdits(Json v) => {...v, ...?_edits[v['id']]};

  void saveEdits(String id, Json changes) {
    _edits[id] = {...?_edits[id], ...changes};
    notifyListeners();
  }

  void setTier(String id, String tier) {
    tiers[id] = tier;
    notifyListeners();
  }

  /// For tests.
  void reset() {
    approved.clear();
    _edits.clear();
    tiers.clear();
    notifyListeners();
  }
}

// ------------------------------------------------------------------ shell

/// `VolunteerFrame` — `.vl-page` (520px max) with optional bottom nav,
/// fixed export button and toast overlays.
class VolunteerFrame extends StatelessWidget {
  const VolunteerFrame({
    super.key,
    required this.children,
    this.nav = true,
    this.exportButton,
    this.overlays = const [],
  });
  final List<Widget> children;
  final bool nav;
  final Widget? exportButton;
  final List<Widget> overlays;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final desktop = mq.size.width >= 700;
    final w = math.min(mq.size.width, 520.0);
    return Scaffold(
      backgroundColor: desktop ? Ad.cream : Colors.white,
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: w,
              color: Colors.white,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  desktop ? 16 : 12,
                  14 + mq.padding.top,
                  desktop ? 16 : 12,
                  (exportButton != null ? 170 : (nav ? 108 : 28)) +
                      mq.padding.bottom,
                ),
                child: DefaultTextStyle.merge(
                  style: vlText(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, c) in children.indexed) ...[
                        if (i > 0) const SizedBox(height: 14),
                        c,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (exportButton != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 98 + mq.padding.bottom,
              child: Center(
                child: SizedBox(
                  width: math.min(w - 40, 320),
                  child: exportButton,
                ),
              ),
            ),
          if (nav)
            Positioned(
              left: 0,
              right: 0,
              bottom: 10 + mq.padding.bottom,
              child: Center(
                child: SizedBox(
                  width: math.min(mq.size.width - 20, 500),
                  child: const VlBottomNav(active: 'Volunteers'),
                ),
              ),
            ),
          ...overlays,
        ],
      ),
    );
  }
}

class VlRound extends StatelessWidget {
  const VlRound({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.square = false,
    this.active = false,
    this.size = 44,
    this.badge = false,
  });
  final String icon, label;
  final VoidCallback? onTap;
  final bool square, active, badge;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shape = square
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: active ? Vl.y : Vl.border),
          )
        : CircleBorder(side: BorderSide(color: active ? Vl.y : Vl.border));
    return Semantics(
      onTap: onTap,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(shape: shape, shadows: Vl.shadow),
        child: Material(
          color: active ? const Color(0xFFFFF4C4) : Colors.white,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Stack(
              children: [
                Center(child: Lucide(icon, size: 22, color: Vl.ink)),
                if (badge)
                  Positioned(
                    top: 7,
                    right: 9,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        color: Vl.red,
                        shape: BoxShape.circle,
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

class VlCard extends StatelessWidget {
  const VlCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 22,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: Vl.border),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: Vl.shadow,
    ),
    child: child,
  );
}

/// `.vl-pop` floating card.
BoxDecoration vlPopDecoration() => BoxDecoration(
  color: Colors.white,
  border: Border.all(color: Vl.border),
  borderRadius: BorderRadius.circular(16),
  boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
);

class VolunteerHeader extends StatefulWidget {
  const VolunteerHeader({super.key, this.crumb});
  final String? crumb;

  @override
  State<VolunteerHeader> createState() => _VolunteerHeaderState();
}

class _VolunteerHeaderState extends State<VolunteerHeader> {
  bool _bell = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          VlRound(
            icon: 'Menu',
            label: 'Menu',
            onTap: () => navReplace(context, '/admin'),
          ),
          const SizedBox(width: 8),
          Image.asset(
            'assets/src/admin/maatram-logo-full.png',
            height: 40,
            fit: BoxFit.contain,
            semanticLabel: 'Maatram Foundation',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Maatram Foundation',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: vlText(16, weight: FontWeight.w800, height: 1.2),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Volunteers'),
                      if (widget.crumb != null) ...[
                        const TextSpan(text: ' / '),
                        TextSpan(
                          text: widget.crumb,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: vlText(14, color: Vl.navy),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          VlRound(
            icon: 'Bell',
            label: 'Notifications',
            badge: true,
            onTap: () => setState(() => _bell = !_bell),
          ),
          const SizedBox(width: 8),
          ClipOval(
            child: Image.asset(
              'assets/src/admin/admin-profile-avatar.png',
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              semanticLabel: 'Admin',
            ),
          ),
        ],
      ),
      if (_bell)
        FloatingPanel(
          child: Semantics(
            label: 'Notifications',
            container: true,
            child: Container(
              width: math.min(300, MediaQuery.sizeOf(context).width * 0.88),
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: vlPopDecoration(),
              child: Column(
                children: [
                  for (final (i, (icon, text)) in [
                    (
                      'ShieldCheck',
                      '${Live.on ? volunteerCounts['verification'] : 18} volunteer profiles await verification',
                    ),
                    (
                      'Users',
                      '${Live.on ? (MockData.I.admin['adminStats'] as Json)['newVolunteersWeek'] : 42} new volunteers joined this week',
                    ),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Vl.cream,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Lucide(icon, size: 16, color: Vl.navy),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              text,
                              style: vlText(13, color: Vl.navy),
                            ),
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
    ],
  );
}

class VolunteerHero extends StatelessWidget {
  const VolunteerHero({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Container(
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(minHeight: 112),
      decoration: BoxDecoration(
        color: Vl.cream2,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.9,
              child: CustomPaint(painter: _HeroWavePainter()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Volunteers',
                          style: vlText(
                            (w * 0.075).clamp(26, 32),
                            weight: FontWeight.w800,
                            letterSpacingEm: -0.02,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 250),
                        child: Text(
                          'Manage, verify and organize your volunteer community.',
                          style: vlText(15, color: Vl.navy, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
                ExcludeSemantics(
                  child: CustomPaint(
                    size: const Size(100, 100 * 130 / 170),
                    painter: _HeroArtPainter(),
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

/// radial-gradient(120% 90% at 100% 0%, #fff0b8 0 45%, transparent 46%)
class _HeroWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s.width, 0),
        width: s.width * 1.2 * 2 * 0.455,
        height: s.height * 0.9 * 2 * 0.455,
      ),
      Paint()..color = const Color(0xFFFFF0B8),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeroArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 170, size.height / 130);
    final y = Paint()..color = Vl.y;
    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    Path body(double l, double top, double r, double bottom, double cx) =>
        Path()
          ..moveTo(l, bottom)
          ..cubicTo(
            l,
            bottom - (bottom - top) * 0.63,
            cx - (cx - l) * 0.57,
            top,
            cx,
            top,
          )
          ..cubicTo(
            cx + (r - cx) * 0.57,
            top,
            r,
            bottom - (bottom - top) * 0.63,
            r,
            bottom,
          )
          ..close();
    canvas
      ..drawCircle(const Offset(38, 66), 15, y)
      ..drawPath(body(8, 90, 68, 128, 38), y)
      ..drawCircle(const Offset(132, 66), 15, y)
      ..drawPath(body(102, 90, 162, 128, 132), y)
      ..drawCircle(const Offset(85, 50), 22, y)
      ..drawCircle(const Offset(85, 50), 22, white);
    final mid = body(42, 78, 128, 130, 85);
    canvas
      ..drawPath(mid, y)
      ..drawPath(mid, white);
    final rays = Paint()
      ..color = Vl.y
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(const Offset(128, 8), const Offset(124, 26), rays)
      ..drawLine(const Offset(156, 16), const Offset(140, 30), rays)
      ..drawLine(const Offset(164, 40), const Offset(144, 42), rays);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class VolunteerCategories extends StatelessWidget {
  const VolunteerCategories({
    super.key,
    required this.tab,
    required this.onTab,
    required this.pending,
  });
  final String tab;
  final ValueChanged<String> onTab;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width <= 380;
    Widget cat(String key, Widget icon, String label) {
      final on = tab == key;
      return Expanded(
        child: Semantics(
          onTap: () => onTab(key),
          button: true,
          selected: on,
          label: label.replaceAll('\n', ' '),
          excludeSemantics: true,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: Vl.shadow,
            ),
            child: Material(
              color: on ? const Color(0xFFFFF4C4) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: on ? Vl.y : Vl.border, width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onTab(key),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 1,
                      vertical: 10,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(height: 30, child: Center(child: icon)),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: vlText(
                              small ? 11.5 : 13,
                              weight: FontWeight.w700,
                              height: 1.2,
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
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cat(
            'verification',
            const Lucide('ShieldCheck', size: 28, color: Vl.ink),
            'Verification\n($pending)',
          ),
          const SizedBox(width: 8),
          cat(
            'all',
            const Lucide('UsersRound', size: 28, color: Vl.ink),
            'All\nVolunteers\n(${Live.on ? formatEnIn(volunteerCounts['all'] as num) : '4,500'})',
          ),
          const SizedBox(width: 8),
          cat(
            'active',
            Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                color: Color(0xFF16B52B),
                shape: BoxShape.circle,
              ),
            ),
            'Active\n(${Live.on ? formatEnIn(volunteerCounts['active'] as num) : 286})',
          ),
          const SizedBox(width: 8),
          cat(
            'tiers',
            const Lucide('Crown', size: 28, color: Color(0xFFE07A1F)),
            'Tier\nManagement',
          ),
        ],
      ),
    );
  }
}

class ListHead extends StatelessWidget {
  const ListHead({
    super.key,
    required this.title,
    required this.sub,
    this.count,
    this.badge,
  });
  final String title, sub;
  final String? count;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final fs = (MediaQuery.sizeOf(context).width * 0.054).clamp(19.0, 22.0);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 12,
            height: 30,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: Vl.y,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: title),
                            if (count != null)
                              TextSpan(
                                text: ' $count',
                                style: TextStyle(
                                  fontSize: fs * 0.85,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                        style: vlText(
                          fs,
                          weight: FontWeight.w800,
                          letterSpacingEm: -0.01,
                        ),
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Vl.red,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badge',
                          style: vlText(
                            13,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(sub, style: vlText(14, color: Vl.navy)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VlSearchBar extends StatefulWidget {
  const VlSearchBar({
    super.key,
    required this.onChanged,
    required this.placeholder,
    required this.filter,
    required this.onFilter,
    this.controller,
  });
  final ValueChanged<String> onChanged;
  final String placeholder, filter;
  final ValueChanged<String> onFilter;
  final TextEditingController? controller;

  @override
  State<VlSearchBar> createState() => _VlSearchBarState();
}

class _VlSearchBarState extends State<VlSearchBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F7),
                border: Border.all(color: const Color(0xFFE2E4EA)),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  const Lucide('Search', size: 20, color: Vl.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      label: 'Search volunteers',
                      child: TextField(
                        controller: widget.controller,
                        onChanged: widget.onChanged,
                        style: vlText(14),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: widget.placeholder,
                          hintStyle: vlText(14, color: const Color(0xFF8A93A6)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          VlRound(
            icon: 'Filter',
            label: 'Filter',
            active: widget.filter != 'All',
            onTap: () => setState(() => _open = !_open),
          ),
        ],
      ),
      if (_open)
        FloatingPanel(
          child: Container(
            width: 180,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: vlPopDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    'Working status',
                    style: vlText(13, weight: FontWeight.w700),
                  ),
                ),
                for (final f
                    in Live.on
                        ? const [
                            'All',
                            'Student',
                            'Alumni Volunteer',
                            'Coordinator',
                            'Mentor',
                          ]
                        : const ['All', 'Student', 'Employee'])
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(
                      color: widget.filter == f ? Vl.cream : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          widget.onFilter(f);
                          setState(() => _open = false);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            f,
                            style: vlText(
                              14,
                              weight: widget.filter == f
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.kind, {super.key});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final (icon, text, bg, fg) = switch (kind) {
      'pending' => ('Clock', 'Pending', const Color(0xFFFFF1CC), Vl.orange),
      'volunteered' => (
        'CheckCircle2',
        'Volunteered',
        const Color(0xFFE3F8E5),
        const Color(0xFF127C2A),
      ),
      'non' => (
        'UserX',
        'Non-Volunteered',
        const Color(0xFFEEF0F4),
        const Color(0xFF2A3045),
      ),
      'verified' => (
        'CheckCircle2',
        'Verified',
        const Color(0xFFE3F8E5),
        const Color(0xFF127C2A),
      ),
      'completed' => (
        null,
        'Completed',
        const Color(0xFFE3F8E5),
        const Color(0xFF127C2A),
      ),
      _ => (null, 'Upcoming', const Color(0xFFEAF3FF), const Color(0xFF2E75D4)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Lucide(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: vlText(
              11.5,
              weight: kind == 'non' ? FontWeight.w600 : FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

String workIcon(String s) =>
    s == 'Student' ? 'GraduationCap' : 'BriefcaseBusiness';

class VolunteerListItem extends StatelessWidget {
  const VolunteerListItem({
    super.key,
    required this.v,
    required this.pending,
    this.last = false,
  });
  final Json v;
  final bool pending, last;

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width <= 380;
    Widget line(String icon, Widget text) => Row(
      children: [
        Lucide(icon, size: 15, color: Vl.ink),
        const SizedBox(width: 6),
        Flexible(child: text),
      ],
    );
    final meta = vlText(12.5, color: Vl.navy, height: 1.5);
    return Semantics(
      onTap: () => navTo(
        context,
        pending
            ? '/admin/volunteers/review/${v['id']}'
            : '/admin/volunteers/${v['id']}',
      ),
      link: true,
      label: '${v['name']}, ${v['status']}, ${v['location']}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => navTo(
          context,
          pending
              ? '/admin/volunteers/review/${v['id']}'
              : '/admin/volunteers/${v['id']}',
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              top: const BorderSide(color: Vl.border),
              bottom: last
                  ? const BorderSide(color: Vl.border)
                  : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: small ? 48 : 52,
                  height: small ? 48 : 52,
                  child: adImage(
                    v['avatar'] as String,
                    fit: BoxFit.cover,
                  ).withAlignment(const Alignment(0, -0.6)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        v['name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: vlText(16, weight: FontWeight.w800),
                      ),
                    ),
                    if (pending)
                      line(
                        workIcon(v['status'] as String),
                        Text(
                          v['status'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: meta,
                        ),
                      )
                    else
                      line(
                        'UserRound',
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: v['status'] as String),
                              const TextSpan(text: '  •  '),
                              TextSpan(text: 'ID: ${v['id']}'),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: meta,
                        ),
                      ),
                    line(
                      'MapPin',
                      Text(
                        v['location'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (pending)
                const StatusBadge('pending')
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      v['volunteered'] == true ? 'volunteered' : 'non',
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Lucide('CalendarDays', size: 15, color: Vl.ink),
                        const SizedBox(width: 6),
                        Text(
                          '${v['activities']} Activities',
                          style: vlText(12, color: Vl.navy),
                        ),
                      ],
                    ),
                  ],
                ),
              if (!small) ...[
                const SizedBox(width: 8),
                const Lucide('ChevronRight', size: 18, color: Vl.ink),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

extension on Widget {
  /// Applies `object-position` to an [Image] produced by [adImage].
  Widget withAlignment(Alignment a) {
    final self = this;
    if (self is Image) {
      return Image(
        image: self.image,
        fit: self.fit,
        width: self.width,
        height: self.height,
        alignment: a,
        semanticLabel: self.semanticLabel,
        excludeFromSemantics: self.excludeFromSemantics,
      );
    }
    return self;
  }
}

class VlPagination extends StatefulWidget {
  const VlPagination({super.key, required this.total, this.page, this.onPage});
  final int total;

  /// Set for real lists: the current page and what to do when it changes.
  final int? page;
  final ValueChanged<int>? onPage;

  @override
  State<VlPagination> createState() => _VlPaginationState();
}

class _VlPaginationState extends State<VlPagination> {
  int _local = 1;
  int get _p => widget.page ?? _local;

  void _go(int p) {
    if (p == _p) return;
    widget.onPage == null ? setState(() => _local = p) : widget.onPage!(p);
  }

  @override
  void didUpdateWidget(covariant VlPagination oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.total != widget.total) _local = 1;
  }

  @override
  Widget build(BuildContext context) {
    final last = math.max(1, (widget.total / 10).ceil());
    // Page 1 to 3 at the start, then a window around the current page.
    final first = math.max(1, math.min(_p - 1, last - 2));
    final near = [for (var n = first; n <= math.min(first + 2, last); n++) n];
    Widget btn(
      Widget child,
      VoidCallback onTap, {
      bool on = false,
      String? label,
    }) => Semantics(
      button: true,
      selected: on,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minWidth: 32),
        height: 32,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: Vl.shadow,
        ),
        child: Material(
          color: on ? Vl.y : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: on ? Vl.y : Vl.border)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
    Text num(int n) => Text('$n', style: vlText(13, weight: FontWeight.w600));
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            'Showing ${widget.total == 0 ? 0 : (_p - 1) * 10 + 1} – ${math.min(_p * 10, widget.total)} of ${formatEnIn(widget.total)} volunteers',
            style: vlText(13, color: Vl.navy),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              btn(
                const Lucide('ChevronLeft', size: 16, color: Vl.ink),
                () => _go(math.max(1, _p - 1)),
                label: 'Previous page',
              ),
              for (final n in near) ...[
                const SizedBox(width: 5),
                btn(num(n), () => _go(n), on: _p == n),
              ],
              if (near.last < last) ...[
                const SizedBox(width: 5),
                Text(
                  '•••',
                  style: vlText(13, color: Vl.navy, letterSpacingEm: 0.08),
                ),
                const SizedBox(width: 5),
                btn(num(last), () => _go(last)),
              ],
              const SizedBox(width: 5),
              btn(
                const Lucide('ChevronRight', size: 16, color: Vl.ink),
                () => _go(math.min(last, _p + 1)),
                label: 'Next page',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Google-Sheets style file icon (`SheetsIcon`).
class SheetsIcon extends StatelessWidget {
  const SheetsIcon({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: const Size(26, 34), painter: _SheetsPainter()),
  );
}

class _SheetsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 32);
    const g = Color(0xFF0F9D58);
    canvas.drawPath(
      Path()
        ..moveTo(2, 0)
        ..lineTo(16, 0)
        ..lineTo(24, 8)
        ..lineTo(24, 30)
        ..arcToPoint(const Offset(22, 32), radius: const Radius.circular(2))
        ..lineTo(2, 32)
        ..arcToPoint(const Offset(0, 30), radius: const Radius.circular(2))
        ..lineTo(0, 2)
        ..arcToPoint(const Offset(2, 0), radius: const Radius.circular(2))
        ..close(),
      Paint()..color = g,
    );
    canvas.drawPath(
      Path()
        ..moveTo(16, 0)
        ..lineTo(24, 8)
        ..lineTo(18, 8)
        ..arcToPoint(const Offset(16, 6), radius: const Radius.circular(2))
        ..close(),
      Paint()..color = const Color(0xFF87CEAC),
    );
    canvas.drawRect(
      const Rect.fromLTWH(5, 14, 14, 11),
      Paint()..color = Colors.white,
    );
    for (final r in const [
      Rect.fromLTWH(6.5, 15.5, 4.5, 3),
      Rect.fromLTWH(13, 15.5, 4.5, 3),
      Rect.fromLTWH(6.5, 20.5, 4.5, 3),
      Rect.fromLTWH(13, 20.5, 4.5, 3),
    ]) {
      canvas.drawRect(r, Paint()..color = g);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// `Sparks` — three yellow strokes (viewBox 40×30).
class Sparks extends StatelessWidget {
  const Sparks({super.key, this.width = 34, this.flip = false});
  final double width;
  final bool flip;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.flip(
      flipX: flip,
      child: CustomPaint(
        size: Size(width, width * 30 / 40),
        painter: _SparksPainter(),
      ),
    ),
  );
}

class _SparksPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 30);
    final p = Paint()
      ..color = Vl.y
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(const Offset(8, 4), const Offset(5, 14), p)
      ..drawLine(const Offset(24, 4), const Offset(14, 14), p)
      ..drawLine(const Offset(32, 18), const Offset(18, 20), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class VlTile extends StatelessWidget {
  const VlTile(this.icon, {super.key, this.small = false});
  final String icon;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    width: small ? 40 : 48,
    height: small ? 40 : 48,
    decoration: const BoxDecoration(
      color: Color(0xFFFFF1C2),
      shape: BoxShape.circle,
    ),
    child: Center(
      child: Lucide(icon, size: small ? 20 : 24, color: Vl.ink),
    ),
  );
}

class InfoSection extends StatelessWidget {
  const InfoSection({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    required this.children,
    this.why = false,
  });
  final String icon, title;
  final String? sub;
  final List<Widget> children;
  final bool why;

  @override
  Widget build(BuildContext context) => VlCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: why
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            VlTile(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: vlText(why ? 17.5 : 19, weight: FontWeight.w800),
                      ),
                    ),
                    if (sub != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          sub!,
                          style: vlText(13.5, color: Vl.navy, height: 1.4),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (final c in children) ...[const SizedBox(height: 12), c],
      ],
    ),
  );
}

class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });
  final String icon, label, value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    decoration: BoxDecoration(
      border: last ? null : const Border(bottom: BorderSide(color: Vl.border)),
    ),
    child: Row(
      children: [
        SizedBox(width: 20, child: Lucide(icon, size: 20, color: Vl.ink)),
        const SizedBox(width: 10),
        Expanded(
          flex: 10,
          child: Text(label, style: vlText(14, color: Vl.navy)),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 10, child: Text(':', style: vlText(14))),
        const SizedBox(width: 10),
        Expanded(
          flex: 13,
          child: Text(value, style: vlText(14, weight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

/// `AadhaarVisual` — stylised card preview (scalable).
class AadhaarVisual extends StatelessWidget {
  const AadhaarVisual({super.key, this.scale = 1});
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    Widget bar(double h, Color c, {double f = 1}) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(
        height: h * s,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(h * s / 2),
        ),
      ),
    );
    return Semantics(
      label: 'Aadhaar card preview',
      image: true,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 8 * s),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10 * s),
          border: Border.all(color: const Color(0xFFEEEEEE)),
          boxShadow: [cssShadow(0, 6, 16, rgba(0, 0, 0, 0.12))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    CustomPaint(
                      size: Size(38 * s, 20 * s),
                      painter: _AadhaarLogoPainter(),
                    ),
                    Text(
                      'AADHAAR',
                      style: vlText(
                        7 * s,
                        weight: FontWeight.w700,
                        color: const Color(0xFFE8312F),
                        letterSpacingEm: 0.04,
                      ),
                    ),
                  ],
                ),
                SizedBox(width: 8 * s),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 4 * s),
                    child: Column(
                      children: [
                        bar(5, const Color(0xFFF47B20)),
                        SizedBox(height: 5 * s),
                        bar(5, const Color(0xFF138808)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8 * s),
            Row(
              children: [
                Container(
                  width: 34 * s,
                  height: 34 * s,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6E7EB),
                    borderRadius: BorderRadius.circular(4 * s),
                  ),
                  child: Center(
                    child: Lucide(
                      'UserRound',
                      size: 24 * s,
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                ),
                SizedBox(width: 10 * s),
                Expanded(
                  child: Column(
                    children: [
                      bar(4, const Color(0xFFD6D8DE)),
                      SizedBox(height: 5 * s),
                      bar(4, const Color(0xFFD6D8DE), f: 0.8),
                      SizedBox(height: 5 * s),
                      bar(4, const Color(0xFFD6D8DE), f: 0.55),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AadhaarLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 22);
    for (var i = 0; i < 9; i++) {
      final a = math.pi - i * math.pi / 8;
      canvas.drawLine(
        Offset(20 + math.cos(a) * 7, 20 - math.sin(a) * 7),
        Offset(20 + math.cos(a) * 17, 20 - math.sin(a) * 17),
        Paint()
          ..color = i.isOdd ? const Color(0xFFE8312F) : const Color(0xFFF6A51C)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(
      const Offset(20, 20),
      5,
      Paint()..color = const Color(0xFFE8312F),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class VlButton extends StatelessWidget {
  const VlButton({
    super.key,
    required this.label,
    this.icon,
    required this.onTap,
    this.kind = 'primary',
    this.height = 52,
    this.fontSize = 16,
    this.iconSize = 22,
    this.padding = 16,
    this.gap = 8,
  });
  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final String kind; // primary | danger | ghost
  final double height, fontSize, iconSize, padding, gap;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg, weight) = switch (kind) {
      'danger' => (
        Colors.white,
        const Color(0xFFEF4444),
        const Color(0xFFE11D2E),
        FontWeight.w800,
      ),
      'ghost' => (
        Colors.white,
        const Color(0xFFDADCE3),
        Vl.ink,
        FontWeight.w600,
      ),
      _ => (Vl.y, const Color(0xFFF5B900), Vl.ink, FontWeight.w800),
    };
    final shadow = kind == 'primary'
        ? [cssShadow(0, 6, 16, rgba(255, 201, 0, 0.35))]
        : (kind == 'ghost' ? Vl.shadow : null);
    return Semantics(
      onTap: onTap,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: shadow,
          gradient: kind == 'primary'
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFD43B), Color(0xFFFFC400)],
                )
              : null,
          color: kind == 'primary' ? null : bg,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: StadiumBorder(side: BorderSide(color: border, width: 1.5)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padding),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Lucide(icon!, size: iconSize, color: fg),
                    SizedBox(width: gap),
                  ],
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: vlText(fontSize, weight: weight, color: fg),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _wave = [
  6,
  10,
  14,
  8,
  18,
  12,
  22,
  9,
  15,
  24,
  11,
  7,
  16,
  20,
  10,
  26,
  13,
  18,
  9,
  22,
  14,
  8,
  19,
  25,
  12,
  7,
  16,
  10,
  21,
  13,
  8,
  17,
  11,
  23,
  9,
  14,
  6,
  10,
  5,
  4,
];

/// `VoiceNotePlayer` — the mock volunteers carry only a duration (no audio
/// `src`), so, exactly like React, playback advances a timer over the waveform.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.duration,
    this.label = 'Volunteer Voice Note',
  });
  final num duration;
  final String label;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  bool _playing = false;
  double _t = 0;
  Timer? _timer;

  void _toggle() {
    setState(() => _playing = !_playing);
    _timer?.cancel();
    if (_playing) {
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        setState(() {
          if (_t + 0.25 >= widget.duration) {
            _playing = false;
            _t = 0;
            _timer?.cancel();
          } else {
            _t += 0.25;
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pct = _t / widget.duration;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6D6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Semantics(
            onTap: _toggle,
            button: true,
            label: _playing ? 'Pause voice note' : 'Play voice note',
            excludeSemantics: true,
            child: Material(
              color: Vl.y,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _toggle,
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Center(
                    child: Lucide(
                      _playing ? 'Pause' : 'Play',
                      size: 20,
                      color: Vl.ink,
                      fill: Vl.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.label, style: vlText(13, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                ExcludeSemantics(
                  child: SizedBox(
                    height: 28,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        maxWidth: double.infinity,
                        child: Row(
                          children: [
                            for (final (i, h) in _wave.indexed) ...[
                              if (i > 0) const SizedBox(width: 3),
                              Container(
                                width: 3,
                                height: h.toDouble(),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  color:
                                      (i / _wave.length <= pct &&
                                              (_playing || _t > 0)) ||
                                          (!_playing && _t == 0 && i < 26)
                                      ? const Color(0xFFF5B900)
                                      : const Color(0xFFD3D0C6),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _playing || _t > 0
                ? formatDuration(_t)
                : formatDuration(widget.duration),
            style: vlText(
              13,
              weight: FontWeight.w700,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

class ActivityItem extends StatelessWidget {
  const ActivityItem(this.a, {super.key, this.first = true});
  final Json a;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    decoration: BoxDecoration(
      border: first ? null : const Border(top: BorderSide(color: Vl.border)),
    ),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: adImage(a['image'] as String, width: 76, height: 60),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  a['name'] as String,
                  style: vlText(16, weight: FontWeight.w800),
                ),
              ),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Lucide('CalendarDays', size: 16, color: Vl.ink),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(a['date'] as String, style: vlText(13)),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Lucide('MapPin', size: 16, color: Vl.ink),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(a['location'] as String, style: vlText(13)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        StatusBadge(a['status'] == 'Completed' ? 'completed' : 'upcoming'),
      ],
    ),
  );
}

/// `Toast` — `.vl-toast`, auto-dismiss after 2.6 s.
class VlToast extends StatefulWidget {
  const VlToast({super.key, required this.text, required this.onDone});
  final String text;
  final VoidCallback onDone;

  @override
  State<VlToast> createState() => _VlToastState();
}

class _VlToastState extends State<VlToast> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 2600), widget.onDone);
  }

  @override
  void didUpdateWidget(covariant VlToast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _t?.cancel();
      _t = Timer(const Duration(milliseconds: 2600), widget.onDone);
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: 100 + MediaQuery.paddingOf(context).bottom,
    child: Center(
      child: Enter(
        ms: 200,
        child: Semantics(
          liveRegion: true,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width - 40,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Vl.ink,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [cssShadow(0, 10, 30, rgba(0, 0, 0, 0.25))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Lucide(
                  'CheckCircle2',
                  size: 18,
                  color: Color(0xFF4ADE80),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    widget.text,
                    style: vlText(
                      14,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class VlBottomNav extends StatelessWidget {
  const VlBottomNav({super.key, required this.active});
  final String active;

  @override
  Widget build(BuildContext context) {
    const items = [
      ('Home', 'House', '/admin'),
      ('Events', 'CalendarDays', '/admin/manage/events'),
      ('Communities', 'UsersRound', '/admin/communities'),
      ('Volunteers', 'Users', '/admin/volunteers'),
      ('Reports', 'ChartNoAxesColumnIncreasing', '/admin/reports'),
    ];
    return Semantics(
      container: true,
      label: 'Admin navigation',
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Vl.border),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [cssShadow(0, 8, 28, rgba(16, 17, 22, 0.12))],
        ),
        child: Row(
          children: [
            for (final (label, icon, to) in items)
              Expanded(
                child: Semantics(
                  onTap: () => navReplace(context, to),
                  button: true,
                  selected: active == label,
                  label: label,
                  excludeSemantics: true,
                  child: Material(
                    color: active == label ? Vl.y : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => navReplace(context, to),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 8,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Lucide(icon, size: 26, color: Vl.ink),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: vlText(
                                  12,
                                  weight: active == label
                                      ? FontWeight.w700
                                      : FontWeight.w500,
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
          ],
        ),
      ),
    );
  }
}

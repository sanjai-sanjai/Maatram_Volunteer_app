import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';

/// Port of `impact-screen.tsx` (`/impact`), styled from `src/styles/impact.css`.

const _recognition = Color(0xFFFAEAFA);
const _blueBg = Color(0xFFE8F9FD);
const _pinkBg = Color(0xFFFDEBF5);
const _silver = Color(0xFFF3F3F3);
const _bronze = Color(0xFFFFF0E7);
const _bronzeEdge = Color(0xFFE59E39);

const _img = 'assets/src/impact/';

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.ink,
  double? height,
}) => mqText(size: size, weight: weight, color: color, height: height);

class _Badge {
  const _Badge(
    this.name,
    this.image,
    this.bg,
    this.detail, {
    this.progress = false,
  });
  final String name, image, detail;
  final Color bg;
  final bool progress;
}

const _badges = [
  _Badge(
    '10 Hours Club',
    'badge-10-hours.svg',
    _recognition,
    'Celebrate your first 10 hours of volunteering.',
  ),
  _Badge(
    '50 Hours Club',
    'badge-50-hours.svg',
    MqColors.surfaceYellow,
    'Celebrate 50 hours of volunteering.',
    progress: true,
  ),
  _Badge(
    'Eco Warrior',
    'badge-eco-warrior.svg',
    MqColors.successSoft,
    'Recognizing your contribution to a greener environment.',
  ),
  _Badge(
    'Education Supporter',
    'badge-education.svg',
    _blueBg,
    'Recognizing your support for students and their education.',
  ),
  _Badge(
    'Community Champion',
    'badge-community.svg',
    _pinkBg,
    'Celebrating meaningful contributions to your community.',
  ),
];

const _trophies = ['gold-trophy.png', 'silver-trophy.png', 'bronze-trophy.png'];

/// `Number.toLocaleString("en-IN")` — Indian digit grouping, up to 3 decimals.
String formatEnIn(num value) {
  final neg = value < 0;
  var v = value.abs();
  final whole = v.truncate();
  var frac = (v - whole)
      .toStringAsFixed(3)
      .substring(1)
      .replaceAll(RegExp(r'0+$'), '');
  if (frac == '.') frac = '';
  final s = whole.toString();
  String grouped;
  if (s.length <= 3) {
    grouped = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$grouped$frac';
}

Widget _contributionIcon(String category, double size) {
  final icon = switch (category) {
    'environment' => 'Sprout',
    'education' => 'GraduationCap',
    'awareness' => 'Megaphone',
    'verification' => 'ShieldCheck',
    'school' => 'School',
    'interview' => 'MessagesSquare',
    _ => 'Users',
  };
  return Lucide(
    icon,
    size: size,
    color: category == 'environment' ? MqColors.successDark : MqColors.gold,
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(
    this.title,
    this.subtitle, {
    this.crown = false,
    this.margin = const EdgeInsets.fromLTRB(0, 24, 0, 14),
  });
  final String title, subtitle;
  final bool crown;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (crown)
          const Lucide(
            'Trophy',
            size: 38,
            color: MqColors.gold,
            fill: MqColors.yellow,
          )
        else
          Container(
            width: 7,
            height: 23,
            decoration: BoxDecoration(
              color: MqColors.yellow,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _t(19, weight: FontWeight.w800, height: 1.3)),
              const SizedBox(height: 4),
              Text(subtitle, style: _t(12, color: MqColors.navy, height: 1.5)),
            ],
          ),
        ),
      ],
    ),
  );
}

class ImpactScreen extends StatefulWidget {
  const ImpactScreen({super.key});

  @override
  State<ImpactScreen> createState() => _ImpactScreenState();
}

class _ImpactScreenState extends State<ImpactScreen> {
  ImpactPeriod _period = ImpactPeriod.monthly;
  Json get _arena => MockData.I.impactArena;

  /// Progress to the 50 Hours Club.
  num get _towards50 => math.min(_arena['hours'] as num, 50);

  List<Json> get _contributors {
    final list = jsonList(_arena['contributors']).toList();
    list.sort(
      (a, b) => impactHours(b, _period).compareTo(impactHours(a, _period)),
    );
    return list;
  }

  String get _caption => switch (_period) {
    ImpactPeriod.weekly => "This week's",
    ImpactPeriod.allTime => 'Our all-time',
    _ => "This month's",
  };

  void _openPrivacy() => showMaModal<void>(
    context,
    title: 'Privacy First',
    builder: (_) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Lucide('ShieldCheck', size: 34, color: MqColors.ink),
          const SizedBox(height: 8),
          Text('Privacy First', style: _t(20, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            'Volunteers are identified by anonymous numbers. Names, photos and personal contact details are not shown on the leaderboard.',
            style: _t(12, height: 1.5),
          ),
        ],
      ),
    ),
  );

  void _openBadges() => showMaModal<void>(
    context,
    title: 'Your Achievements',
    builder: (_) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your Achievements', style: _t(20, weight: FontWeight.w800)),
          for (final b in _badges)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                children: [
                  SvgPicture.asset('$_img${b.image}', width: 44, height: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.name, style: _t(13, weight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(b.detail, style: _t(12)),
                        if (b.progress) ...[
                          const SizedBox(height: 4),
                          Semantics(
                            label: '$_towards50 of 50 volunteer hours',
                            child: MaProgress(
                              value: _arena['hours'] as num,
                              max: 50,
                              height: 8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('$_towards50 / 50 hrs', style: _t(10)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  void _openBadge(_Badge b) => showMaModal<void>(
    context,
    title: b.name,
    builder: (_) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            SvgPicture.asset('$_img${b.image}', width: 80, height: 80),
            const SizedBox(height: 15),
            Text(
              b.name,
              textAlign: TextAlign.center,
              style: _t(20, weight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              b.detail,
              textAlign: TextAlign.center,
              style: _t(12, height: 1.5),
            ),
            if (b.progress) ...[
              const SizedBox(height: 10),
              Semantics(
                label: '$_towards50 of 50 volunteer hours',
                child: MaProgress(
                  value: _arena['hours'] as num,
                  max: 50,
                  height: 8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$_towards50 / 50 hrs contributed',
                textAlign: TextAlign.center,
                style: _t(12, height: 1.5),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  void _openLeaderboard() => showMaModal<void>(
    context,
    title: 'Detailed Leaderboard',
    builder: (_) =>
        _DetailedLeaderboard(contributors: _contributors, period: _period),
  );

  @override
  Widget build(BuildContext context) {
    final contributors = _contributors;
    final totals = _arena['totals'] as Json;
    final narrow = MediaQuery.sizeOf(context).width <= 360;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return MaPage(
      active: 'Impact',
      padding: EdgeInsets.fromLTRB(
        narrow ? 12 : 16,
        24 + MediaQuery.paddingOf(context).top,
        narrow ? 12 : 16,
        180 + bottom,
      ),
      overlays: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 79 + bottom,
          child: Center(
            child: _PositionDock(
              position: _arena['position'] as int,
              hours: _arena['hours'] as num,
              narrow: narrow,
            ),
          ),
        ),
      ],
      children: [
        // header
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 6,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MaIconAction(
                    icon: 'ArrowLeft',
                    label: 'Go back',
                    onTap: () => navReplace(context, '/dashboard'),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: MqColors.yellow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(
                      child: Lucide('ChartNoAxesColumnIncreasing', size: 26),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Impact leaderboard',
                        style: _t(18, weight: FontWeight.w800, height: 1.25),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Celebrating the difference we make',
                        style: _t(11, color: MqColors.navy, height: 1.5),
                      ),
                    ],
                  ),
                ],
              ),
              MaAction(
                background: MqColors.successSoft,
                minHeight: 30,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                radius: 999,
                fontSize: 10,
                onTap: _openPrivacy,
                child: const Gap([
                  Lucide('ShieldCheck', size: 15, fill: MqColors.success),
                  Text('Privacy First'),
                ], gap: 4),
              ),
            ],
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: AspectRatio(
            aspectRatio: 669 / 223,
            child: Image.asset(
              '${_img}hero-banner.webp',
              fit: BoxFit.cover,
              semanticLabel:
                  'Your Impact Creates Change! Guiding students, creating opportunities and building a brighter future.',
            ),
          ),
        ),
        const _SectionTitle(
          'Overall Impact',
          "The collective difference we've made together.",
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
          decoration: BoxDecoration(
            color: MqColors.surfaceWarm,
            borderRadius: BorderRadius.circular(14),
            boxShadow: MqShadows.xs,
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (icon, value, label)) in [
                  ('Users', totals['volunteers'] as num, 'Active\nVolunteers'),
                  ('Clock3', totals['hours'] as num, 'Hours\nContributed'),
                  (
                    'CalendarDays',
                    totals['events'] as num,
                    'Events\nCompleted',
                  ),
                  (
                    'Clock3',
                    totals['volunteers'] == 0
                        ? 0
                        : ((totals['hours'] as num) /
                                  (totals['volunteers'] as num))
                              .round(),
                    'Avg. Hours\nper Volunteer',
                  ),
                ].indexed) ...[
                  if (i > 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: MqColors.divider,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        Lucide(
                          icon,
                          size: 28,
                          color: i == 3 ? MqColors.successDark : MqColors.gold,
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatEnIn(value),
                            style: _t(22, weight: FontWeight.w800, height: 1.3),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: _t(11, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // period switch
        Container(
          margin: const EdgeInsets.fromLTRB(0, 20, 0, 2),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: MqColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: MqShadows.sm,
          ),
          child: Semantics(
            label: 'Leaderboard period',
            container: true,
            child: Row(
              children: [
                for (final p in ImpactPeriod.values)
                  Expanded(
                    child: Semantics(
                      selected: _period == p,
                      child: MaAction(
                        background: _period == p
                            ? MqColors.yellow
                            : Colors.transparent,
                        shadow: const [],
                        minHeight: 38,
                        fontSize: 13,
                        padding: const EdgeInsets.all(5),
                        onTap: () => setState(() => _period = p),
                        child: Text(p.label),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _SectionTitle(
          'Top 3 Contributors',
          '$_caption most impactful volunteers.',
          crown: true,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 78, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (n, index) in const [1, 0, 2].indexed)
                if (index < contributors.length) ...[
                  if (n > 0) const SizedBox(width: 3),
                  Expanded(
                    flex: index == 0 ? 112 : 100,
                    child: _Winner(
                      person: contributors[index],
                      index: index,
                      period: _period,
                    ),
                  ),
                ],
            ],
          ),
        ),
        _SectionTitle(
          'Top 10 Impact Contributors',
          'The top volunteers making the biggest difference ${_period == ImpactPeriod.monthly
              ? 'this month'
              : _period == ImpactPeriod.weekly
              ? 'this week'
              : 'over time'}.',
        ),
        Semantics(
          label: 'Top 10 impact contributors',
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Leaderboard(
                contributors: contributors,
                shown: contributors,
                period: _period,
                narrow: narrow,
              ),
              const SizedBox(height: 18),
              MaAction(
                background: MqColors.surfaceYellow,
                minHeight: 44,
                fontSize: 13,
                onTap: _openLeaderboard,
                child: const Gap([
                  Text('View Detailed Leaderboard'),
                  Lucide('ArrowRight', size: 17),
                ]),
              ),
            ],
          ),
        ),
        // achievements heading
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 8,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: narrow ? 190 : 260),
                child: const _SectionTitle(
                  'Your Achievements',
                  'Badges that celebrate your contribution.',
                  margin: EdgeInsets.zero,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: MaAction(
                  minHeight: 34,
                  fontSize: 11,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  onTap: _openBadges,
                  child: const Gap([
                    Text('View All Badges'),
                    Lucide('ArrowRight', size: 12),
                  ], gap: 4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, c) {
            final w = (c.maxWidth - 24) / 3;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final b in _badges)
                  SizedBox(
                    width: w,
                    child: Material(
                      color: b.bg,
                      borderRadius: BorderRadius.circular(13),
                      elevation: 0,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () => _openBadge(b),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 90),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(13),
                            boxShadow: MqShadows.xs,
                          ),
                          child: Column(
                            children: [
                              SvgPicture.asset(
                                '$_img${b.image}',
                                width: 34,
                                height: 34,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                b.name,
                                textAlign: TextAlign.center,
                                style: _t(
                                  12,
                                  weight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Winner extends StatelessWidget {
  const _Winner({
    required this.person,
    required this.index,
    required this.period,
  });
  final Json person;
  final int index;
  final ImpactPeriod period;

  @override
  Widget build(BuildContext context) {
    final first = index == 0;
    final bg = first
        ? MqColors.surfaceYellow
        : index == 2
        ? _bronze
        : _silver;
    final edge = first
        ? MqColors.yellow
        : index == 2
        ? _bronzeEdge
        : MqColors.border;
    final badgeBg = first
        ? MqColors.yellow
        : index == 2
        ? _bronze
        : MqColors.borderSoft;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          constraints: BoxConstraints(minHeight: first ? 284 : 260),
          padding: const EdgeInsets.fromLTRB(7, 0, 7, 24),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(32),
              bottom: Radius.circular(8),
            ),
            boxShadow: MqShadows.xs,
          ),
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: 60,
                  child: Transform.translate(
                    offset: const Offset(0, -12),
                    child: SvgPicture.asset(
                      '${_img}volunteer-avatar-placeholder.svg',
                      width: 46,
                      height: 46,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 34,
                child: Center(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Volunteer '),
                        TextSpan(
                          text: '#${person['id']}',
                          style: _t(12, weight: FontWeight.w800),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: _t(11, weight: FontWeight.w800, height: 1.3),
                  ),
                ),
              ),
              SizedBox(
                height: 40,
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Lucide(
                        'GraduationCap',
                        size: 14,
                        color: MqColors.gold,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          person['role'] as String,
                          textAlign: TextAlign.center,
                          style: _t(10, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: MqColors.yellowSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${formatEnIn(impactHours(person, period))} hrs',
                      style: _t(13, weight: FontWeight.w700, height: 1.3),
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: first ? 120 : 96),
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: _contributionIcon(
                          person['category'] as String,
                          18,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          person['contribution'] as String,
                          style: _t(11, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // ::after base band
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 13,
          child: Container(
            decoration: BoxDecoration(
              color: edge,
              border: const Border(
                top: BorderSide(color: Colors.white, width: 4),
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.elliptical(60, 13),
              ),
            ),
          ),
        ),
        // trophy + rank chip
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SizedBox(
            height: 0,
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              maxHeight: 120,
              child: SizedBox(
                width: 110,
                height: 120,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: first ? -3 : -2,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            boxShadow: [
                              cssShadow(0, 4, 5, rgba(0, 0, 0, 0.18)),
                            ],
                            shape: BoxShape.circle,
                          ),
                          child: Image.asset(
                            '$_img${_trophies[index]}',
                            width: first ? 78 : 64,
                            fit: BoxFit.contain,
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
        Positioned(
          top: -12,
          left: 0,
          right: 0,
          child: Center(
            child: Transform.translate(
              offset: Offset(first ? 22 + 11 : 16 + 11, 0),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: MqShadows.xs,
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: _t(12, weight: FontWeight.w800, height: 1),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Leaderboard extends StatelessWidget {
  const _Leaderboard({
    required this.contributors,
    required this.shown,
    required this.period,
    this.narrow = false,
  });
  final List<Json> contributors, shown;
  final ImpactPeriod period;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
          decoration: const BoxDecoration(
            color: MqColors.surfaceWarm,
            border: Border(
              top: BorderSide(color: MqColors.yellow, width: 2),
              bottom: BorderSide(color: MqColors.divider),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  'Rank',
                  style: _t(11, weight: FontWeight.w700, color: MqColors.muted),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Volunteer',
                  style: _t(11, weight: FontWeight.w700, color: MqColors.muted),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                child: Text(
                  'Hours',
                  textAlign: TextAlign.center,
                  style: _t(11, weight: FontWeight.w700, color: MqColors.muted),
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: MqColors.divider)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, person) in shown.indexed)
                _row(person, contributors.indexOf(person) + 1, i),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(Json person, int rank, int listIndex) {
    final top = rank <= 3;
    final bg = switch (rank) {
      1 => MqColors.surfaceYellow,
      2 => _silver,
      3 => _bronze,
      _ => listIndex.isOdd ? MqColors.surfaceWarm : Colors.transparent,
    };
    final edge = switch (rank) {
      1 => MqColors.yellow,
      2 => MqColors.border,
      3 => _bronzeEdge,
      _ => null,
    };
    final crownColor = switch (rank) {
      2 => (MqColors.subtle, MqColors.border),
      3 => (_bronzeEdge, _bronze),
      _ => (MqColors.gold, MqColors.yellow),
    };
    return Container(
      padding: EdgeInsets.fromLTRB(edge != null ? 5 : 8, 14, 8, 14),
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          left: edge != null
              ? BorderSide(color: edge, width: 3)
              : BorderSide.none,
          bottom: const BorderSide(color: MqColors.borderSoft),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: narrow ? 26 : 32,
                height: 42,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (top) ...[
                      Lucide(
                        'Crown',
                        size: 17,
                        color: crownColor.$1,
                        fill: crownColor.$2,
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      rank.toString().padLeft(2, '0'),
                      style: _t(15, weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              SizedBox(width: narrow ? 5 : 7),
              SvgPicture.asset(
                '${_img}volunteer-avatar-placeholder.svg',
                width: narrow ? 28 : 30,
                height: narrow ? 28 : 30,
              ),
              SizedBox(width: narrow ? 5 : 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Volunteer #${person['id']}',
                      style: _t(13, weight: FontWeight.w800, height: 1.4),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      person['role'] as String,
                      style: _t(11, color: MqColors.navy, height: 1.5),
                    ),
                    Text(
                      person['city'] as String,
                      style: _t(11, color: MqColors.muted, height: 1.5),
                    ),
                  ],
                ),
              ),
              SizedBox(width: narrow ? 5 : 7),
              SizedBox(
                width: narrow ? 49 : 42,
                child: Column(
                  children: [
                    Text(
                      formatEnIn(impactHours(person, period)),
                      style: _t(20, weight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'hrs',
                      style: _t(
                        10,
                        weight: FontWeight.w500,
                        color: MqColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(
              left: (narrow ? 26 + 28 + 10 : 32 + 30 + 14).toDouble(),
              top: 2,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: _contributionIcon(person['category'] as String, 16),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    person['contribution'] as String,
                    style: _t(11, height: 1.5),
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

class _DetailedLeaderboard extends StatefulWidget {
  const _DetailedLeaderboard({
    required this.contributors,
    required this.period,
  });
  final List<Json> contributors;
  final ImpactPeriod period;

  @override
  State<_DetailedLeaderboard> createState() => _DetailedLeaderboardState();
}

class _DetailedLeaderboardState extends State<_DetailedLeaderboard> {
  String _search = '';

  bool _match(Json p) => 'Volunteer #${p['id']} ${p['city']} ${p['role']}'
      .toLowerCase()
      .contains(_search.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final shown = widget.contributors.where(_match).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Detailed Leaderboard', style: _t(20, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            '${widget.period.label} · Hours contributed',
            style: _t(12, height: 1.5),
          ),
          const SizedBox(height: 10),
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: MqColors.border),
            ),
            child: Row(
              children: [
                const Lucide('Search', size: 17, color: MqColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label: 'Search leaderboard',
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      style: _t(12),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'Search volunteer or city',
                        hintStyle: _t(12, color: MqColors.subtle),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                200,
                MediaQuery.sizeOf(context).height * 0.55,
              ),
            ),
            child: SingleChildScrollView(
              child: _Leaderboard(
                contributors: widget.contributors,
                shown: shown,
                period: widget.period,
              ),
            ),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('No volunteers found.', style: _t(12, height: 1.5)),
            ),
        ],
      ),
    );
  }
}

class _PositionDock extends StatelessWidget {
  const _PositionDock({
    required this.position,
    required this.hours,
    required this.narrow,
  });
  final int position;
  final num hours;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.sizeOf(context).width - 20, 498.0);
    return Semantics(
      label: 'Your current leaderboard position',
      container: true,
      child: Container(
        width: w,
        height: 68,
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? 10 : 14,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: MqColors.successSoft,
          border: Border.all(color: MqColors.successSoft),
          borderRadius: BorderRadius.circular(16),
          boxShadow: MqShadows.md,
        ),
        child: Row(
          children: [
            const Lucide(
              'Trophy',
              size: 32,
              color: MqColors.gold,
              fill: MqColors.yellow,
            ),
            SizedBox(width: narrow ? 7 : 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: const BoxDecoration(
                  border: Border(left: BorderSide(color: MqColors.divider)),
                ),
                child: Row(
                  children: [
                    Text(
                      '${position}th',
                      style: _t(24, weight: FontWeight.w800),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 90),
                        child: Text(
                          'Your Current Position',
                          style: _t(11, weight: FontWeight.w700, height: 1.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: narrow ? 7 : 10),
            Container(
              padding: EdgeInsets.only(left: narrow ? 6 : 10),
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: MqColors.divider)),
              ),
              child: Row(
                children: [
                  if (!narrow) ...[
                    const Lucide('Clock3', size: 25, color: MqColors.gold),
                    const SizedBox(width: 6),
                  ],
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatEnIn(hours)} hrs',
                        style: _t(14, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text('Total Contribution', style: _t(9)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

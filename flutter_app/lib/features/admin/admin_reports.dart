import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/services/report_pdf.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../core/routing/nav.dart';
import '../impact/impact_screen.dart' show formatEnIn;
import 'admin_ui.dart';
import '../../shared/widgets/floating_panel.dart';

/// Port of `src/routes/admin.reports.tsx`.
const _rep = 'assets/src/admin/reports';
const _metricIcons = {
  'volunteers': '$_rep/rep-icon-volunteers.svg',
  'calendar': '$_rep/rep-icon-calendar.svg',
  'report': '$_rep/rep-icon-report.svg',
  'rupee': '$_rep/rep-icon-rupee.svg',
};
const _notes = [
  '8 new proofs uploaded for Palm Seeds Plantation',
  'Volunteer hours up 18% compared to last month',
  '3 fund requests are waiting for approval',
];
const _headline = Color(0xFF0B1B3D);

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _range = reportPeriods.first;
  bool _rangeOpen = false, _bell = false, _exporting = false;
  String _error = '';

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _error = '';
    });
    try {
      await exportReport(_range);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not export the report: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = MockData.I.admin;
    final w = MediaQuery.sizeOf(context).width;
    return AdminFrame(
      nav: 'Reports',
      children: [
        Row(
          children: [
            const AdminBack(to: '/admin'),
            const SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: Ad.border),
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
                  Text(
                    'Reports & Analytics',
                    style: adText(14, color: Ad.navy),
                  ),
                ],
              ),
            ),
            AdRoundBtn(
              icon: 'Bell',
              label: 'Notifications',
              onTap: () => setState(() => _bell = !_bell),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Lucide('Bell', size: 24, color: Ad.ink),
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
            // React renders this avatar as a button with no action; here it opens the admin dashboard profile.
            Semantics(
              button: true,
              label: 'Admin profile',
              child: GestureDetector(
                onTap: () => navReplace(context, '/admin'),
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
                        label: 'Close',
                        child: GestureDetector(
                          onTap: () => setState(() => _bell = false),
                          child: const Lucide('X', size: 18, color: Ad.ink),
                        ),
                      ),
                    ],
                  ),
                  for (final n in _notes) ...[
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
        _hero(w),
        if (_error.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(_error, style: adText(13, color: Ad.danger)),
          ),
        _section(
          const Lucide('TrendingUp', size: 18, color: Ad.ink),
          'Impact Overview',
          _metrics(jsonList(a['reportMetrics']), w),
        ),
        _section(
          const Lucide('TrendingUp', size: 18, color: Ad.ink),
          'Volunteers Contribution',
          AdCard(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
            child: Semantics(
              label: () {
                final s = jsonList(a['contributionSeries']);
                return 'Volunteer hours from ${s.first['label']} to ${s.last['label']}: ${s.map((x) => '${x['label']} ${x['value']}').join(', ')}';
              }(),
              image: true,
              child: AspectRatio(
                aspectRatio: 560 / 266,
                child: CustomPaint(
                  painter: _ChartPainter(
                    jsonList(a['contributionSeries']),
                    (a['contributionMax'] as num).toDouble(),
                  ),
                ),
              ),
            ),
          ),
        ),
        _section(
          SvgPicture.asset('$_rep/rep-icon-trophy.svg', width: 20, height: 20),
          'Top Contributed Volunteers',
          _volunteers(jsonList(a['topContributors'])),
          link: true,
        ),
        _section(
          const Lucide('GraduationCap', size: 18, color: Ad.ink),
          'Top Performing Alumni',
          _alumni(jsonList(a['topAlumni'])),
        ),
        _insight(),
      ],
    );
  }

  Widget _hero(double w) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFF5E9C8)),
      gradient: const LinearGradient(
        begin: Alignment(-0.9, -0.4),
        end: Alignment(0.9, 0.4),
        colors: [Ad.cream1, Ad.cream2, Ad.cream3],
        stops: [0, 0.46, 1],
      ),
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -70,
          top: -70,
          child: ExcludeSemantics(
            child: SvgPicture.asset('$_rep/rep-soft-glow.svg', width: 240),
          ),
        ),
        Positioned(
          right: -40,
          bottom: -34,
          child: ExcludeSemantics(
            child: Opacity(
              opacity: 0.45,
              child: SvgPicture.asset('$_rep/rep-yellow-wave.svg', width: 240),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF2E3B2)),
                      boxShadow: Ad.shadow,
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        '$_rep/rep-icon-report.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Reports & Analytics',
                            style: adText(
                              21,
                              weight: FontWeight.w800,
                              color: _headline,
                              letterSpacingEm: -0.2 / 21,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: (w >= 560 ? 52 : 36) * 7.0,
                          ),
                          child: Text(
                            'Track volunteering performance, alumni impact and community contributions in real time.',
                            style: adText(
                              13.5,
                              color: Ad.subtext,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _pill(
                    onTap: () => setState(() => _rangeOpen = !_rangeOpen),
                    bg: Colors.white,
                    border: Ad.border,
                    shadow: Ad.shadow,
                    semantics: 'Report period: $_range',
                    expanded: _rangeOpen,
                    children: [
                      const Lucide('CalendarDays', size: 16, color: Ad.ink),
                      Text(_range, style: adText(13, weight: FontWeight.w600)),
                      const Lucide('ChevronDown', size: 14, color: Ad.ink),
                    ],
                  ),
                  _pill(
                    onTap: _exporting ? null : _export,
                    bg: Ad.yellow,
                    shadow: [cssShadow(0, 8, 18, rgba(245, 185, 0, 0.35))],
                    semantics: 'Export Report',
                    children: [
                      _exporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF10152F),
                              ),
                            )
                          : const Lucide(
                              'Download',
                              size: 16,
                              color: Color(0xFF10152F),
                            ),
                      Text(
                        _exporting ? 'Preparing…' : 'Export Report',
                        style: adText(
                          13,
                          weight: FontWeight.w700,
                          color: const Color(0xFF10152F),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (_rangeOpen)
                FloatingPanel(
                  left: true,
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(minWidth: 160),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Ad.border),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
                    ),
                    child: IntrinsicWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final r in reportPeriods)
                            Material(
                              color: r == _range
                                  ? Ad.yellowSoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() {
                                  _range = r;
                                  _rangeOpen = false;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  child: Text(
                                    r,
                                    style: adText(
                                      13,
                                      weight: FontWeight.w600,
                                      color: r == _range ? Ad.ink : Ad.navy,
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
            ],
          ),
        ),
      ],
    ),
  );

  Widget _pill({
    required VoidCallback? onTap,
    required Color bg,
    Color? border,
    List<BoxShadow>? shadow,
    required String semantics,
    bool? expanded,
    required List<Widget> children,
  }) => Semantics(
    onTap: onTap,
    button: true,
    label: semantics,
    expanded: expanded,
    excludeSemantics: true,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: shadow,
      ),
      child: Material(
        color: bg,
        shape: StadiumBorder(
          side: border == null ? BorderSide.none : BorderSide(color: border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, c) in children.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  c,
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _section(
    Widget icon,
    String title,
    Widget body, {
    bool link = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Container(
            width: 6,
            height: 24,
            decoration: BoxDecoration(
              color: Ad.yellow,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Ad.yellowSoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(child: icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: adText(17, weight: FontWeight.w800, color: _headline),
              ),
            ),
          ),
          if (link)
            InkWell(
              onTap: () => navTo(context, '/admin/manage/volunteers'),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  'View All',
                  style: adText(14, weight: FontWeight.w600, color: Ad.gold),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      body,
    ],
  );

  Widget _metrics(List<Json> ms, double w) {
    final cols = w >= 560 ? 4 : 2;
    Widget card(Json m) => Container(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Ad.border),
        borderRadius: BorderRadius.circular(18),
        boxShadow: Ad.shadow,
      ),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            margin: const EdgeInsets.only(bottom: 4),
            decoration: const BoxDecoration(
              color: Ad.yellowSoft,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset(
                _metricIcons[m['icon']]!,
                width: 24,
                height: 24,
              ),
            ),
          ),
          Text(
            m['value'] as String,
            style: adText(
              23,
              weight: FontWeight.w800,
              color: _headline,
              letterSpacingEm: -0.4 / 23,
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 11.5 * 1.25 * 2,
            child: Center(
              child: Text(
                m['label'] as String,
                textAlign: TextAlign.center,
                style: adText(11.5, color: Ad.navy, height: 1.25),
              ),
            ),
          ),
          const SizedBox(height: 5),
          AdChip(
            m['delta'] as String,
            tone: ChipTone.green,
            icon: 'TrendingUp',
          ),
        ],
      ),
    );
    final rows = <Widget>[];
    for (var i = 0; i < ms.length; i += cols) {
      if (i > 0) rows.add(const SizedBox(height: 12));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = i; j < i + cols; j++) ...[
                if (j > i) const SizedBox(width: 12),
                Expanded(child: j < ms.length ? card(ms[j]) : const SizedBox()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _ava(Json v) => Container(
    width: 46,
    height: 46,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Ad.yellowSoft, width: 2),
    ),
    child: ClipOval(
      child: adImage(v['avatar'] as String, semanticLabel: v['name'] as String),
    ),
  );

  Widget _volunteers(List<Json> vs) {
    const medals = [
      [Color(0xFFFFD84D), Color(0xFFF5B900)],
      [Color(0xFFE4E9F2), Color(0xFFA9B4C4)],
      [Color(0xFFF3A96F), Color(0xFFC97B3D)],
    ];
    return AdCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          for (final (i, v) in vs.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                border: i > 0
                    ? const Border(top: BorderSide(color: Color(0xFFF2F3F6)))
                    : null,
              ),
              child: Row(
                children: [
                  Semantics(
                    label: 'Rank ${v['rank']}',
                    excludeSemantics: true,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        gradient: LinearGradient(
                          begin: const Alignment(-0.35, -1),
                          end: const Alignment(0.35, 1),
                          colors:
                              medals[((v['rank'] as num).toInt() - 1).clamp(
                                0,
                                2,
                              )],
                        ),
                        boxShadow: [cssShadow(0, 3, 8, rgba(16, 17, 22, 0.18))],
                      ),
                      child: Center(
                        child: Text(
                          '${v['rank']}',
                          style: adText(
                            15,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _ava(v),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adText(
                            15,
                            weight: FontWeight.w700,
                            color: _headline,
                          ),
                        ),
                        Row(
                          children: [
                            const Lucide(
                              'GraduationCap',
                              size: 13,
                              color: Ad.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                v['meta'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: adText(12, color: Ad.muted),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.only(left: 12),
                    decoration: const BoxDecoration(
                      border: Border(
                        left: BorderSide(color: Color(0xFFF2F3F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: Ad.cream,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Lucide('Clock', size: 16, color: Ad.navy),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${v['hours']} hrs',
                              style: adText(
                                16,
                                weight: FontWeight.w700,
                                color: _headline,
                              ),
                            ),
                            Text(
                              'Contributed',
                              style: adText(11, color: Ad.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _alumni(List<Json> al) {
    const ranks = [
      (Ad.yellow, Color(0xFF10152F)),
      (Color(0xFFE3E8F0), Color(0xFF5A6577)),
      (Color(0xFFF7CBA4), Color(0xFF8A5A2B)),
    ];
    Widget stat(String icon, String strong, String rest) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Ad.cream,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lucide(icon, size: 13, color: Ad.muted),
          const SizedBox(width: 5),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: strong,
                    style: adText(12.5, weight: FontWeight.w700, color: Ad.ink),
                  ),
                  TextSpan(text: ' $rest'),
                ],
              ),
              style: adText(11.5, color: Ad.muted),
            ),
          ),
        ],
      ),
    );
    return AdCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          for (final (i, x) in al.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                border: i > 0
                    ? const Border(top: BorderSide(color: Color(0xFFF2F3F6)))
                    : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Semantics(
                      label: 'Rank ${x['rank']}',
                      excludeSemantics: true,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color:
                              ranks[((x['rank'] as num).toInt() - 1).clamp(
                                    0,
                                    2,
                                  )]
                                  .$1,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: Ad.shadow,
                        ),
                        child: Center(
                          child: Text(
                            '${x['rank']}',
                            style: adText(
                              13,
                              weight: FontWeight.w800,
                              color:
                                  ranks[((x['rank'] as num).toInt() - 1).clamp(
                                        0,
                                        2,
                                      )]
                                      .$2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _ava(x),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          x['name'] as String,
                          style: adText(
                            15,
                            weight: FontWeight.w700,
                            color: _headline,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Lucide(
                              'GraduationCap',
                              size: 13,
                              color: Ad.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                x['meta'] as String,
                                style: adText(12, color: Ad.muted),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            stat(
                              'UsersRound',
                              '${x['eventsLed']}',
                              'Events Led',
                            ),
                            stat(
                              'Clock',
                              '${x['hours']} hrs',
                              'Total Contribution',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 124),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFF3C4), Color(0xFFFFE08A)],
                      ),
                      border: Border.all(color: const Color(0xFFF5DFA0)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: SvgPicture.asset(
                            '$_rep/rep-icon-trophy.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            x['badge'] as String,
                            style: adText(
                              11.5,
                              weight: FontWeight.w700,
                              color: const Color(0xFF6B4E00),
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// This month in words, from the real numbers.
  Widget _liveInsight(TextSpan Function(String) s) {
    final a = MockData.I.admin;
    final counts = MockData.I.volunteers['volunteerCounts'] as Json;
    final hours = [
      for (final m in jsonList(a['contributionSeries'])) m['value'] as num,
    ];
    final now = hours.last, before = hours[hours.length - 2];
    final trend = before == 0
        ? '${formatEnIn(now)} hours were recorded'
        : '${formatEnIn(now)} hours were recorded (${now >= before ? 'up' : 'down'} ${((now - before).abs() / before * 100).round()}%)';
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'This month, '),
          s(trend),
          const TextSpan(text: ' and '),
          s('${(a['monthlyEvents'] as List).last} events'),
          const TextSpan(text: ' were completed. '),
          s('₹${formatEnIn((a['monthlyFunded'] as List).last as num)}'),
          const TextSpan(text: ' was approved for expenses. So far '),
          s(
            '${formatEnIn(counts['volunteered'] as num)} of ${formatEnIn(counts['all'] as num)} people',
          ),
          const TextSpan(text: ' have volunteered.'),
        ],
      ),
      style: adText(13.5, color: Ad.subtext, height: 1.55),
    );
  }

  Widget _insight() {
    TextSpan s(String t) => TextSpan(
      text: t,
      style: const TextStyle(fontWeight: FontWeight.w700, color: _headline),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF5E4AE)),
        gradient: const LinearGradient(
          begin: Alignment(-0.9, -0.4),
          end: Alignment(0.9, 0.4),
          colors: [Color(0xFFFFFDF0), Color(0xFFFFF6D9), Color(0xFFFFEDB0)],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            bottom: -90,
            child: ExcludeSemantics(
              child: SvgPicture.asset('$_rep/rep-soft-glow.svg', width: 260),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 12,
            child: ExcludeSemantics(
              child: CustomPaint(
                size: const Size(88, 88 * 74 / 96),
                painter: _InsightArtPainter(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Ad.yellow,
                        shape: BoxShape.circle,
                        boxShadow: [
                          cssShadow(0, 6, 14, rgba(245, 185, 0, 0.4)),
                        ],
                      ),
                      child: const Center(
                        child: Lucide(
                          'Sparkles',
                          size: 18,
                          color: Color(0xFF10152F),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'This Month’s Insight',
                      style: adText(
                        18,
                        weight: FontWeight.w800,
                        color: _headline,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 44 * 7.0),
                  child: Live.on
                      ? _liveInsight(s)
                      : Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'Volunteer participation '),
                              s('increased by 18%'),
                              const TextSpan(
                                text: ' compared to last month. A total of ',
                              ),
                              s('42 events'),
                              const TextSpan(
                                text: ' were completed, engaging ',
                              ),
                              s('4,500 volunteers'),
                              const TextSpan(text: '. '),
                              s('₹5,600'),
                              const TextSpan(
                                text:
                                    ' was funded to support volunteer contributions.',
                              ),
                            ],
                          ),
                          style: adText(13.5, color: Ad.subtext, height: 1.55),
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

/// `ContributionChart` — same viewBox (560×266) geometry as the React SVG.
class _ChartPainter extends CustomPainter {
  _ChartPainter(this.series, this.max);
  final List<Json> series;
  final double max;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 560, size.height / 266);
    const l = 44.0, r = 524.0, t = 40.0, b = 232.0, h = 266.0;
    final step = (r - l) / (series.length - 1);
    final pts = [
      for (final (i, d) in series.indexed)
        Offset(l + i * step, t + (b - t) * (1 - (d['value'] as num) / max)),
    ];
    void text(
      String s,
      Offset at,
      double size,
      Color c,
      FontWeight fw, {
      TextAlign align = TextAlign.center,
    }) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontSize: size,
            color: c,
            fontWeight: fw,
            fontFamily: 'Poppins',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = align == TextAlign.right
          ? at.dx - tp.width
          : at.dx - tp.width / 2;
      tp.paint(canvas, Offset(dx, at.dy - tp.height * 0.78));
    }

    for (var i = 0; i <= 5; i++) {
      final v = (max * i / 5).round();
      final y = t + (b - t) * (1 - v / max);
      canvas.drawLine(
        Offset(l, y),
        Offset(r, y),
        Paint()..color = const Color(0xFFEEF0F4),
      );
      text(
        formatEnIn(v),
        Offset(l - 8, y + 4),
        11,
        const Color(0xFF8A93A6),
        FontWeight.w400,
        align: TextAlign.right,
      );
    }
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final area = Path.from(line)
      ..lineTo(r, b)
      ..lineTo(l, b)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x52FFC900), Color(0x00FFC900)],
        ).createShader(const Rect.fromLTRB(0, t, 560, b)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xFFFFC900)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (i, p) in pts.indexed) {
      final last = i == pts.length - 1;
      canvas.drawCircle(p, 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        5.5,
        Paint()
          ..color = const Color(0xFFFFC900)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(p.dx - 27, p.dy - 36, 54, 24),
        const Radius.circular(12),
      );
      canvas.drawRRect(
        pill,
        Paint()..color = last ? const Color(0xFFFFC900) : Colors.white,
      );
      if (!last) {
        canvas.drawRRect(
          pill,
          Paint()
            ..color = const Color(0xFFF0E6C8)
            ..style = PaintingStyle.stroke,
        );
      }
      text(
        formatEnIn(series[i]['value'] as num),
        Offset(p.dx, p.dy - 19),
        12,
        const Color(0xFF10152F),
        last ? FontWeight.w700 : FontWeight.w600,
      );
      text(
        series[i]['label'] as String,
        Offset(p.dx, h - 10),
        12,
        last ? const Color(0xFF10152F) : const Color(0xFF8A93A6),
        last ? FontWeight.w700 : FontWeight.w500,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.series != series;
}

/// `.ad-rep-insight__art` — bars + rising arrow (viewBox 96×74).
class _InsightArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96, size.height / 74);
    final stroke = Paint()
      ..color = const Color(0xFFF5B900)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final (x, y, h, c) in [
      (6.0, 48.0, 24.0, 0xFFFFC900),
      (26.0, 38.0, 34.0, 0xFFFFC900),
      (46.0, 26.0, 46.0, 0xFFFFC900),
      (66.0, 12.0, 60.0, 0xFFF5B900),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 14, h),
          const Radius.circular(4),
        ),
        Paint()..color = Color(c),
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(6, 60)
        ..cubicTo(22, 58, 44, 48, 62, 30),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(62, 30)
        ..relativeLineTo(-2, -10)
        ..moveTo(62, 30)
        ..relativeLineTo(-10, 1),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

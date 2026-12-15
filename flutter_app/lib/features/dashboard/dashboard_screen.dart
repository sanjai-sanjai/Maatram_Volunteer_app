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
import '../../shared/widgets/app_nav.dart';
import '../../shared/widgets/overlays.dart';
import '../adventures/adventures_section.dart';
import '../account/account_ui.dart';
import 'blast_popup.dart';
import 'dashboard_entrance.dart';

/// Port of `routes/dashboard.tsx` (Student Home).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.query = const {}});
  final Map<String, String> query;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final SessionStore _session = context.read<SessionStore>();
  late bool _showEntrance;
  bool _showBlast = false;

  bool get _forceIntro =>
      widget.query['intro'] == '1' ||
      widget.query['entrance'] == '1' ||
      widget.query['quote'] == '1';

  @override
  void initState() {
    super.initState();
    _showEntrance =
        _forceIntro || _session.get('maatram-dashboard-entered') != 'true';
    _maybeBlast();
  }

  void _maybeBlast() {
    if (!_showEntrance &&
        _session.get('maatram-blast-pending') == 'true' &&
        _session.get('maatram-blast-shown') != 'true') {
      _showBlast = true;
    }
  }

  void _closeBlast() {
    _session.set('maatram-blast-shown', 'true');
    _session.remove('maatram-blast-pending');
    setState(() => _showBlast = false);
  }

  void _enterDashboard() {
    _session.set('maatram-dashboard-entered', 'true');
    if (_session.get('maatram-blast-shown') != 'true') {
      _session.set('maatram-blast-pending', 'true');
      _showBlast = true;
    }
    setState(() => _showEntrance = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_showEntrance) {
      return DashboardEntrance(
        onEnter: _enterDashboard,
        initialStage: widget.query['quote'] == '1' ? 'quote' : 'video',
      );
    }
    // Rebuild when new data arrives (registrations, notifications…).
    context.watch<MaatramState>();
    final data = MockData.I;
    final s = data.student;
    final d = data.dashboard;
    final act = data.mock['mockActive'] as Json;
    final op = data.opportunities.first;
    final pct = (op['capacity'] as num) == 0
        ? 0
        : ((op['joined'] as num) / (op['capacity'] as num) * 100).round();
    final role = _session.get('maatram-role') ?? 'student';
    final category = role == 'alumni' && !Live.on
        ? 'Alumni'
        : s['category'] as String;
    final width = math.min(MediaQuery.sizeOf(context).width, 520.0);
    final narrow = MediaQuery.sizeOf(context).width <= 390;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Center(
            child: SizedBox(
              width: width,
              child: Stack(
                children: [
                  // background radial glow + corner wave
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment.topCenter,
                          radius: 0.6,
                          colors: [
                            Color.fromRGBO(255, 247, 220, 0.42),
                            Color.fromRGBO(255, 247, 220, 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    width: 120,
                    height: 70,
                    child: Image.asset(
                      a('decorations/corner-wave-top-right.png'),
                      fit: BoxFit.contain,
                      alignment: Alignment.topRight,
                    ),
                  ),
                  ListView(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      10 + MediaQuery.paddingOf(context).top,
                      14,
                      100 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      _topbar(context),
                      _welcome(s, category),
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [cssShadow(0, 4, 10, rgba(0, 0, 0, 0.08))],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: AspectRatio(
                            aspectRatio: 755 / 271,
                            child: Image.asset(
                              a('dashboard/impact-hero.jpg'),
                              fit: BoxFit.cover,
                              semanticLabel:
                                  'Make an Impact with Maatram! Volunteer · Lead · Create Change',
                            ),
                          ),
                        ),
                      ),
                      _stats(d),
                      _sectionHead(
                        'Upcoming Opportunities',
                        trailing: _viewAll(d),
                      ),
                      _opportunityCard(op, pct),
                      const SizedBox(height: 20),
                      const AdventuresSection(),
                      const SizedBox(height: 20),
                      _sectionHead('Your Active Volunteering', green: true),
                      _activeCard(act),
                      const SizedBox(height: 20),
                      _sectionHead('Your Progress'),
                      _progressCard(d, narrow),
                      const SizedBox(height: 20),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const NavWave(),
          const BottomNav(active: 'Home'),
          if (_showBlast)
            Positioned.fill(
              child: DashboardBlastPopup(role: role, onClose: _closeBlast),
            ),
        ],
      ),
    );
  }

  Widget _roundAction(
    String icon,
    String label,
    VoidCallback onTap, {
    bool dot = false,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: [cssShadow(0, 3, 10, rgba(0, 0, 0, 0.1))],
          ),
          child: Stack(
            children: [
              Center(child: Lucide(icon, size: 22, color: MqColors.ink)),
              if (dot)
                Positioned(
                  right: 8,
                  top: 6,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFF12C2C),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topbar(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: _roundAction('Menu', 'Open menu', () => _openMenu(context)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132, maxHeight: 60),
                child: Image.asset(
                  a('brand/maatram-foundation-logo.png'),
                  fit: BoxFit.contain,
                  semanticLabel: 'Maatram Foundation',
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 44,
            child: Align(
              alignment: Alignment.centerRight,
              child: _roundAction(
                'Bell',
                'Notifications',
                () => _openNotifications(context),
                dot: hasUnread(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcome(Json s, String category) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 14),
      child: Row(
        children: [
          ClipOval(
            child: Image.asset(
              a(
                Live.on
                    ? 'dashboard/avatar-generic.png'
                    : 'dashboard/student-avatar.jpg',
              ),
              width: 62,
              height: 62,
              fit: BoxFit.cover,
              semanticLabel: 'Student profile',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${_greeting()}, ${s['firstName']}! 👋',
                    style: mqText(
                      size: 17.5,
                      height: 1.2,
                      letterSpacingEm: -0.035,
                      weight: FontWeight.w800,
                      color: const Color(0xFF080D3A),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '$category · ${s['maatramId']}',
                    style: mqText(
                      size: 12,
                      weight: FontWeight.w700,
                      color: const Color(0xFF080D3A),
                    ),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Lucide(
                          'GraduationCap',
                          size: 17,
                          color: Color(0xFF142047),
                        ),
                      ),
                      TextSpan(text: ' ${s['college']}'),
                    ],
                  ),
                  style: mqText(
                    size: 10,
                    height: 1.35,
                    color: const Color(0xFF142047),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stats(Json d) {
    Widget stat(String icon, Object value, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          children: [
            Lucide(
              icon,
              size: 24,
              strokeWidth: 1.8,
              fill: MqColors.yellow,
              color: MqColors.ink,
            ),
            const SizedBox(height: 3 + 2),
            Text(
              '$value',
              style: mqText(
                size: 20,
                height: 1.1,
                weight: FontWeight.w800,
                color: MqColors.ink,
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 9.5 * 1.15 * 2,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: mqText(
                  size: 9.5,
                  height: 1.15,
                  letterSpacingEm: -0.01,
                  color: const Color(0xFF111D46),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    const sep = VerticalDivider(
      width: 1,
      thickness: 1,
      color: Color(0xFFB8B8B8),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(4, 9, 4, 7),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(255, 255, 255, 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF0EFF0)),
        boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.1))],
      ),
      child: Semantics(
        label: 'Volunteer statistics',
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stat('CalendarDays', d['opportunities'], 'Opportunities'),
              sep,
              stat('Clock3', d['volunteerHours'], 'Volunteer Hours'),
              sep,
              stat('HandHeart', d['contributed'], 'Volunteering Contributed'),
              sep,
              stat('Award', d['impactPoints'], 'Impact Points'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHead(String title, {bool green = false, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 18,
            decoration: BoxDecoration(
              color: green ? const Color(0xFF18B52A) : MqColors.yellow,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: mqText(
                size: 15,
                height: 1.2,
                letterSpacingEm: -0.03,
                weight: FontWeight.w800,
                color: const Color(0xFF090A0E),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _viewAll(Json d) {
    return InkWell(
      onTap: () => navTo(context, '/opportunities'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('View All', style: mqText(size: 11, color: MqColors.ink)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF02727),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${d['newOpportunities']} New',
              style: mqText(
                size: 10,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Lucide('ArrowRight', size: 20, color: MqColors.ink),
        ],
      ),
    );
  }

  Widget _opportunityCard(Json op, int pct) {
    Widget meta(String icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Lucide(icon, size: 13, color: const Color(0xFF64748B)),
        const SizedBox(width: 4),
        Text(
          text,
          style: mqText(
            size: 11,
            weight: FontWeight.w600,
            height: 1.35,
            color: const Color(0xFF475569),
          ),
        ),
      ],
    );
    final remaining = (op['capacity'] as num) - (op['joined'] as num);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF0EFF0)),
        boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.08))],
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final imgW = math.max(130.0, (c.maxWidth - 12) * 0.38);
          return Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: imgW,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 180),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            asset(op['image'] as String),
                            fit: BoxFit.cover,
                            semanticLabel: 'Volunteers planting seedlings',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              op['name'] as String,
                              style: mqText(
                                size: 16.5,
                                weight: FontWeight.w800,
                                height: 1.25,
                                letterSpacingEm: -0.035,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              meta('MapPin', op['location'] as String),
                              meta('CalendarDays', op['date'] as String),
                              meta('Clock3', op['time'] as String),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Lucide(
                                'Users',
                                size: 17,
                                color: Color(0xFF0F172A),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  '${op['joined']} / ${op['capacity']} Volunteers Joined',
                                  style: mqText(
                                    size: 12.5,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            height: 8,
                            margin: const EdgeInsets.only(top: 8, bottom: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEDE8DC),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: pct / 100,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: MqColors.yellow,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.only(right: 10),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    right: BorderSide(
                                      color: Color(0xFFCBD5E1),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                                child: const Lucide(
                                  'Users',
                                  size: 24,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$remaining Slots Remaining!',
                                      style: mqText(
                                        size: 12.5,
                                        weight: FontWeight.w800,
                                        height: 1.3,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      'Click to contribute your volunteering.',
                                      style: mqText(
                                        size: 10.5,
                                        weight: FontWeight.w500,
                                        height: 1.3,
                                        color: const Color(0xFF64748B),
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
              const SizedBox(height: 12 + 4),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [cssShadow(0, 2, 8, rgba(254, 200, 2, 0.4))],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => navTo(context, '/opportunities/${op['id']}'),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Contribute',
                            style: mqText(
                              size: 14.5,
                              weight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 9),
                          const Lucide(
                            'ArrowRight',
                            size: 18,
                            color: Color(0xFF0F172A),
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
    );
  }

  Widget _activeCard(Json act) {
    Widget meta(String icon, String t) => Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Lucide(icon, size: 12, color: const Color(0xFF26334D)),
          ),
          TextSpan(text: ' $t'),
        ],
      ),
      style: mqText(size: 9.5, color: const Color(0xFF26334D)),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2F2E1)),
        gradient: cssGradient(100, const [
          Color(0xFFFBFFFB),
          Color(0xFFEEFAEE),
        ]),
        boxShadow: [cssShadow(0, 4, 10, rgba(0, 0, 0, 0.08))],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            children: [
              SizedBox(
                width: 52,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.only(right: 10),
                    decoration: const BoxDecoration(
                      border: Border(
                        right: BorderSide(color: Color(0xFFC9D8C9)),
                      ),
                    ),
                    child: const Lucide(
                      'ClipboardCheck',
                      size: 38,
                      color: Color(0xFF16A92B),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        act['name'] as String,
                        style: mqText(
                          size: 13,
                          weight: FontWeight.w800,
                          color: MqColors.ink,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            children: [
                              meta('CalendarDays', act['date'] as String),
                              meta('MapPin', act['location'] as String),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: Colors.white,
                          shape: const StadiumBorder(
                            side: BorderSide(color: Color(0xFF222222)),
                          ),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () => navTo(context, '/community'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Open Community',
                                    style: mqText(
                                      size: 9,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFF090A0E),
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  const Lucide(
                                    'ArrowRight',
                                    size: 12,
                                    color: Color(0xFF090A0E),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: 8 - 11,
            right: 10 - 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFD9F8D9),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '● ${act['status']}',
                style: mqText(
                  size: 8.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF07801C),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(Json d, bool narrow) {
    final progress = (d['progress'] as num).toDouble();
    final ring = SizedBox(
      width: 80,
      height: 80,
      child: CustomPaint(
        painter: _ConicRing(progress / 100),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${d['progress']}%',
                  style: mqText(
                    size: 18,
                    weight: FontWeight.w700,
                    height: 1.15,
                    color: MqColors.ink,
                  ).copyWith(letterSpacing: -0.5),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    'Volunteer Goal',
                    textAlign: TextAlign.center,
                    style: mqText(size: 7, height: 1.2, color: MqColors.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final detail = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        border: Border(
          left: BorderSide(color: Color(0xFFBBBBBB)),
          right: BorderSide(color: Color(0xFFBBBBBB)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🎯', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 4),
              Text(
                'Your Goal',
                style: mqText(
                  size: 10,
                  weight: FontWeight.w800,
                  color: MqColors.ink,
                ),
              ),
            ],
          ),
          Transform.translate(
            offset: const Offset(0, -4),
            child: Padding(
              padding: const EdgeInsets.only(left: 20),
              child: Text(
                'Complete ${d['goalHours']} Volunteer Hours',
                style: mqText(size: 7.5, color: const Color(0xFF142047)),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${d['completedHours']} / ${d['goalHours']} Hours',
            style: mqText(
              size: 13,
              weight: FontWeight.w700,
              color: MqColors.ink,
            ),
          ),
          Container(
            height: 7,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF0EADF),
              borderRadius: BorderRadius.circular(99),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.72,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC400),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final leaderboard = InkWell(
      onTap: () => navTo(context, '/impact'),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: cssGradient(135, const [
            Color(0xFFFFF9E9),
            Color(0xFFFFF1CF),
          ]),
        ),
        child: Row(
          mainAxisAlignment: narrow
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            const Lucide(
              'Trophy',
              size: 30,
              color: Color(0xFFB97F00),
              fill: MqColors.yellow,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${d['hoursToTop3']} more',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const TextSpan(text: '\nhours to enter the '),
                    const TextSpan(
                      text: 'Top 3!',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                style: mqText(
                  size: 8.5,
                  height: 1.35,
                  color: const Color(0xFF141414),
                ),
              ),
            ),
            const SizedBox(width: 5),
            const Lucide('ArrowRight', size: 17, color: Color(0xFF141414)),
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF0EFF0)),
        boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.1))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(flex: 90, child: Center(child: ring)),
              const SizedBox(width: 8),
              Expanded(flex: 145, child: detail),
              if (!narrow) ...[
                const SizedBox(width: 8),
                Expanded(flex: 110, child: leaderboard),
              ],
            ],
          ),
          if (narrow) ...[const SizedBox(height: 8), leaderboard],
        ],
      ),
    );
  }

  void _openMenu(BuildContext context) {
    showSideDrawer(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Image.asset(
              a('brand/maatram-foundation-logo.png'),
              width: 150,
              semanticLabel: 'Maatram Foundation',
            ),
          ),
          const SizedBox(height: 18),
          for (final (l, to) in const [
            ('My Profile', '/profile'),
            ('Opportunities', '/opportunities'),
            ('Community', '/community'),
            ('My Impact', '/impact'),
          ])
            MqListItem(
              label: l,
              onTap: () {
                Navigator.of(ctx).pop();
                navTo(context, to);
              },
            ),
          MqListItem(
            icon: 'Award',
            label: 'Welcome Animation',
            onTap: () {
              Navigator.of(ctx).pop();
              _session.remove('maatram-dashboard-entered');
              setState(() => _showEntrance = true);
            },
          ),
          MqListItem(
            icon: 'LogOut',
            label: 'Log out',
            onTap: () {
              Navigator.of(ctx).pop();
              _session.remove('maatram-dashboard-entered');
              logOut(context);
            },
          ),
        ],
      ),
    );
  }

  static String _greeting() {
    if (!Live.on) return 'Good morning';
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 17
        ? 'Good afternoon'
        : 'Good evening';
  }

  void _openNotifications(BuildContext context) {
    markNotificationsRead(context);
    final notes = (MockData.I.mock['mockNotifications'] as List).cast<String>();
    showMqSheet(
      context,
      title: 'Notifications',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final n in notes)
            MqListItem(icon: 'Bell', iconColor: MqColors.gold, label: n),
        ],
      ),
    );
  }
}

/// `conic-gradient(#ffb900 0 72%, #f2eadc 72% 100%)` ring with white inset 8px.
class _ConicRing extends CustomPainter {
  _ConicRing(this.fraction);
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      size.width / 2,
      Paint()..color = const Color(0xFFF2EADC),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * fraction,
      true,
      Paint()..color = const Color(0xFFFFB900),
    );
    canvas.drawCircle(c, size.width / 2 - 8, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _ConicRing old) => old.fraction != fraction;
}

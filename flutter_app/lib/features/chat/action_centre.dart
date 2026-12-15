import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import 'chat_modals.dart';
import 'live_chat.dart';
import '../../shared/widgets/motion.dart';

/// Action Centre pieces of `chat-screen.tsx`.

class ReportedIssue {
  const ReportedIssue({
    required this.id,
    required this.category,
    required this.description,
    required this.priority,
    required this.time,
  });
  final String id, category, description, priority, time;
}

/// How many things the volunteer still has to do for this event.
int actionsDue(Json desk) {
  final attended = desk['attendance'] != null;
  final proof = (desk['proof'] as Json?)?['status'];
  return (!attended && desk['attendanceOpen'] == true ? 1 : 0) +
      (attended && (proof == null || proof == 'rejected') ? 1 : 0) +
      (attended && desk['feedback'] == null ? 1 : 0);
}

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = const Color(0xFF111827),
  double? height,
  bool italic = false,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
  italic: italic,
);

class ActionCentreView extends StatelessWidget {
  const ActionCentreView({
    super.key,
    required this.onMarkAttendance,
    required this.onUploadProof,
    required this.reportedIssues,
    this.desk,
  });

  /// This event's records from the database; null in the demo.
  final Json? desk;
  final VoidCallback onMarkAttendance;
  final VoidCallback onUploadProof;
  final List<ReportedIssue> reportedIssues;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Hero banner with live hours counter
          Semantics(
            label: 'Volunteer Hours Summary',
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 16),
              child: AspectRatio(
                aspectRatio: 1900 / 465,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [cssShadow(0, 6, 18, rgba(0, 0, 0, 0.28))],
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/public/impact/Glossy Gold Trophy Achievement Banner.png',
                        fit: BoxFit.fill,
                      ),
                      Center(
                        child: HoursCounter(
                          hours: desk == null
                              ? null
                              : (desk!['hours'] as num? ?? 0),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 2. Title row
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Action Centre',
                    style: _t(
                      19,
                      weight: FontWeight.w700,
                    ).copyWith(letterSpacing: -0.2),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        desk == null
                            ? '${4 + reportedIssues.length} new'
                            : '${actionsDue(desk!)} to do',
                        style: _t(
                          12,
                          weight: FontWeight.w700,
                          color: const Color(0xFF9A3412),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 3. Cards
          for (final rep in reportedIssues) ...[
            _ActionCard(
              leftAccent: true,
              icon: _cardIcon(
                'AlertTriangle',
                const Color(0xFFFEEFBB),
                const Color(0xFFD97706),
              ),
              title: 'Report: ${rep.category}',
              titleColor: const Color(0xFFD97706),
              desc: rep.description,
              subtime: '${rep.time} · ${rep.id}',
              aside: const [
                StatusPill('Under Review', tone: 'amber', icon: 'Hourglass'),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (desk != null)
            ..._liveCards(context, desk!)
          else ...[
            _ActionCard(
              background: const Color(0xFFFFFBEB),
              borderColor: const Color(0xFFFEF3C7),
              onTap: onMarkAttendance,
              icon: _cardIcon(
                'Megaphone',
                const Color(0xFFFEEFBB),
                const Color(0xFFD97706),
              ),
              title: 'Mark Your Attendance!',
              titleColor: const Color(0xFFD97706),
              desc: 'Attendance for Sangamam Event is now open.',
              link: 'Click to confirm your attendance.',
              trailingArrow: true,
            ),
            const SizedBox(height: 12),
            _ActionCard(
              icon: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0xFF15803D),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Lucide(
                    'Check',
                    size: 18,
                    strokeWidth: 3,
                    color: Colors.white,
                  ),
                ),
              ),
              title: 'Attendance Marked',
              desc:
                  'You have successfully marked your attendance for this event.',
              aside: [
                const StatusPill('Confirmed', tone: 'green', icon: 'Check'),
                Text(
                  'Today, 9:15 AM',
                  style: _t(10.5, color: const Color(0xFF9CA3AF)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ActionCard(
              onTap: () async {
                final again = await showFundingReviewModal(context);
                if (again == true && context.mounted) {
                  navTo(context, '/fund-request');
                }
              },
              icon: _cardIcon(
                'Wallet',
                const Color(0xFFEFF6FF),
                const Color(0xFF1E40AF),
              ),
              title: 'Funding Request',
              desc: 'Your request is being reviewed by the admin.',
              subtime: '1d ago',
              aside: const [
                StatusPill('Under Review', tone: 'blue', icon: 'Hourglass'),
              ],
            ),
            const SizedBox(height: 12),
            _ActionCard(
              onTap: () async {
                final resubmit = await showRejectedProofModal(context);
                if (resubmit == true) onUploadProof();
              },
              icon: _cardIcon(
                'Camera',
                const Color(0xFFFEF2F2),
                const Color(0xFFDC2626),
              ),
              title: 'Proof Submission',
              desc:
                  'Your submitted proof for Palm Seeds Plantation was rejected.',
              subtime: 'Today, 11:30 AM · PRF-8924',
              aside: const [
                StatusPill('Rejected', tone: 'red', icon: 'XCircle'),
              ],
            ),
            const SizedBox(height: 12),
            _ActionCard(
              onTap: () => showThankNoteModal(context),
              icon: _cardIcon(
                'Award',
                const Color(0xFFFEF3C7),
                const Color(0xFFD97706),
              ),
              title: 'Thank You Note',
              desc:
                  'Official appreciation certificate & thank note received from Admin.',
              subtime: 'Today, 12:45 PM · CERT-2026-0914',
              aside: const [
                StatusPill('Received', tone: 'green', icon: 'Check'),
              ],
            ),
            const SizedBox(height: 12),
            _ActionCard(
              icon: _cardIcon(
                'Trophy',
                const Color(0xFFF3E8FF),
                const Color(0xFF6B21A8),
              ),
              title: 'Contribution Hours',
              desc: 'Your volunteering hours have been updated.',
              subtime: '2d ago',
              aside: const [StatusPill('Updated', tone: 'gray', icon: 'Check')],
            ),
          ],
          const SizedBox(height: 24 + 20),
          // 4. Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 80, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stay active, keep contributing\nto make an impact!',
                  style: _t(
                    13,
                    weight: FontWeight.w500,
                    italic: true,
                    color: const Color(0xFF4B5563),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 4),
                CustomPaint(size: const Size(120, 12), painter: _Swoosh()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _liveCards(BuildContext context, Json d) {
    final event = d['event'] as Json;
    final name = '${event['name']}';
    final attendance = d['attendance'] as Json?;
    final proof = d['proof'] as Json?;
    final feedback = d['feedback'] as Json?;
    final note = d['thankNote'] as Json?;
    final hours = d['hours'] as num?;
    const amber = Color(0xFFD97706);
    StatusPill pill(String status) => switch (status) {
      'approved' => const StatusPill('Approved', tone: 'green', icon: 'Check'),
      'rejected' => const StatusPill('Rejected', tone: 'red', icon: 'XCircle'),
      _ => const StatusPill('Under Review', tone: 'blue', icon: 'Hourglass'),
    };
    final cards = <Widget>[
      if (attendance == null)
        _ActionCard(
          background: const Color(0xFFFFFBEB),
          borderColor: const Color(0xFFFEF3C7),
          onTap: onMarkAttendance,
          icon: _cardIcon('Megaphone', const Color(0xFFFEEFBB), amber),
          title: d['attendanceOpen'] == true
              ? 'Mark Your Attendance!'
              : 'Attendance',
          titleColor: amber,
          desc: d['attendanceOpen'] == true
              ? 'Attendance for $name is now open.'
              : 'Attendance opens ${d['attendanceFrom']} and needs you to be at the event.',
          link: d['attendanceOpen'] == true
              ? 'Click to confirm your attendance.'
              : null,
          trailingArrow: true,
        )
      else
        _ActionCard(
          onTap: onMarkAttendance,
          icon: _cardIcon(
            'Check',
            const Color(0xFFDCFCE7),
            const Color(0xFF15803D),
          ),
          title: 'Attendance Marked',
          desc: 'You checked in ${attendance['distance']} m from the event.',
          subtime: '${attendance['markedAt']}',
          aside: const [StatusPill('Confirmed', tone: 'green', icon: 'Check')],
        ),
      if (proof != null)
        _ActionCard(
          onTap: () async {
            final again = await showProofStatus(context, proof, name);
            if (again == true) onUploadProof();
          },
          icon: _cardIcon(
            'Camera',
            const Color(0xFFFEF2F2),
            const Color(0xFFDC2626),
          ),
          title: 'Proof Submission',
          desc: proof['status'] == 'rejected'
              ? 'Your proof was not accepted. Tap to see why and send it again.'
              : 'Your proof for $name.',
          subtime: '${proof['submittedAt']} · ${proof['id']}',
          aside: [pill('${proof['status']}')],
        )
      else if (attendance != null)
        _ActionCard(
          onTap: onUploadProof,
          icon: _cardIcon('Camera', const Color(0xFFFEEFBB), amber),
          title: 'Upload Your Proof',
          titleColor: amber,
          desc: 'Add geotagged photos so your hours can be credited.',
          trailingArrow: true,
        ),
      for (final f in jsonList(d['funds']))
        _ActionCard(
          onTap: () async {
            final again = await showFundStatus(context, f, name);
            if (again == true && context.mounted) {
              navTo(context, '/fund-request?event=${event['id']}');
            }
          },
          icon: _cardIcon(
            'Wallet',
            const Color(0xFFEFF6FF),
            const Color(0xFF1E40AF),
          ),
          title: 'Funding Request · ₹${f['amount']}',
          desc: '${f['title']}',
          subtime: '${f['submittedAt']} · ${f['id']}',
          aside: [pill('${f['status']}')],
        ),
      if (feedback != null)
        _ActionCard(
          icon: _cardIcon(
            'Sparkles',
            const Color(0xFFF3E8FF),
            const Color(0xFF6B21A8),
          ),
          title: 'Your Feedback · ${feedback['rating']}/5',
          desc: jsonList(feedback['replies']).isEmpty
              ? 'Thank you. The team will read it.'
              : 'Reply: ${jsonList(feedback['replies']).last['text']}',
        ),
      if (note != null)
        _ActionCard(
          onTap: () => showThankNote(context, note, name),
          icon: _cardIcon('Award', const Color(0xFFFEF3C7), amber),
          title: 'Thank You Note',
          desc: 'An appreciation note from the Maatram team.',
          subtime: '${note['time']} · ${note['code']}',
          aside: const [StatusPill('Received', tone: 'green', icon: 'Check')],
        ),
      if (hours != null && hours > 0)
        _ActionCard(
          icon: _cardIcon(
            'Trophy',
            const Color(0xFFF3E8FF),
            const Color(0xFF6B21A8),
          ),
          title: 'Contribution Hours',
          desc: '$hours hours recorded for this event.',
          aside: [
            proof?['status'] == 'approved'
                ? const StatusPill('Verified', tone: 'green', icon: 'Check')
                : const StatusPill('Pending', tone: 'gray', icon: 'Hourglass'),
          ],
        ),
    ];
    return [
      for (final (i, c) in cards.indexed) ...[
        if (i > 0) const SizedBox(height: 12),
        c,
      ],
    ];
  }

  static Widget _cardIcon(String icon, Color bg, Color fg) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Center(child: Lucide(icon, size: 20, strokeWidth: 2.2, color: fg)),
  );
}

class _Swoosh extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = MqColors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(2, 9)
        ..cubicTo(40, 3, 80, 4, 118, 7),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.desc,
    this.titleColor = const Color(0xFF111827),
    this.link,
    this.subtime,
    this.aside = const [],
    this.onTap,
    this.trailingArrow = false,
    this.background = Colors.white,
    this.borderColor = const Color(0xFFE5E7EB),
    this.leftAccent = false,
  });
  final Widget icon;
  final String title, desc;
  final Color titleColor;
  final String? link, subtime;
  final List<Widget> aside;
  final VoidCallback? onTap;
  final bool trailingArrow;
  final Color background, borderColor;
  final bool leftAccent;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(18);
    return Semantics(
      button: onTap != null,
      child: Container(
        decoration: BoxDecoration(
          color: background,
          borderRadius: r,
          border: Border(
            left: BorderSide(
              color: leftAccent ? const Color(0xFFF59E0B) : borderColor,
              width: leftAccent ? 4 : 1.5,
            ),
            top: BorderSide(color: borderColor, width: 1.5),
            right: BorderSide(color: borderColor, width: 1.5),
            bottom: BorderSide(color: borderColor, width: 1.5),
          ),
          boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.04))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: _t(
                            13.5,
                            weight: FontWeight.w700,
                            color: titleColor,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          desc,
                          style: _t(
                            11.5,
                            weight: FontWeight.w500,
                            color: const Color(0xFF4B5563),
                            height: 1.35,
                          ),
                        ),
                        if (link != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              link!,
                              style: _t(
                                11.5,
                                weight: FontWeight.w600,
                                color: const Color(0xFF2563EB),
                                height: 1.3,
                              ),
                            ),
                          ),
                        if (subtime != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Row(
                              children: [
                                const Lucide(
                                  'Clock3',
                                  size: 12,
                                  color: Color(0xFF9CA3AF),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    subtime!,
                                    style: _t(
                                      11,
                                      color: const Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (aside.isNotEmpty) ...[
                    const SizedBox(width: 13),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < aside.length; i++) ...[
                          if (i > 0) const SizedBox(height: 4),
                          aside[i],
                        ],
                      ],
                    ),
                  ],
                  if (trailingArrow) ...[
                    const SizedBox(width: 13),
                    const Lucide(
                      'ChevronRight',
                      size: 18,
                      color: Color(0xFF1F2937),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Live "hours contributed" counter: eases up to 12h 30m 45s over 1.2s, then
/// ticks once per second.
class HoursCounter extends StatefulWidget {
  const HoursCounter({super.key, this.hours});

  /// Recorded hours for this event; null shows the running demo counter.
  final num? hours;

  @override
  State<HoursCounter> createState() => _HoursCounterState();
}

class _HoursCounterState extends State<HoursCounter>
    with SingleTickerProviderStateMixin {
  late final int _target = widget.hours == null
      ? 12 * 3600 + 30 * 60 + 45
      : (widget.hours! * 3600).round();
  int _h = 0, _m = 0, _s = 0;
  late final Ticker _ticker;
  Timer? _interval;
  late int _total = _target;

  @override
  void didUpdateWidget(HoursCounter old) {
    super.didUpdateWidget(old);
    if (widget.hours == null || widget.hours == old.hours) return;
    final t = (widget.hours! * 3600).round();
    _ticker.stop();
    _h = t ~/ 3600;
    _m = t % 3600 ~/ 60;
    _s = t % 60;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final p = math.min(elapsed.inMilliseconds / 1200, 1.0);
      final ease = 1 - math.pow(1 - p, 3);
      setState(() {
        if (p < 1) {
          _h = (ease * (_target ~/ 3600)).floor();
          _m = (ease * (_target % 3600 ~/ 60)).floor();
          _s = (ease * (_target % 60)).floor();
        } else {
          _h = _target ~/ 3600;
          _m = _target % 3600 ~/ 60;
          _s = _target % 60;
        }
      });
      if (p >= 1) _ticker.stop();
    })..start();
    if (widget.hours != null) return; // recorded hours don't tick
    _interval = Timer.periodic(const Duration(seconds: 1), (_) {
      _total += 1;
      setState(() {
        _h = _total ~/ 3600;
        _m = (_total % 3600) ~/ 60;
        _s = _total % 60;
      });
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _interval?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final numSize = vw(context, 5.2, 20, 26);
    final unitSize = vw(context, 3.6, 14, 17);
    const glow = [
      Shadow(color: Color.fromRGBO(254, 200, 2, 0.65), blurRadius: 8),
      Shadow(
        color: Color.fromRGBO(0, 0, 0, 0.85),
        offset: Offset(0, 2),
        blurRadius: 2,
      ),
    ];
    TextStyle n() => TextStyle(
      fontFamily: MqFonts.chakra,
      fontSize: numSize,
      fontWeight: FontWeight.w900,
      fontStyle: FontStyle.italic,
      color: MqColors.yellow,
      height: 1.05,
      letterSpacing: -0.5,
      shadows: glow,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    TextStyle u() => TextStyle(
      fontFamily: MqFonts.chakra,
      fontSize: unitSize,
      fontWeight: FontWeight.w700,
      fontStyle: FontStyle.italic,
      color: const Color(0xFFFDE68A),
      shadows: glow,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$_h', style: n()),
              TextSpan(text: 'h  ', style: u()),
              TextSpan(text: '$_m', style: n()),
              TextSpan(text: 'm  ', style: u()),
              TextSpan(text: _s.toString().padLeft(2, '0'), style: n()),
              TextSpan(text: 's', style: u()),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 3, bottom: 4),
          child: Text(
            'Hours Contributed',
            style:
                mqText(
                  size: vw(context, 2.7, 10, 12),
                  weight: FontWeight.w600,
                  color: Colors.white,
                ).copyWith(
                  letterSpacing: 0.15,
                  shadows: const [
                    Shadow(
                      color: Color.fromRGBO(0, 0, 0, 0.8),
                      offset: Offset(0, 1),
                      blurRadius: 3,
                    ),
                  ],
                ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color.fromRGBO(255, 255, 255, 0.1),
            border: Border.all(color: const Color.fromRGBO(254, 200, 2, 0.35)),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Lucide('CalendarDays', size: 10, color: MqColors.yellow),
              const SizedBox(width: 4),
              Text(
                'For this event Till now',
                style: mqText(
                  size: vw(context, 2.1, 8, 9.5),
                  weight: FontWeight.w500,
                  color: const Color(0xFFE5E7EB),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Floating (+) quick actions with popup menu.
class ActionCentreFab extends StatelessWidget {
  const ActionCentreFab({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onUploadProof,
    required this.onReport,
    required this.onFeedback,
    this.fundRoute = '/fund-request',
  });
  final String fundRoute;
  final bool open;
  final ValueChanged<bool> onToggle;
  final VoidCallback onUploadProof, onReport, onFeedback;

  @override
  Widget build(BuildContext context) {
    Widget item(
      String icon,
      String title,
      String sub,
      VoidCallback onTap,
    ) => Container(
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFF3F4F6)),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.04))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            onToggle(false);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Lucide(
                      icon,
                      size: 20,
                      strokeWidth: 2.2,
                      color: const Color(0xFF111827),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: _t(13.5, weight: FontWeight.w700, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: _t(
                          11,
                          color: const Color(0xFF6B7280),
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final width = math.min(290.0, MediaQuery.sizeOf(context).width - 32);
    return Stack(
      children: [
        if (open)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => onToggle(false),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(color: const Color.fromRGBO(0, 0, 0, 0.45)),
              ),
            ),
          ),
        Positioned(
          right: 16,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (open)
                Enter(
                  dy: 12,
                  scale: 0.94,
                  ms: 220,
                  curve: easeOutBack,
                  alignment: Alignment.bottomRight,
                  child: Container(
                    width: width,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFDF7),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        cssShadow(0, 20, 40, rgba(0, 0, 0, 0.25)),
                        const BoxShadow(
                          color: Color.fromRGBO(254, 200, 2, 0.35),
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          item(
                            'Camera',
                            'Upload Proof',
                            'Submit geotag photos with GPS watermark',
                            onUploadProof,
                          ),
                          const SizedBox(height: 8),
                          item(
                            'Wallet',
                            'Request Funding',
                            'Ask for financial reimbursement',
                            () => navTo(context, fundRoute),
                          ),
                          const SizedBox(height: 8),
                          item(
                            'AlertTriangle',
                            'Submit a Report',
                            'Report an issue to coordinator',
                            onReport,
                          ),
                          const SizedBox(height: 8),
                          item(
                            'Sparkles',
                            'Submit Feedback',
                            'Share your volunteer drive experience',
                            onFeedback,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Semantics(
                button: true,
                label: 'Toggle action shortcuts',
                child: GestureDetector(
                  onTap: () => onToggle(!open),
                  child: AnimatedRotation(
                    turns: open ? 0.125 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: open ? const Color(0xFF111827) : MqColors.yellow,
                        shape: BoxShape.circle,
                        boxShadow: [
                          cssShadow(0, 4, 18, rgba(254, 200, 2, 0.5)),
                        ],
                      ),
                      child: Center(
                        child: Lucide(
                          'Plus',
                          size: 28,
                          strokeWidth: 2.5,
                          color: open ? MqColors.yellow : Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

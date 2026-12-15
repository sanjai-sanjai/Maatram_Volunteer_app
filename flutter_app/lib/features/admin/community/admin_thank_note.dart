import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../admin_ui.dart';
import 'adc_ui.dart';

/// Port of `AdminThankNote.tsx`.
class AdminThankNote extends StatefulWidget {
  const AdminThankNote({super.key});

  @override
  State<AdminThankNote> createState() => _AdminThankNoteState();
}

class _AdminThankNoteState extends State<AdminThankNote> {
  String _tab = 'eligible';

  Future<void> _preview(AdminCommunityState st) async {
    final n = st.eligibleVolunteers.length;
    final sent = await showAdcModal<bool>(
      context,
      title: 'Certificate & Thank Note Preview',
      maxWidth: 460,
      builder: (ctx) => _PreviewBody(
        eventName: st.selectedCommunity['eventName'] as String,
        count: n,
        onSend: st.sendThankNotes,
      ),
    );
    final delivered = st.live ? st.thankNotesSentCount ?? 0 : n;
    if (sent == true && mounted && delivered > 0) {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: rgba(10, 12, 16, 0.85),
        pageBuilder: (ctx, _, _) => _Celebration(count: delivered),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final ok = st.eligibleVolunteers;
    final no = st.ineligibleVolunteers;
    final total = st.attendanceList.length;
    final rate = total > 0 ? (ok.length / total * 100).round() : 0;

    Widget record(
      Json v, {
      required bool eligible,
      String? reason,
    }) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: adcLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          adcAvatar(v['avatar'] as String, label: v['studentName'] as String),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        v['studentName'] as String,
                        style: adcText(14, weight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: eligible ? adcGreenSoft : adcRedSoft,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        eligible ? 'Eligible ✓' : 'Incomplete',
                        style: adcText(
                          10.5,
                          weight: FontWeight.w800,
                          color: eligible
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: v['maatramId'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' • ${v['college']}'),
                      ],
                    ),
                    style: adcText(11.5, color: adcGray),
                  ),
                ),
                const SizedBox(height: 2),
                if (eligible)
                  Wrap(
                    spacing: 10,
                    children: [
                      Text(
                        '✓ Attendance: ${v['hoursContributed']} hrs',
                        style: adcText(
                          11,
                          weight: FontWeight.w600,
                          color: const Color(0xFF15803D),
                        ),
                      ),
                      Text(
                        '✓ Proof Approved',
                        style: adcText(
                          11,
                          weight: FontWeight.w600,
                          color: const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Missing: $reason',
                      style: adcText(
                        11,
                        weight: FontWeight.w700,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return AdcPane(
      bottomBar: AdcButton(
        'Send Thank Note to Eligible Students (${ok.length})',
        icon: 'Send',
        onTap: ok.isEmpty ? null : () => _preview(st),
      ),
      children: [
        AdcSubHeader(
          title: 'Thank Note & Certification',
          sub: '${st.selectedCommunity['eventName']} • Volunteer Recognition',
          onBack: () => st.setActiveMgmtView('overview'),
        ),
        adcSummaryGrid([
          AdcSummaryCard(
            title: 'Eligible Scholars',
            icon: 'Award',
            iconColor: const Color(0xFF15803D),
            value: '${ok.length}',
            valueColor: const Color(0xFF15803D),
            sub: 'Both attendance & proof verified',
          ),
          AdcSummaryCard(
            title: 'Incomplete',
            icon: 'AlertCircle',
            iconColor: const Color(0xFFDC2626),
            value: '${no.length}',
            valueColor: const Color(0xFFDC2626),
            sub: 'Missing attendance or proof',
          ),
          AdcSummaryCard(
            title: 'Total Scholars',
            icon: 'Users',
            iconColor: adcGray,
            value: '$total',
            sub: 'Total registered volunteers',
          ),
          AdcSummaryCard(
            title: 'Completion Rate',
            icon: 'CheckCircle2',
            iconColor: adcAmber,
            value: '$rate%',
            valueColor: adcAmber,
            sub: 'Met certification criteria',
          ),
        ]),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF9C3),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Lucide('HelpCircle', size: 18, color: Color(0xFFB45309)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(
                        text: 'Strict Thank Note Criteria:\n',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text:
                            'Scholars are eligible for the official Maatram Certificate ONLY IF their attendance was marked on-site AND their GPS geotag proof photo was verified & approved by an admin.',
                      ),
                    ],
                  ),
                  style: adcText(
                    12,
                    color: const Color(0xFF854D0E),
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        AdcSubTabs(
          tabs: [
            ('eligible', 'CheckCircle2', 'Completed Event', ok.length),
            ('ineligible', 'AlertCircle', 'Incomplete Requirements', no.length),
          ],
          value: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        if (_tab == 'eligible') ...[
          if (ok.isEmpty)
            adcEmpty(
              'No eligible scholars yet',
              'Approve pending photo proofs in Proof Verification to qualify scholars.',
              icon: 'Award',
            ),
          for (final (v, _) in ok) record(v, eligible: true),
        ] else ...[
          if (no.isEmpty)
            adcEmpty(
              'All volunteers have met requirements!',
              '',
              icon: 'CheckCircle2',
            ),
          for (final (v, reason) in no)
            record(v, eligible: false, reason: reason),
        ],
      ],
    );
  }
}

class _PreviewBody extends StatefulWidget {
  const _PreviewBody({
    required this.eventName,
    required this.count,
    required this.onSend,
  });
  final String eventName;
  final int count;
  final Future<bool> Function() onSend;

  @override
  State<_PreviewBody> createState() => _PreviewBodyState();
}

class _PreviewBodyState extends State<_PreviewBody> {
  bool _sending = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Transform.translate(
        offset: const Offset(0, -12),
        child: Text(
          'Ready to send to ${widget.count} eligible volunteers',
          style: adcText(12, color: adcGray),
        ),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: adcLine),
          boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.06))],
        ),
        child: adImage(
          '/assets/impact/maatram-thank-you-certificate-template.png',
          fit: BoxFit.fitWidth,
          semanticLabel: 'Maatram Certificate Preview',
        ),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: adcFaint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Personalized Note Preview:',
              style: adcText(12.5, weight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text:
                        '"Dear Scholar, On behalf of the entire Maatram Foundation team, we express our heartfelt gratitude for your dedicated volunteering at ',
                  ),
                  TextSpan(
                    text: widget.eventName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(
                    text:
                        '. Your service and enthusiasm inspire our entire community!"',
                  ),
                ],
              ),
              style: adcText(12.5, color: adcGray7, height: 1.45),
            ),
            const SizedBox(height: 6),
            Text(
              '• Individual personalized name & certificate ID automatically injected.\n• Official digital certificate will appear directly in their student profile.',
              style: adcText(11, color: adcGray, height: 1.45),
            ),
          ],
        ),
      ),
      Row(
        children: [
          Expanded(
            flex: 10,
            child: AdcButton(
              'Cancel',
              kind: AdcBtnKind.ghost,
              onTap: _sending ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 15,
            child: AdcButton(
              _sending
                  ? 'Sending Certificates...'
                  : 'Confirm & Dispatch (${widget.count})',
              icon: _sending ? null : 'Send',
              busy: _sending,
              onTap: () {
                setState(() => _sending = true);
                _t = Timer(const Duration(milliseconds: 1200), () async {
                  final ok = await widget.onSend();
                  if (!mounted) return;
                  setState(() => _sending = false);
                  // ignore: use_build_context_synchronously, mounted is checked above
                  if (ok) Navigator.of(context).pop(true);
                });
              },
            ),
          ),
        ],
      ),
    ],
  );
}

class _Celebration extends StatefulWidget {
  const _Celebration({required this.count});
  final int count;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  )..repeat();
  final _rnd = math.Random();
  late final _pieces = [
    for (var i = 0; i < 25; i++)
      (
        left: (i * 4 + _rnd.nextDouble() * 3) / 100,
        top: _rnd.nextDouble() * 0.2,
        delay: (i % 5) * 0.3 / 2.5,
        color: const [
          Color(0xFFFEC802),
          Color(0xFF10B981),
          Color(0xFF3B82F6),
          Color(0xFFF59E0B),
          Color(0xFFEF4444),
        ][i % 5],
      ),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        if (!reduce)
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Stack(
              children: [
                for (final p in _pieces)
                  Builder(
                    builder: (context) {
                      final t = Curves.easeIn.transform(
                        ((_c.value - p.delay) % 1 + 1) % 1,
                      );
                      return Positioned(
                        left: p.left * size.width,
                        top: p.top * size.height - 20 + 370 * t,
                        child: Opacity(
                          opacity: 1 - t,
                          child: Transform.rotate(
                            angle: t * 4 * math.pi,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: p.color,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFEF9C3),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Lucide(
                            'Award',
                            size: 36,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '🎉 Thank You Notes Dispatched!',
                          textAlign: TextAlign.center,
                          style: adcText(20, weight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text:
                                  'Successfully delivered official Maatram Appreciation Certificates & personalized notes to ',
                            ),
                            TextSpan(
                              text: '${widget.count}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: adcInk,
                              ),
                            ),
                            const TextSpan(text: ' eligible scholars!'),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: adcText(13.5, color: adcGray6, height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 18),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: adcFaint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "✓ In-app congratulatory alerts sent\n✓ Certificates stored in scholars' Impact Portfolios",
                          style: adcText(
                            12,
                            weight: FontWeight.w600,
                            color: const Color(0xFF15803D),
                            height: 1.5,
                          ),
                        ),
                      ),
                      AdcButton(
                        'Done & Return',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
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

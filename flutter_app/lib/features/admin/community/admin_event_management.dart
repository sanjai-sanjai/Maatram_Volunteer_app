import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../admin_ui.dart';
import 'adc_ui.dart';
import 'admin_attendance_review.dart';
import 'admin_feedback_review.dart';
import 'admin_proof_verification.dart';
import 'admin_requested_funds.dart';
import 'admin_thank_note.dart';

/// Port of `AdminEventManagement.tsx` — overview + sub-view router.
class AdminEventManagement extends StatelessWidget {
  const AdminEventManagement({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    switch (st.activeMgmtView) {
      case 'attendance':
        return const AdminAttendanceReview();
      case 'proofs':
        return const AdminProofVerification();
      case 'funds':
        return const AdminRequestedFunds();
      case 'feedback':
        return const AdminFeedbackReview();
      case 'thank-note':
        return const AdminThankNote();
    }
    if (st.live && !st.deskLoaded) {
      return Center(
        child: st.deskError == null
            ? const CircularProgressIndicator(color: adcYellow)
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      st.deskError!,
                      textAlign: TextAlign.center,
                      style: adcText(13, color: adcRed),
                    ),
                    const SizedBox(height: 12),
                    AdcButton('Try again', onTap: st.loadDesk),
                  ],
                ),
              ),
      );
    }
    // The demo keeps its showcase numbers; real events show real zeros.
    int orDefault(int n, int d) => n == 0 && !st.live ? d : n;
    final total = orDefault(st.attendanceList.length, 50);
    final marked = orDefault(
      st.attendanceList.where((a) => a['status'] == 'Marked').length,
      42,
    );
    final notMarked = orDefault(
      st.attendanceList.where((a) => a['status'] == 'Not Marked').length,
      8,
    );
    final pendingProofs = orDefault(
      st.proofsList.where((p) => p['status'] == 'pending').length,
      28,
    );
    final pendingFunds = orDefault(
      st.fundsList.where((f) => f['status'] == 'pending').length,
      5,
    );
    final feedback = orDefault(st.feedbackList.length, 12);
    final eligible = orDefault(st.eligibleVolunteers.length, 36);
    final c = st.selectedCommunity;

    Widget stat(String icon, Color color, int v, String label, bool first) =>
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(left: BorderSide(color: adcLine)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Lucide(icon, size: 16, strokeWidth: 2.4, color: color),
                    const SizedBox(width: 6),
                    Text(
                      '$v',
                      style: adcText(20, weight: FontWeight.w800, height: 1.1),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adcText(10.5, weight: FontWeight.w500, color: adcGray),
                ),
              ],
            ),
          ),
        );

    Widget card(
      String view,
      String icon,
      String title,
      String sub,
      String badge,
    ) => Semantics(
      onTap: () => st.setActiveMgmtView(view),
      button: true,
      label: '$title, $badge',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.02))],
        ),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: adcSoft),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => st.setActiveMgmtView(view),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF9C3),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFFDE68A),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Lucide(
                        icon,
                        size: 24,
                        strokeWidth: 2.2,
                        color: adcInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: adcText(15, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          sub,
                          style: adcText(12, color: adcGray, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF9C3),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      badge,
                      style: adcText(11.5, weight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Lucide(
                    'ChevronRight',
                    size: 18,
                    strokeWidth: 2.4,
                    color: adcInk,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return AdcPane(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 4),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFFDF7), Color(0xFFFFFBEA)],
            ),
            boxShadow: [cssShadow(0, 4, 18, rgba(254, 200, 2, 0.1))],
          ),
          child: Stack(
            children: [
              Positioned(top: -20, right: -20, child: _glow(90, 90, 0.25)),
              Positioned(bottom: -30, right: -10, child: _glow(140, 80, 0.3)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF9C3),
                            borderRadius: BorderRadius.circular(9999),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: adcGreen,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                st.live ? '${c['eventStatus']}' : 'Live Event',
                                style: adcText(
                                  11,
                                  weight: FontWeight.w700,
                                  color: const Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        const Lucide(
                          'ChevronRight',
                          size: 18,
                          strokeWidth: 2.4,
                          color: adcInk,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          width: 92,
                          height: 60,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: adImage(
                              '/assets/impact/event-volunteer-silhouette-clean.png',
                              fit: BoxFit.contain,
                              semanticLabel: 'Volunteers',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (c['name'] as String).contains('Sangamam')
                                    ? 'Sangamam Volunteering Event'
                                    : c['eventName'] as String,
                                style: adcText(16, weight: FontWeight.w800),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Lucide(
                                        'Calendar',
                                        size: 13,
                                        strokeWidth: 2.2,
                                        color: adcInk,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        (c['eventDate'] as String?) ??
                                            'Nov 02, 2026',
                                        style: adcText(
                                          11.5,
                                          weight: FontWeight.w500,
                                          color: adcGray6,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '|',
                                    style: adcText(
                                      11.5,
                                      color: const Color(0xFF9CA3AF),
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Lucide(
                                        'MapPin',
                                        size: 13,
                                        strokeWidth: 2.2,
                                        color: adcInk,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        st.live
                                            ? '${c['eventLocation']}'
                                                  .split(',')
                                                  .first
                                            : 'Chennai, Tamil Nadu',
                                        style: adcText(
                                          11.5,
                                          weight: FontWeight.w500,
                                          color: adcGray6,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.only(top: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: rgba(0, 0, 0, 0.06)),
                        ),
                      ),
                      child: Row(
                        children: [
                          stat(
                            'Users',
                            adcInk,
                            total,
                            'Total Volunteers',
                            true,
                          ),
                          stat(
                            'CheckCircle2',
                            adcGreen,
                            marked,
                            'Attendance Marked',
                            false,
                          ),
                          stat(
                            'XCircle',
                            const Color(0xFFDC2626),
                            notMarked,
                            'Not Marked',
                            false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        card(
          'attendance',
          'CalendarCheck',
          'Attendance Review',
          'View and manage attendance records',
          '$marked / $total',
        ),
        const SizedBox(height: 12),
        card(
          'proofs',
          'FileCheck2',
          'Proof Verification',
          'Verify submitted proofs and photos',
          '$pendingProofs Pending',
        ),
        const SizedBox(height: 12),
        card(
          'funds',
          'Wallet',
          'Requested Funds',
          'Review funding requests from volunteers',
          '$pendingFunds Pending',
        ),
        const SizedBox(height: 12),
        card(
          'feedback',
          'MessageSquare',
          'Feedback Review',
          'Read and respond to feedback',
          st.live ? '$feedback Received' : '$feedback New',
        ),
        const SizedBox(height: 12),
        card(
          'thank-note',
          'Award',
          'Thank Note',
          'Send appreciation to eligible volunteers',
          '$eligible Eligible',
        ),
      ],
    );
  }

  static Widget _glow(double w, double h, double a) => ExcludeSemantics(
    child: Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.all(Radius.elliptical(w / 2, h / 2)),
        gradient: RadialGradient(
          colors: [
            rgba(254, 200, 2, a),
            rgba(254, 200, 2, a < 0.3 ? 0.05 : 0.08),
            rgba(254, 200, 2, 0),
          ],
          stops: const [0, 0.65, 1],
        ),
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../admin_ui.dart';
import 'adc_ui.dart';
import 'admin_requested_funds.dart' show showAdcRejectDialog;

/// Port of `AdminProofVerification.tsx`.
class AdminProofVerification extends StatefulWidget {
  const AdminProofVerification({super.key});

  @override
  State<AdminProofVerification> createState() => _AdminProofVerificationState();
}

List<String> _photos(Json p) {
  final l = (p['photoUrls'] as List?)?.cast<String>() ?? const <String>[];
  return l.isNotEmpty ? l : [p['photoUrl'] as String];
}

class _AdminProofVerificationState extends State<AdminProofVerification> {
  String _tab = 'pending';

  Future<bool> _reject(AdminCommunityState st, Json p) async {
    final reason = await showAdcRejectDialog(
      context,
      title: 'Reject Photo Proof',
      confirm: 'Confirm Reject',
      reasonLabel: 'Common Reasons',
      noteLabel: 'Additional Feedback / Note (Optional)',
      reasons: const [
        'Photo is blurry / Low clarity',
        'Outside event radius (> 300m)',
        'Face or volunteer ID not visible',
        'Duplicate / Stock photo detected',
        'No volunteer activity shown',
      ],
      notePlaceholder: 'Explain what the student needs to re-upload...',
      intro: TextSpan(
        children: [
          const TextSpan(text: 'Provide a clear reason for rejecting '),
          TextSpan(
            text: p['studentName'] as String,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const TextSpan(
            text: "'s submission. A feedback note will be sent automatically.",
          ),
        ],
      ),
      footer: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Lucide('CheckCircle2', size: 14, color: Color(0xFF15803D)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Student will be granted permission to re-submit proof immediately.',
                style: adcText(12, color: const Color(0xFF15803D)),
              ),
            ),
          ],
        ),
      ),
    );
    if (reason == null) return false;
    return st.rejectProof(p['id'] as String, reason);
  }

  Future<void> _audit(AdminCommunityState st, Json p) => showAdcModal<void>(
    context,
    title: 'Geotag Proof Audit',
    maxWidth: 460,
    builder: (ctx) => _AuditBody(
      proof: p,
      community: st.selectedCommunity,
      onApprove: () async {
        final done = await st.approveProof(p['id'] as String);
        if (done && ctx.mounted) Navigator.of(ctx).pop();
      },
      onReject: () async {
        final done = await _reject(st, p);
        if (done && ctx.mounted) Navigator.of(ctx).pop();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final all = st.proofsList;
    List<Json> by(String s) => all.where((p) => p['status'] == s).toList();
    final shown = by(_tab);
    return AdcPane(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        AdcSubHeader(
          title: 'Proof Verification',
          sub: '${st.selectedCommunity['eventName']} • GPS Geotag Audit',
          onBack: () => st.setActiveMgmtView('overview'),
        ),
        adcSummaryGrid([
          AdcSummaryCard(
            title: 'Submitted',
            icon: 'Clock',
            iconColor: adcGray,
            value: '${all.length}',
            sub: 'Total photo proofs',
          ),
          AdcSummaryCard(
            title: 'Pending',
            icon: 'Clock',
            iconColor: adcAmber,
            value: '${by('pending').length}',
            valueColor: adcAmber,
            sub: 'Requires verification',
          ),
          AdcSummaryCard(
            title: 'Approved',
            icon: 'CheckCircle2',
            iconColor: const Color(0xFF15803D),
            value: '${by('approved').length}',
            valueColor: const Color(0xFF15803D),
            sub: 'Eligible for Thank Note',
          ),
          AdcSummaryCard(
            title: 'Rejected',
            icon: 'XCircle',
            iconColor: const Color(0xFFDC2626),
            value: '${by('rejected').length}',
            valueColor: const Color(0xFFDC2626),
            sub: 'Resubmission allowed',
          ),
        ]),
        AdcSubTabs(
          tabs: [
            ('pending', 'Clock', 'Pending', by('pending').length),
            ('approved', 'CheckCircle2', 'Approved', by('approved').length),
            ('rejected', 'XCircle', 'Rejected', by('rejected').length),
          ],
          value: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        if (shown.isEmpty)
          adcEmpty(
            'No proofs in $_tab',
            'All submissions in this category are up to date.',
            icon: 'CheckCircle2',
          ),
        for (final p in shown) ...[_card(st, p), const SizedBox(height: 12)],
      ],
    );
  }

  Widget _card(AdminCommunityState st, Json p) {
    final status = p['status'] as String;
    final (bg, fg) = switch (status) {
      'approved' => (adcGreenSoft, const Color(0xFF15803D)),
      'rejected' => (adcRedSoft, const Color(0xFFDC2626)),
      _ => (adcAmberSoft, const Color(0xFFB45309)),
    };
    final photos = _photos(p);
    final c = st.selectedCommunity;
    final gps = p['gps'] as Json?;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: adcLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              adcAvatar(
                p['avatar'] as String,
                size: 42,
                label: p['studentName'] as String,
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
                            p['studentName'] as String,
                            style: adcText(14, weight: FontWeight.w700),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            status.toUpperCase(),
                            style: adcText(
                              10.5,
                              weight: FontWeight.w800,
                              color: fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: p['maatramId'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: ' • ${p['submittedAt']}'),
                        ],
                      ),
                      style: adcText(11.5, color: adcGray),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            button: true,
            label: 'Open proof photos for ${p['studentName']}',
            child: GestureDetector(
              onTap: () => _audit(st, p),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 200,
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: 0.94,
                        child: adImage(
                          photos.first,
                          semanticLabel: 'Proof submission',
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: rgba(0, 0, 0, 0.72),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '📷 ${photos.length} Photo${photos.length != 1 ? 's' : ''}',
                                style: adcText(
                                  11,
                                  weight: FontWeight.w700,
                                  color: adcYellow,
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Lucide(
                                'Eye',
                                size: 12,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: GeotagStrip(
                          community: c,
                          gps: gps,
                          proof: p,
                          large: false,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 8),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Activity Note: ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text:
                        (p['studentNotes'] as String?) ??
                        (p['activityNote'] as String?) ??
                        (st.live
                            ? 'No note added'
                            : 'Field planting completed'),
                  ),
                ],
              ),
              style: adcText(12, color: adcGray6, height: 1.4),
            ),
          ),
          if (status == 'rejected' && p['rejectionReason'] != null)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Rejection Note: ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: p['rejectionReason'] as String),
                      ],
                    ),
                    style: adcText(11.5, color: const Color(0xFF991B1B)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Scholar has been notified and can submit replacement photos.',
                    style: adcText(10.5, color: const Color(0xFFB91C1C)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AdcButton(
                  'Full View',
                  icon: 'Eye',
                  kind: AdcBtnKind.ghost,
                  fontSize: 12.5,
                  onTap: () => _audit(st, p),
                ),
              ),
              if (status != 'approved') ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AdcButton(
                    'Approve',
                    icon: 'Check',
                    fontSize: 12.5,
                    onTap: () => st.approveProof(p['id'] as String),
                  ),
                ),
              ],
              if (status != 'rejected') ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AdcButton(
                    'Reject',
                    icon: 'X',
                    kind: AdcBtnKind.danger,
                    fontSize: 12.5,
                    onTap: () => _reject(st, p),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Dark geotag overlay strip (mini map + Maatram stamp + coordinates).
class GeotagStrip extends StatelessWidget {
  const GeotagStrip({
    super.key,
    required this.community,
    required this.gps,
    required this.proof,
    required this.large,
  });
  final Json community, proof;
  final Json? gps;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final f = large ? 1.05 : 1.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: rgba(10, 12, 16, large ? 0.94 : 0.92),
      child: Row(
        children: [
          const _MiniMap(),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      '★ MAATRAM FOUNDATION',
                      style: adcText(
                        10.5 * f,
                        weight: FontWeight.w800,
                        color: adcYellow,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          large ? 'OFFICIAL EVENT GEOTAG' : 'OFFICIAL GEOTAG',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adcText(
                            large ? 8.5 : 8,
                            weight: FontWeight.w700,
                            color: const Color(0xFFBFDBFE),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '${community['name']} · ${community['eventName']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adcText(
                    large ? 11.5 : 10.5,
                    weight: large ? FontWeight.w800 : FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  (gps?['locationName'] as String?) ??
                      (proof['locationName'] as String?) ??
                      community['eventLocation'] as String,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adcText(
                    large ? 10 : 9.5,
                    color: const Color(0xFF9CA3AF),
                  ),
                ),
                const SizedBox(height: 1),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '📍 ${gps != null ? '${gps!['latitude']}, ${gps!['longitude']}' : '13.0067° N, 80.0033° E'}',
                      style: adcText(
                        large ? 10 : 9.5,
                        weight: FontWeight.w700,
                        color: const Color(0xFFFDE68A),
                      ),
                    ),
                    if (large)
                      Text(
                        '🕒 ${(gps?['timestamp'] as String?) ?? proof['submittedAt']}',
                        style: adcText(9.5, color: const Color(0xFF93C5FD)),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: rgba(34, 197, 94, 0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '±${(gps?['accuracy'] as String?) ?? (large ? '3.8m' : '4.2m')}',
                        style: adcText(
                          8.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF4ADE80),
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
    );
  }
}

class _MiniMap extends StatelessWidget {
  const _MiniMap();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: Color(0xFF86EFAC),
              shape: BoxShape.circle,
            ),
          ),
          Container(width: 48, height: 2, color: const Color(0xFF94A3B8)),
          Container(width: 2, height: 48, color: const Color(0xFF94A3B8)),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
          Positioned(
            bottom: 1,
            child: Text(
              'MAP VIEW',
              style: adcText(
                7,
                weight: FontWeight.w800,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AuditBody extends StatefulWidget {
  const _AuditBody({
    required this.proof,
    required this.community,
    required this.onApprove,
    required this.onReject,
  });
  final Json proof, community;
  final VoidCallback onApprove, onReject;

  @override
  State<_AuditBody> createState() => _AuditBodyState();
}

class _AuditBodyState extends State<_AuditBody> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.proof;
    final photos = _photos(p);
    final i = _i.clamp(0, photos.length - 1);
    Widget nav(String icon, String label, VoidCallback onTap) => Semantics(
      onTap: onTap,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: rgba(0, 0, 0, 0.55),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(child: Lucide(icon, size: 20, color: Colors.white)),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Transform.translate(
          offset: const Offset(0, -12),
          child: Text(
            '${p['studentName']} (${p['maatramId']})',
            style: adcText(12, color: adcGray),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF9C3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Lucide('Info', size: 16, color: Color(0xFFB45309)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Instruction by Admin:\n• Ensure active tree plantation or on-field service is visible.\n• Verify geotag coordinates fall inside the designated 300m event zone.\n• Check timestamp matches event hours (9:00 AM – 1:00 PM).',
                  style: adcText(
                    11.5,
                    color: const Color(0xFF854D0E),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Submitted Proof Photos (${photos.length})',
                style: adcText(12, weight: FontWeight.w700, color: adcGray7),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: adcAmberSoft,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                'Photo ${i + 1} of ${photos.length}',
                style: adcText(11, weight: FontWeight.w700, color: adcAmberInk),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 280,
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                adImage(
                  photos[i],
                  fit: BoxFit.cover,
                  semanticLabel: 'Proof view ${i + 1}',
                ),
                if (photos.length > 1) ...[
                  Positioned(
                    left: 8,
                    top: 0,
                    bottom: 60,
                    child: Center(
                      child: nav(
                        'ChevronLeft',
                        'Previous photo',
                        () => setState(
                          () => _i = i > 0 ? i - 1 : photos.length - 1,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 0,
                    bottom: 60,
                    child: Center(
                      child: nav(
                        'ChevronRight',
                        'Next photo',
                        () => setState(
                          () => _i = i < photos.length - 1 ? i + 1 : 0,
                        ),
                      ),
                    ),
                  ),
                ],
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: GeotagStrip(
                    community: widget.community,
                    gps: p['gps'] as Json?,
                    proof: p,
                    large: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (photos.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (idx, ph) in photos.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        onTap: () => setState(() => _i = idx),
                        button: true,
                        selected: idx == i,
                        label: 'Thumb ${idx + 1}',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => setState(() => _i = idx),
                          child: Container(
                            width: 56,
                            height: 56,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: idx == i
                                    ? adcYellow
                                    : const Color(0xFFD1D5DB),
                                width: idx == i ? 2.5 : 1,
                              ),
                            ),
                            child: adImage(ph),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: adcSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Event Geofence Check',
                      style: adcText(
                        12,
                        weight: FontWeight.w700,
                        color: adcGray7,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: adcGreenSoft,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      'Within 300m Radius',
                      style: adcText(
                        11,
                        weight: FontWeight.w700,
                        color: const Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 110,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: const RadialGradient(
                    colors: [
                      Color(0xFF86EFAC),
                      Color(0xFFE2E8F0),
                      Color(0xFFCBD5E1),
                    ],
                    stops: [0.1, 0.6, 1],
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        color: rgba(22, 163, 74, 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: adcGreen, width: 1.5),
                      ),
                    ),
                    const Lucide('MapPin', size: 20, color: Color(0xFFDC2626)),
                    Positioned(
                      bottom: 6,
                      child: Text(
                        'Distance: 64 meters from venue center',
                        style: adcText(
                          10,
                          weight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              flex: 10,
              child: AdcButton(
                'Reject Proof',
                icon: 'X',
                kind: AdcBtnKind.danger,
                onTap: widget.onReject,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 12,
              child: AdcButton(
                'Approve Proof',
                icon: 'CheckCircle2',
                onTap: widget.onApprove,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

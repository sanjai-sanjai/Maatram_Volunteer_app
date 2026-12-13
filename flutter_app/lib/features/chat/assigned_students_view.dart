import 'package:material_ui/material_ui.dart';

import '../../core/data/candidate.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import 'student_verification_detail.dart';

/// Port of `assigned-students-view.tsx` (rendered inside the chat's Assigned tab).
///
/// The React file also contains a legacy verification modal (`openDetailsModal`)
/// that no control opens; cards open the full detail page instead, as here.
class AssignedStudentsView extends StatefulWidget {
  const AssignedStudentsView({
    super.key,
    this.initialStudentId,
    this.onScrollTop,
    this.onBottomBarChanged,
  });

  /// `?student=` deep link (id or application number).
  final String? initialStudentId;
  final VoidCallback? onScrollTop;

  /// The detail page owns a fixed bottom bar that replaces the chat composer.
  final ValueChanged<Widget?>? onBottomBarChanged;

  @override
  State<AssignedStudentsView> createState() => _AssignedStudentsViewState();
}

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = const Color(0xFF111827),
  double? height,
  double? ls,
  String? family,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
).copyWith(letterSpacing: ls, fontFamily: family);

class _AssignedStudentsViewState extends State<AssignedStudentsView> {
  final List<Candidate> _candidates = Candidate.initial();
  String _filter = 'All';
  final _search = TextEditingController();
  String? _detailId;
  final _detailKey = GlobalKey<StudentVerificationDetailState>();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    final id = widget.initialStudentId;
    if (id != null) {
      for (final c in _candidates) {
        if (c.id == id || c.applicationNo == id) _detailId = c.id;
      }
      if (_detailId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _publishBar());
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _publishBar() {
    widget.onBottomBarChanged?.call(
      _detailId == null
          ? null
          : SvBottomBar(
              onBack: _closeDetail,
              onProceed: () => _detailKey.currentState?.openAudit(),
            ),
    );
  }

  void _openDetail(Candidate c) {
    setState(() => _detailId = c.id);
    _publishBar();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.onScrollTop?.call(),
    );
  }

  void _closeDetail() {
    setState(() => _detailId = null);
    _publishBar();
  }

  void _updateStatus(String id, String status, String? notes) {
    setState(() {
      final i = _candidates.indexWhere((c) => c.id == id);
      if (i >= 0) {
        _candidates[i] = _candidates[i].copyWith(
          status: status,
          verifiedAt: 'Today · Just now',
          verifiedBy: 'Sanjai R (You)',
          verifiedNotes: notes,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_detailId != null) {
      final c = _candidates.firstWhere((x) => x.id == _detailId);
      return StudentVerificationDetail(
        key: _detailKey,
        candidate: c,
        onBack: _closeDetail,
        onUpdateStatus: _updateStatus,
        onScrollTop: widget.onScrollTop,
      );
    }
    final total = _candidates.length;
    final submitted = _candidates.where((c) => c.status == 'Submitted').length;
    final pending = _candidates.where((c) => c.isPending).length;
    final pct = total == 0 ? 0 : (submitted / total * 100).round();
    final filtered = _candidates.where((c) {
      final ok = switch (_filter) {
        'Pending' => c.isPending,
        'In Progress' => c.status == 'In Progress',
        'Submitted' => c.status == 'Submitted',
        _ => true,
      };
      return ok && c.matches(_search.text);
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hero(total, submitted, pending, pct),
          const SizedBox(height: 16),
          _searchBar(),
          const SizedBox(height: 16),
          _filters(total),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
              child: Column(
                children: [
                  const Lucide('Users', size: 36, color: Color(0xFF9CA3AF)),
                  const SizedBox(height: 12),
                  Text(
                    'No candidates found',
                    style: _t(
                      15,
                      weight: FontWeight.w700,
                      color: const Color(0xFF374151),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Try searching with another name or clearing the filter.',
                    textAlign: TextAlign.center,
                    style: _t(12.5, color: const Color(0xFF6B7280)),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _card(filtered[i]),
            ],
        ],
      ),
    );
  }

  Widget _hero(int total, int submitted, int pending, int pct) {
    Widget metric(String v, String l, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: _t(16, weight: FontWeight.w800, color: color, height: 1.1),
          ),
          const SizedBox(height: 2),
          Text(
            l,
            textAlign: TextAlign.center,
            style: _t(
              10.5,
              weight: FontWeight.w600,
              color: const Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
    Widget divider() =>
        Container(width: 1, height: 24, color: const Color(0xFFE5E7EB));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
        ),
        border: Border.all(color: const Color(0xFFFDE68A)),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [cssShadow(0, 4, 14, rgba(245, 158, 11, 0.08))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: rgba(217, 119, 6, 0.12),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Lucide(
                            'ShieldCheck',
                            size: 13,
                            color: Color(0xFFB45309),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'PHYSICAL VERIFICATION DRIVE',
                            style: _t(
                              11,
                              weight: FontWeight.w700,
                              color: const Color(0xFFB45309),
                              ls: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Assigned Student Candidates',
                      style: _t(
                        17,
                        weight: FontWeight.w800,
                        color: const Color(0xFF1F2937),
                        ls: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Verify assigned applicants on-site, inspect house conditions & authenticate certificates.',
                      style: _t(
                        12,
                        color: const Color(0xFF4B5563),
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [cssShadow(0, 3, 8, rgba(0, 0, 0, 0.1))],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$pct%',
                      style: _t(14, weight: FontWeight.w900, height: 1),
                    ),
                    Text(
                      'DONE',
                      style: _t(
                        9,
                        weight: FontWeight.w700,
                        color: const Color(0xFF4B5563),
                        ls: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Container(
            margin: const EdgeInsets.only(top: 14, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: rgba(245, 158, 11, 0.2)),
            ),
            child: Row(
              children: [
                metric('$total', 'Total Assigned', const Color(0xFF111827)),
                divider(),
                metric('$submitted', 'Submitted', const Color(0xFF059669)),
                divider(),
                metric('$pending', 'Pending Visits', const Color(0xFFD97706)),
              ],
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: SizedBox(
              height: 7,
              child: Stack(
                children: [
                  Container(color: rgba(0, 0, 0, 0.08)),
                  FractionallySizedBox(
                    widthFactor: pct / 100,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFF10B981)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Text(
                '$submitted of $total verified',
                style: _t(
                  11,
                  weight: FontWeight.w600,
                  color: const Color(0xFF6B7280),
                ),
              ),
              const Spacer(),
              Text(
                '$pending remaining',
                style: _t(
                  11,
                  weight: FontWeight.w600,
                  color: const Color(0xFF6B7280),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchBar() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFE5E7EB), width: 1.5),
      borderRadius: BorderRadius.circular(9999),
      boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.03))],
    ),
    child: Row(
      children: [
        const Lucide('Search', size: 17, color: Color(0xFF111827)),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _search,
            style: _t(13),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              hintText: 'Search by student name or application ID...',
              hintStyle: _t(12.5, color: const Color(0xFF9CA3AF)),
            ),
          ),
        ),
        if (_search.text.isNotEmpty)
          Semantics(
            button: true,
            label: 'Clear search',
            child: GestureDetector(
              onTap: _search.clear,
              child: const Lucide('X', size: 15, color: Color(0xFF9CA3AF)),
            ),
          ),
      ],
    ),
  );

  Widget _filters(int total) {
    Widget pill(String key, String label) {
      final on = _filter == key;
      return GestureDetector(
        onTap: () => setState(() => _filter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: on ? MqColors.yellow : Colors.white,
            border: Border.all(
              color: on ? MqColors.yellow : const Color(0xFFE5E7EB),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(9999),
            boxShadow: on ? [cssShadow(0, 1, 4, rgba(254, 200, 2, 0.3))] : null,
          ),
          child: Text(
            label,
            style: _t(
              12,
              weight: on ? FontWeight.w700 : FontWeight.w600,
              color: on ? const Color(0xFF111827) : const Color(0xFF1F2937),
              height: 1.2,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                pill('All', 'All ($total)'),
                const SizedBox(width: 8),
                pill('Pending', 'Pending'),
                const SizedBox(width: 8),
                pill('In Progress', 'In Progress'),
                const SizedBox(width: 8),
                pill('Submitted', 'Submitted'),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Filter options',
          child: InkResponse(
            onTap: () => setState(() => _filter = 'All'),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Lucide(
                'SlidersHorizontal',
                size: 17,
                color: Color(0xFF111827),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(Candidate s) {
    final st = candidateStatusStyle(s.status);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFF1F5F9)),
      ),
      shadowColor: rgba(0, 0, 0, 0.04),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openDetail(s),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFBAE6FD),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.08))],
                ),
                clipBehavior: Clip.antiAlias,
                child: candidatePhoto(s.photoUrl, label: s.name),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      style: _t(15, weight: FontWeight.w800, ls: -0.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'App ID: ${s.applicationNo}',
                      style: _t(
                        11,
                        weight: FontWeight.w500,
                        color: const Color(0xFF6B7280),
                        family: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 3),
                    for (final (icon, text) in [
                      ('MapPin', s.location),
                      ('Phone', s.phone),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            Lucide(
                              icon,
                              size: 13,
                              color: const Color(0xFF4B5563),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                text,
                                style: _t(
                                  11,
                                  color: const Color(0xFF4B5563),
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: st.bg,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Lucide(
                            st.icon,
                            size: 12,
                            strokeWidth: 2.5,
                            color: st.fg,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            s.status,
                            style: _t(
                              10.5,
                              weight: FontWeight.w700,
                              color: st.fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.status == 'Assigned') ...[
                          const Lucide(
                            'Calendar',
                            size: 11,
                            color: Color(0xFF6B7280),
                          ),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          s.dateLabel,
                          style: _t(
                            10,
                            weight: FontWeight.w500,
                            color: const Color(0xFF6B7280),
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      s.dateValue,
                      style: _t(
                        11.5,
                        weight: FontWeight.w700,
                        color: const Color(0xFF1F2937),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Semantics(
                      button: true,
                      label: 'View details for ${s.name}',
                      child: GestureDetector(
                        onTap: () => _openDetail(s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: MqColors.yellow,
                            borderRadius: BorderRadius.circular(9999),
                            boxShadow: [
                              cssShadow(0, 1, 3, rgba(254, 200, 2, 0.3)),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'View Details',
                                style: _t(11.5, weight: FontWeight.w700),
                              ),
                              const SizedBox(width: 4),
                              const Lucide(
                                'ArrowRight',
                                size: 13,
                                strokeWidth: 2.6,
                                color: Color(0xFF111827),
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
        ),
      ),
    );
  }
}

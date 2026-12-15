import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../shared/icons/lucide.dart';
import 'adc_ui.dart';

/// Port of `AdminFeedbackReview.tsx`.
class AdminFeedbackReview extends StatefulWidget {
  const AdminFeedbackReview({super.key});

  @override
  State<AdminFeedbackReview> createState() => _AdminFeedbackReviewState();
}

class _AdminFeedbackReviewState extends State<AdminFeedbackReview> {
  String _cat = 'All';
  final Map<String, TextEditingController> _replies = {};

  bool _isSuggestion(Json f) =>
      (f['category'] as String).startsWith('Suggestion');
  bool _isIssue(Json f) => (f['category'] as String).startsWith('Issue');

  TextEditingController _ctrl(String id) => _replies.putIfAbsent(
    id,
    () => TextEditingController()..addListener(() => setState(() {})),
  );

  @override
  void dispose() {
    for (final c in _replies.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send(AdminCommunityState st, String id) async {
    final c = _ctrl(id);
    if (c.text.trim().isEmpty) return;
    if (await st.replyFeedback(id, c.text) && mounted) c.clear();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final list = st.feedbackList;
    final total = list.length;
    final avg = total > 0
        ? (list.fold<num>(0, (s, f) => s + (f['rating'] as num)) / total)
              .toStringAsFixed(1)
        : (st.live ? '—' : '5.0');
    final shown = switch (_cat) {
      'Suggestions' => list.where(_isSuggestion).toList(),
      'Issues' => list.where(_isIssue).toList(),
      'Positive' => list.where((f) => f['category'] == 'Positive').toList(),
      _ => list,
    };

    return AdcPane(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        AdcSubHeader(
          title: 'Feedback Review',
          sub: '${st.selectedCommunity['eventName']} • Volunteer Voices',
          onBack: () => st.setActiveMgmtView('overview'),
        ),
        adcSummaryGrid([
          AdcSummaryCard(
            title: 'Responses',
            icon: 'MessageSquare',
            iconColor: adcGray,
            value: '$total',
            sub: 'Total feedback submissions',
          ),
          AdcSummaryCard(
            title: 'Avg Rating',
            icon: 'Star',
            iconColor: const Color(0xFFEAB308),
            value: '$avg ★',
            valueColor: const Color(0xFFEAB308),
            sub: 'Out of 5.0 rating',
          ),
          AdcSummaryCard(
            title: 'Suggestions',
            icon: 'HelpCircle',
            iconColor: adcBlue,
            value: '${list.where(_isSuggestion).length}',
            valueColor: adcBlue,
            sub: 'Improvement ideas',
          ),
          AdcSummaryCard(
            title: 'Issues',
            icon: 'AlertCircle',
            iconColor: const Color(0xFFDC2626),
            value: '${list.where(_isIssue).length}',
            valueColor: const Color(0xFFDC2626),
            sub: 'Action required',
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in const [
                  'All',
                  'Positive',
                  'Suggestions',
                  'Issues',
                ]) ...[
                  if (c != 'All') const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    selected: _cat == c,
                    child: Material(
                      color: _cat == c ? adcInk : Colors.white,
                      shape: StadiumBorder(
                        side: BorderSide(color: _cat == c ? adcInk : adcLine),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => setState(() => _cat = c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          child: Text(
                            c,
                            style: adcText(
                              12.5,
                              weight: FontWeight.w700,
                              color: _cat == c ? Colors.white : adcGray6,
                            ),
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
        if (_cat == 'All' || _cat == 'Issues')
          for (final i in st.issuesList)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: adcRedSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i['category']} · ${i['priority']} priority',
                    style: adcText(13, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${i['description']}',
                    style: adcText(12.5, height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${i['id']} • ${i['studentName']} • ${i['time']}',
                    style: adcText(11, color: adcGray6),
                  ),
                ],
              ),
            ),
        if (shown.isEmpty && (_cat != 'Issues' || st.issuesList.isEmpty))
          adcEmpty('No feedback in $_cat', '', icon: 'MessageSquare'),
        for (final item in shown) ...[
          _card(st, item),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _card(AdminCommunityState st, Json item) {
    final cat = item['category'] as String;
    final (bg, fg) = cat == 'Positive'
        ? (adcGreenSoft, const Color(0xFF15803D))
        : (cat.startsWith('Suggestion')
              ? (const Color(0xFFEFF6FF), const Color(0xFF1D4ED8))
              : (adcRedSoft, const Color(0xFFDC2626)));
    final rating = (item['rating'] as num).toInt();
    final ctrl = _ctrl(item['id'] as String);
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
                item['avatar'] as String,
                size: 42,
                label: item['studentName'] as String,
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
                            item['studentName'] as String,
                            style: adcText(14, weight: FontWeight.w700),
                          ),
                        ),
                        Semantics(
                          label: '$rating out of 5 stars',
                          excludeSemantics: true,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var s = 1; s <= 5; s++)
                                Padding(
                                  padding: const EdgeInsets.only(left: 2),
                                  child: Lucide(
                                    'Star',
                                    size: 13,
                                    color: s <= rating
                                        ? adcYellow
                                        : const Color(0xFFD1D5DB),
                                    fill: s <= rating ? adcYellow : null,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          (item['college'] as String?) ?? 'Maatram Foundation',
                          style: adcText(11.5, color: adcGray),
                        ),
                        Text(
                          '•',
                          style: adcText(11.5, color: const Color(0xFF9CA3AF)),
                        ),
                        Text(
                          item['submittedAt'] as String,
                          style: adcText(11, color: const Color(0xFF9CA3AF)),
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
                            cat,
                            style: adcText(
                              10,
                              weight: FontWeight.w700,
                              color: fg,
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
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: adcFaint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '"${(item['comment'] as String?) ?? item['feedbackText']}"',
              style: adcText(
                13,
                color: adcGray7,
                height: 1.45,
                style: FontStyle.italic,
              ),
            ),
          ),
          for (final r in jsonList(item['adminReplies']))
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF9C3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Lucide(
                        'CornerDownRight',
                        size: 12,
                        color: Color(0xFF854D0E),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          r['sender'] as String,
                          style: adcText(
                            12,
                            weight: FontWeight.w700,
                            color: const Color(0xFF854D0E),
                          ),
                        ),
                      ),
                      Text(
                        r['time'] as String,
                        style: adcText(10.5, color: const Color(0xFFA16207)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    r['text'] as String,
                    style: adcText(
                      12,
                      color: const Color(0xFF854D0E),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          if (jsonList(item['adminReplies']).isNotEmpty)
            const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Reply to ${item['studentName']}',
                  child: TextField(
                    controller: ctrl,
                    style: adcText(12.5),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(st, item['id'] as String),
                    decoration:
                        adcInput(
                          hint: 'Type an admin reply to scholar...',
                        ).copyWith(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AdcButton(
                'Reply',
                icon: 'Send',
                expand: false,
                fontSize: 12.5,
                onTap: ctrl.text.trim().isEmpty
                    ? null
                    : () => _send(st, item['id'] as String),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

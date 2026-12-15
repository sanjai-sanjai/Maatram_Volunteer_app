import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../shared/icons/lucide.dart';
import '../../chat/live_chat.dart' show openPrivateFile;
import '../admin_ui.dart';
import 'adc_ui.dart';

/// `Number.toLocaleString()` (en-US grouping).
String usGroup(num n) => n.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// Reject dialog with a reason dropdown + optional note (used by funds and
/// proofs). Returns the final reason, or null when cancelled.
Future<String?> showAdcRejectDialog(
  BuildContext context, {
  required String title,
  required List<String> reasons,
  required String notePlaceholder,
  String confirm = 'Confirm Decline',
  InlineSpan? intro,
  String reasonLabel = 'Reason for rejection',
  String noteLabel = 'Additional Note',
  Widget? footer,
}) {
  var quick = reasons.first;
  final note = TextEditingController();
  return showAdcModal<String>(
    context,
    title: title,
    titleColor: const Color(0xFFDC2626),
    maxWidth: 400,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (intro != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text.rich(
                intro,
                style: adcText(13, color: adcGray6, height: 1.45),
              ),
            ),
          AdcField(
            label: reasonLabel,
            child: DropdownButtonFormField<String>(
              initialValue: quick,
              isExpanded: true,
              decoration: adcInput(),
              style: adcText(13.5),
              items: [
                for (final r in reasons)
                  DropdownMenuItem(
                    value: r,
                    child: Text(r, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => set(() => quick = v ?? quick),
            ),
          ),
          AdcField(
            label: noteLabel,
            child: TextField(
              controller: note,
              minLines: 3,
              maxLines: 6,
              style: adcText(13.5),
              decoration: adcInput(hint: notePlaceholder),
            ),
          ),
          ?footer,
          Row(
            children: [
              Expanded(
                child: AdcButton(
                  'Cancel',
                  kind: AdcBtnKind.ghost,
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AdcButton(
                  confirm,
                  kind: AdcBtnKind.danger,
                  onTap: () => Navigator.of(
                    ctx,
                  ).pop(note.text.trim().isNotEmpty ? note.text.trim() : quick),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  ).whenComplete(note.dispose);
}

/// Port of `AdminRequestedFunds.tsx`.
class AdminRequestedFunds extends StatefulWidget {
  const AdminRequestedFunds({super.key});

  @override
  State<AdminRequestedFunds> createState() => _AdminRequestedFundsState();
}

class _AdminRequestedFundsState extends State<AdminRequestedFunds> {
  String _filter = 'all';

  /// Real claims can have several bills, as photos or documents.
  void _receipts(Json item) => showAdcModal<void>(
    context,
    title: 'Bills / Receipts',
    maxWidth: 420,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, path)
            in (item['receipts'] as List).cast<String>().indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child:
                RegExp(
                  r'\.(png|jpe?g|webp|gif)$',
                  caseSensitive: false,
                ).hasMatch(path)
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: adImage(
                      'private:receipts/$path',
                      fit: BoxFit.contain,
                      semanticLabel: 'Receipt ${i + 1}',
                    ),
                  )
                : AdcButton(
                    'Open document ${i + 1}',
                    icon: 'FileText',
                    kind: AdcBtnKind.ghost,
                    onTap: () => openPrivateFile(ctx, 'receipts', path),
                  ),
          ),
        Text(
          'Uploaded by ${item['studentName']} for ₹${item['amount']}',
          textAlign: TextAlign.center,
          style: adcText(12, color: adcGray),
        ),
      ],
    ),
  );

  void _receipt(Json item) => showAdcModal<void>(
    context,
    title: 'Expense Receipt',
    maxWidth: 420,
    builder: (ctx) => Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            color: const Color(0xFFF1F5F9),
            height: 300,
            width: double.infinity,
            child: adImage(
              item['receiptUrl'] as String,
              fit: BoxFit.contain,
              semanticLabel: 'Receipt',
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Uploaded by ${item['studentName']} for ₹${item['amount']}',
          textAlign: TextAlign.center,
          style: adcText(12, color: adcGray),
        ),
      ],
    ),
  );

  Future<void> _approve(AdminCommunityState st, Json item) async {
    final ok = await showAdcModal<bool>(
      context,
      title: 'Confirm Disbursal',
      titleColor: const Color(0xFF15803D),
      maxWidth: 400,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Are you sure you want to approve funding of ',
                ),
                TextSpan(
                  text: '₹${item['amount']}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: adcInk,
                  ),
                ),
                const TextSpan(text: ' for '),
                TextSpan(
                  text: item['studentName'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: '?'),
              ],
            ),
            style: adcText(13, color: adcGray7),
          ),
          const SizedBox(height: 12),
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
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: 'Purpose: ',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: item['purpose'] as String),
                    ],
                  ),
                  style: adcText(12, color: adcGray6),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: 'UPI ID: ',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: (item['upiId'] as String?) ?? 'On record'),
                    ],
                  ),
                  style: adcText(12, color: adcGray6),
                ),
                const SizedBox(height: 6),
                Text(
                  st.live
                      ? 'The volunteer is told straight away. Please make the payment itself outside the app.'
                      : '✓ Once approved, this request is immediately transmitted to the Maatram Accounts Desk.',
                  style: adcText(
                    12,
                    weight: FontWeight.w600,
                    color: const Color(0xFF15803D),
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
                  'Cancel',
                  kind: AdcBtnKind.ghost,
                  onTap: () => Navigator.of(ctx).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 12,
                child: AdcButton(
                  'Confirm & Approve',
                  icon: 'CheckCircle2',
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok == true) st.proceedFundingRequest(item['id'] as String);
  }

  Future<void> _reject(AdminCommunityState st, Json item) async {
    final reason = await showAdcRejectDialog(
      context,
      title: 'Decline Claim',
      reasons: const [
        'Receipt image is unclear or missing details',
        'Expense not eligible under volunteer guidelines',
        'Amount exceeds approved budget for category',
        'Duplicate claim already processed',
      ],
      notePlaceholder:
          'Give constructive feedback so the student understands...',
    );
    if (reason != null) st.rejectFundingRequest(item['id'] as String, reason);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final list = st.fundsList;
    num sum(Iterable<Json> l) =>
        l.fold<num>(0, (s, f) => s + (f['amount'] as num));
    final shown = _filter == 'all'
        ? list
        : list.where((f) => f['status'] == _filter).toList();

    return AdcPane(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        AdcSubHeader(
          title: 'Requested Funds',
          sub: '${st.selectedCommunity['eventName']} • Expense Approvals',
          onBack: () => st.setActiveMgmtView('overview'),
        ),
        adcSummaryGrid([
          AdcSummaryCard(
            title: 'Total Claims',
            icon: 'DollarSign',
            iconColor: adcGray,
            value: '₹${usGroup(sum(list))}',
            sub: '${list.length} total claims',
          ),
          AdcSummaryCard(
            title: 'Pending',
            icon: 'Clock',
            iconColor: adcAmber,
            value: '${list.where((f) => f['status'] == 'pending').length}',
            valueColor: adcAmber,
            sub: 'Awaiting decision',
          ),
          AdcSummaryCard(
            title: 'Disbursed',
            icon: 'CheckCircle2',
            iconColor: const Color(0xFF15803D),
            value:
                '₹${usGroup(sum(list.where((f) => f['status'] == 'approved')))}',
            valueColor: const Color(0xFF15803D),
            sub: 'Approved & forwarded',
          ),
          AdcSummaryCard(
            title: 'Rejected',
            icon: 'XCircle',
            iconColor: const Color(0xFFDC2626),
            value: '${list.where((f) => f['status'] == 'rejected').length}',
            valueColor: const Color(0xFFDC2626),
            sub: 'Declined claims',
          ),
        ]),
        AdcSubTabs(
          tabs: [
            for (final t in const ['all', 'pending', 'approved', 'rejected'])
              (t, '', '${t[0].toUpperCase()}${t.substring(1)}', null),
          ],
          value: _filter,
          onChanged: (t) => setState(() => _filter = t),
        ),
        if (shown.isEmpty)
          adcEmpty('No claims in $_filter', '', icon: 'CreditCard'),
        for (final item in shown) ...[
          _card(st, item),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _card(AdminCommunityState st, Json item) {
    final status = item['status'] as String;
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
                            style: adcText(14.5, weight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          '₹${usGroup(item['amount'] as num)}',
                          style: adcText(16, weight: FontWeight.w800),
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
                          item['maatramId'] as String,
                          style: adcText(11.5, color: adcGray),
                        ),
                        Text(
                          '•',
                          style: adcText(11.5, color: const Color(0xFF9CA3AF)),
                        ),
                        Text(
                          (item['date'] as String?) ??
                              item['submittedAt'] as String,
                          style: adcText(11.5, color: adcGray),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide(
                                'Tag',
                                size: 9,
                                color: Color(0xFF1D4ED8),
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  (item['category'] as String?) ??
                                      item['purpose'] as String,
                                  overflow: TextOverflow.ellipsis,
                                  style: adcText(
                                    10,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF1D4ED8),
                                  ),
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
          const SizedBox(height: 12),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: adcFaint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['purpose'] as String,
                  style: adcText(
                    12.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item['description'] as String,
                  style: adcText(12, color: adcGray6, height: 1.4),
                ),
                if (item['upiId'] != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Lucide('CreditCard', size: 12, color: adcGray6),
                      const SizedBox(width: 6),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'UPI: ',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: item['upiId'] as String),
                          ],
                        ),
                        style: adcText(11.5, color: adcGray),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (item['receiptUrl'] != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: const Color(0xFFF8FAFC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: adcLine),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => item['receipts'] != null
                        ? _receipts(item)
                        : _receipt(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Lucide('FileText', size: 13, color: adcBlue),
                          const SizedBox(width: 6),
                          Text(
                            'View Attached Bill / Receipt',
                            style: adcText(
                              11.5,
                              weight: FontWeight.w600,
                              color: adcBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (status == 'rejected' && item['rejectionReason'] != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Declined Reason: ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: item['rejectionReason'] as String),
                  ],
                ),
                style: adcText(11.5, color: const Color(0xFF991B1B)),
              ),
            ),
          if (status == 'pending')
            Row(
              children: [
                Expanded(
                  flex: 10,
                  child: AdcButton(
                    'Reject',
                    icon: 'X',
                    kind: AdcBtnKind.danger,
                    fontSize: 12.5,
                    onTap: () => _reject(st, item),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 12,
                  child: AdcButton(
                    'Proceed (Approve)',
                    icon: 'Check',
                    fontSize: 12.5,
                    onTap: () => _approve(st, item),
                  ),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: status == 'approved' ? adcGreenSoft : adcRedSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide(
                    status == 'approved' ? 'CheckCircle2' : 'XCircle',
                    size: 14,
                    color: status == 'approved'
                        ? const Color(0xFF15803D)
                        : const Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    status == 'approved'
                        ? (st.live
                              ? 'Approved (₹${item['amount']})'
                              : 'Approved & Disbursed (₹${item['amount']})')
                        : 'Claim Rejected',
                    style: adcText(
                      12,
                      weight: FontWeight.w700,
                      color: status == 'approved'
                          ? const Color(0xFF15803D)
                          : const Color(0xFFDC2626),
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

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/community_feed.dart' show fileSize;
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../chat/live_chat.dart' show pickFilesWithBytes;
import '../opportunities/opportunity_screens.dart'
    show MaSelect, getOpportunity;

/// Port of `fund-screens.tsx` (`/fund-request`, `/fund-request/success`).

/// The event the expense belongs to: the one asked for, or the first joined.
Json? fundEvent(BuildContext context, String? id) {
  if (!Live.on) return null;
  final joined = context.read<MaatramState>().joined;
  final pick = joined.contains(id) ? id : joined.firstOrNull;
  return pick == null ? null : getOpportunity(pick);
}

String _eventName(Json? event) => !Live.on
    ? 'Palm Seeds Plantation'
    : '${event?['name'] ?? 'No event joined yet'}';

String _chatOf(Json? event) => !Live.on
    ? '/community/palm-plantation/chat'
    : event == null
    ? '/community'
    : '/community/${event['id']}/chat?tab=action';

FundRequestDraft initialFundDraft() => Live.on
    ? FundRequestDraft(
        title: 'Travel Allowance',
        description: '',
        amount: '',
        category: 'Travel',
        payment: 'UPI',
        reference: '',
        files: [],
      )
    : FundRequestDraft(
        title: 'Travel Allowance',
        description:
            'Travelled to the event location (Chennai) for Palm Seeds Plantation.',
        amount: '250',
        category: 'Travel',
        payment: 'UPI',
        reference: 'sanjai-1806@okaxis',
        files: ['Bus_Ticket.jpg'],
      );

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.ink,
  double? height,
}) => mqText(size: size, weight: weight, color: color, height: height);

/// `.ma-fund-title` — title sits beside the back icon (header has no logo here).
Widget _fundTitle(String event, {bool wallet = true}) => Transform.translate(
  offset: const Offset(0, -29),
  child: Padding(
    padding: const EdgeInsets.only(left: 48),
    child: SizedBox(
      height: 41,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Fund Request',
                style: _t(19, weight: FontWeight.w800, height: 1.2),
              ),
              const SizedBox(height: 4),
              Text(event, style: _t(10)),
            ],
          ),
          if (wallet)
            const Positioned(
              right: 12,
              top: 0,
              child: Lucide(
                'Wallet',
                size: 58,
                strokeWidth: 1.3,
                color: MqColors.gold,
              ),
            ),
        ],
      ),
    ),
  ),
);

class FundScreen extends StatefulWidget {
  const FundScreen({super.key, this.eventId});
  final String? eventId;

  @override
  State<FundScreen> createState() => _FundScreenState();
}

class _FundScreenState extends State<FundScreen> {
  final FundRequestDraft _d = initialFundDraft();
  List<String> _errors = const [];
  bool _busy = false;
  late final Json? _event = fundEvent(context, widget.eventId);
  late final _desc = TextEditingController(text: _d.description);
  late final _amount = TextEditingController(text: _d.amount);
  late final _upi = TextEditingController(text: _d.reference);
  final _account = TextEditingController();
  final _ifsc = TextEditingController();

  @override
  void dispose() {
    for (final c in [_desc, _amount, _upi, _account, _ifsc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    _d
      ..description = _desc.text
      ..amount = _amount.text
      ..reference = _upi.text
      ..bankAccount = _account.text
      ..ifsc = _ifsc.text;
    final found = validateFundRequest(_d);
    setState(() => _errors = found);
    if (found.isNotEmpty) return;
    if (Live.on && _event == null) {
      setState(
        () => _errors = ['Register for an event before requesting funds.'],
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<MaatramState>().submitFund(
        _d,
        eventId: _event?['id'] as String?,
      );
      if (!mounted) return;
      navTo(
        context,
        Live.on
            ? '/fund-request/success?event=${_event!['id']}'
            : '/fund-request/success',
      );
    } catch (e) {
      if (mounted) setState(() => _errors = [accountError(e)]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addFiles() async {
    if (_d.files.length >= 5) return;
    if (Live.on) {
      try {
        final picked = await pickFilesWithBytes(
          extensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        );
        if (picked.isEmpty || !mounted) return;
        final tooBig = [
          for (final (name, b) in picked)
            if (b.length > 10 * 1024 * 1024) name,
        ];
        setState(() {
          for (final (name, b) in picked) {
            if (tooBig.contains(name) || _d.files.length >= 5) continue;
            _d.bytes[name] = b;
            if (!_d.files.contains(name)) _d.files = [..._d.files, name];
          }
          _errors = [for (final n in tooBig) '$n is larger than 10 MB.'];
        });
      } catch (e) {
        if (mounted) setState(() => _errors = [accountError(e)]);
      }
      return;
    }
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'jpg',
          'jpeg',
          'png',
          'gif',
          'webp',
          'heic',
          'pdf',
        ],
      );
      if (res.isEmpty || !mounted) return;
      setState(
        () => _d.files = [
          ..._d.files,
          ...res.map((f) => f.name),
        ].take(5).toList(),
      );
    } on PlatformException catch (e) {
      setState(
        () => _errors = [
          'Could not open the file picker: ${e.message ?? e.code}',
        ],
      );
    }
  }

  InputDecoration _dec({String? hint}) => InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: _t(11, color: MqColors.subtle),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: const BorderSide(color: MqColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: const BorderSide(color: MqColors.gold),
    ),
  );

  Widget _label(String icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: MqColors.yellowPale,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Lucide(icon, size: 12, color: MqColors.gold),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$text '),
                const TextSpan(
                  text: '*',
                  style: TextStyle(color: MqColors.error),
                ),
              ],
            ),
            style: _t(11, weight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  Widget _field(
    String icon,
    String label,
    Widget input, {
    double top = 0,
    double bottom = 13,
  }) => Padding(
    padding: EdgeInsets.only(top: top, bottom: bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_label(icon, label), input],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaPage(
      children: [
        MaHeader(
          back: _chatOf(_event),
          height: 30,
          showLogo: false,
          marginBottom: 0,
        ),
        _fundTitle(_eventName(_event)),
        const MaNotice(
          text:
              'Raise a reimbursement request for event-related expenses (e.g., travel allowance, food, materials, etc.).',
        ),
        const SizedBox(height: 13),
        _field(
          'Tag',
          'Expense Title',
          MaSelect(
            value: _d.title,
            hint: 'Select expense title',
            options: const [
              'Travel Allowance',
              'Food Allowance',
              'Event Materials',
              'Other Expense',
            ],
            onChanged: (v) => setState(() => _d.title = v),
          ),
        ),
        _field(
          'FileText',
          'Description',
          Stack(
            children: [
              TextField(
                controller: _desc,
                maxLength: 200,
                maxLines: null,
                minLines: 4,
                style: _t(11),
                onChanged: (_) => setState(() {}),
                decoration: _dec().copyWith(
                  counterText: '',
                  contentPadding: const EdgeInsets.fromLTRB(10, 8, 10, 22),
                ),
              ),
              Positioned(
                right: 9,
                bottom: 7,
                child: Text(
                  '${_desc.text.length} / 200',
                  style: _t(8, color: MqColors.muted),
                ),
              ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _field(
                'Coins',
                'Amount Requested',
                Container(
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: MqColors.border),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    children: [
                      Text('₹', style: _t(11)),
                      Expanded(
                        child: Semantics(
                          label: 'Amount Requested',
                          child: TextField(
                            controller: _amount,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: _t(11),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                top: 6,
                bottom: 6,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                'Landmark',
                'Expense Category',
                MaSelect(
                  value: _d.category,
                  hint: 'Select category',
                  options: const ['Travel', 'Food', 'Materials', 'Other'],
                  onChanged: (v) => setState(() => _d.category = v),
                ),
                top: 6,
                bottom: 6,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        _field(
          bottom: 0,
          'Paperclip',
          'Upload Bill / Proof',
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              border: Border.all(color: MqColors.borderSoft),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final name in _d.files)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 135,
                      maxWidth: 220,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 31,
                          height: 43,
                          padding: const EdgeInsets.all(5),
                          color: MqColors.cream,
                          child: const Lucide(
                            'FileText',
                            size: 21,
                            color: MqColors.ink,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: _t(9, weight: FontWeight.w700)),
                              Text(
                                _d.bytes[name] == null
                                    ? '236 KB'
                                    : fileSize(_d.bytes[name]!.length),
                                style: _t(8),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        MaIconAction(
                          icon: 'X',
                          label: 'Remove $name',
                          size: 24,
                          iconSize: 14,
                          onTap: () => setState(
                            () => _d.files = _d.files
                                .where((f) => f != name)
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                Semantics(
                  button: true,
                  label: 'Add bill or proof',
                  child: GestureDetector(
                    onTap: _d.files.length >= 5 ? null : _addFiles,
                    child: Opacity(
                      opacity: _d.files.length >= 5 ? 0.45 : 1,
                      child: CustomPaint(
                        foregroundPainter: _Dashed(),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 80),
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide('Plus', size: 18),
                              Text(
                                'Add more',
                                style: _t(9, weight: FontWeight.w600),
                              ),
                              Text('(Max 5)', style: _t(8)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(top: 16, bottom: 22),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            border: Border.all(color: MqColors.borderSoft),
            borderRadius: BorderRadius.circular(10),
          ),
          child: RadioGroup<String>(
            groupValue: _d.payment,
            onChanged: (v) => setState(() => _d.payment = v ?? _d.payment),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  const TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: EdgeInsets.only(right: 5),
                          child: Lucide(
                            'Wallet',
                            size: 16,
                            color: MqColors.gold,
                          ),
                        ),
                      ),
                      TextSpan(text: 'Payment Information '),
                      TextSpan(
                        text: '*',
                        style: TextStyle(color: MqColors.error),
                      ),
                    ],
                  ),
                  style: _t(11, weight: FontWeight.w600),
                ),
                _radio('UPI', 'UPI (GPay / PhonePe / Paytm)'),
                if (_d.payment == 'UPI')
                  Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 8),
                    child: Semantics(
                      label: 'UPI ID',
                      child: TextField(
                        controller: _upi,
                        style: _t(11),
                        decoration: _dec(hint: 'Your UPI ID'),
                      ),
                    ),
                  ),
                _radio('Bank Account', 'Bank Account'),
                if (_d.payment == 'Bank Account') ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 8),
                    child: Semantics(
                      label: 'Bank Account Number',
                      child: TextField(
                        controller: _account,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        style: _t(11),
                        decoration: _dec(hint: 'Account number'),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 8),
                    child: Semantics(
                      label: 'IFSC Code',
                      child: TextField(
                        controller: _ifsc,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [_UpperCase()],
                        style: _t(11),
                        decoration: _dec(hint: 'IFSC code'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_errors.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: MqColors.cream,
                border: Border.all(color: MqColors.error),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final e in _errors)
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(e, style: _t(10, color: MqColors.error)),
                    ),
                ],
              ),
            ),
          ),
        MaPrimary(
          onTap: _busy ? null : _submit,
          child: Gap([
            const Lucide('Send', size: 17),
            Text(_busy ? 'Sending…' : 'Submit Request'),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text.rich(
            const TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsets.only(right: 5),
                    child: Lucide(
                      'ShieldCheck',
                      size: 15,
                      color: MqColors.muted,
                    ),
                  ),
                ),
                TextSpan(
                  text:
                      'Your request will be verified by the Maatram team.\nOnce approved, the amount will be credited to your account.',
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: _t(9, color: MqColors.muted, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _radio(String value, String label) => InkWell(
    onTap: () => setState(() => _d.payment = value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Radio<String>(
              value: value,
              activeColor: MqColors.info,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: _t(10))),
        ],
      ),
    ),
  );
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _Dashed extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = MqColors.border
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          const Radius.circular(10),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class FundSuccessScreen extends StatelessWidget {
  const FundSuccessScreen({super.key, this.eventId});
  final String? eventId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MaatramState>();
    final d = state.fundRequest ?? initialFundDraft();
    final event = fundEvent(context, eventId);
    final summary = [
      ('Tag', 'Expense Title', d.title),
      ('Coins', 'Amount Requested', '₹ ${d.amount}'),
      ('CalendarDays', 'Event', _eventName(event)),
      (
        'FileText',
        'Bills Attached',
        '${d.files.length} ${d.files.length == 1 ? 'File' : 'Files'}',
      ),
    ];
    Widget step(
      String icon,
      String label, {
      bool active = false,
      String? sub,
    }) => Expanded(
      child: Column(
        children: [
          Container(
            width: 30,
            height: 30,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: active ? MqColors.yellow : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? MqColors.yellow : MqColors.border,
              ),
            ),
            child: Lucide(
              icon,
              size: 18,
              color: active ? MqColors.ink : MqColors.muted,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            style: _t(
              10,
              weight: FontWeight.w700,
              color: active ? MqColors.ink : MqColors.muted,
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 5),
            Text(
              sub,
              style: _t(7, color: active ? MqColors.ink : MqColors.muted),
            ),
          ],
        ],
      ),
    );
    return MaPage(
      children: [
        const MaHeader(
          back: '/fund-request',
          height: 30,
          showLogo: false,
          marginBottom: 0,
        ),
        _fundTitle(_eventName(event), wallet: false),
        SizedBox(
          height: 170,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Transform.rotate(
                  angle: -8 * 3.1415926535 / 180,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: MqColors.cream,
                      shape: BoxShape.circle,
                    ),
                    child: Stack(
                      children: [
                        const Lucide(
                          'FileText',
                          size: 140,
                          strokeWidth: 1,
                          color: MqColors.gold,
                        ),
                        Positioned(
                          left: 42,
                          bottom: 35,
                          child: Text(
                            '₹',
                            style: _t(
                              30,
                              weight: FontWeight.w700,
                              color: MqColors.gold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 70 + 22,
                  top: 78,
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Image.asset(
                      a('illustrations/success-checkmark.png'),
                      semanticLabel: 'Request submitted',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(
          'Fund Request Submitted!',
          textAlign: TextAlign.center,
          style: _t(22, weight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 8),
        Text(
          'Your request has been sent to the\nMaatram team for verification.',
          textAlign: TextAlign.center,
          style: _t(12, color: MqColors.navy, height: 1.3),
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 17),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          decoration: BoxDecoration(
            color: MqColors.surfaceWarm,
            border: Border.all(color: MqColors.borderSoft),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              for (var r = 0; r < 2; r++) ...[
                if (r > 0) const SizedBox(height: 17),
                Row(
                  children: [
                    for (var c = 0; c < 2; c++) ...[
                      if (c > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 25,
                              height: 25,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: MqColors.yellowPale,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Lucide(summary[r * 2 + c].$1, size: 17),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(summary[r * 2 + c].$2, style: _t(8)),
                                  Text(
                                    summary[r * 2 + c].$3,
                                    style: _t(10, weight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: MqColors.borderSoft),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Request Status', style: _t(14, weight: FontWeight.w800)),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, cons) {
                  return Stack(
                    children: [
                      Positioned(
                        top: 14,
                        left: cons.maxWidth * 0.16,
                        right: cons.maxWidth * 0.16,
                        child: CustomPaint(
                          size: const Size(double.infinity, 2),
                          painter: _DashLine(),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          step(
                            'Send',
                            'Submitted',
                            active: true,
                            sub: Live.on
                                ? state.fundReference
                                : 'Nov 02, 10:35 AM',
                          ),
                          step('Search', 'Under\nVerification'),
                          step('Check', 'Amount\nCredited'),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: MqColors.infoSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Lucide('Info', size: 18, color: MqColors.info),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'The Maatram team will review your request and verify the bills. Once approved, the amount will be credited to your account.',
                  style: _t(10, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        MaForward(
          to: _chatOf(event),
          children: const [Lucide('Home', size: 17), Text('Back to Community')],
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _DashLine extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = MqColors.border
      ..strokeWidth = 2;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 1), Offset(x + 3, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

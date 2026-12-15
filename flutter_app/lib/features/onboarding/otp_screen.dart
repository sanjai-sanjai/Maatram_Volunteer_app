import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';
import '../registration/reg_widgets.dart';

/// Second step of the student login: enter the one-time code. Normally it was
/// already emailed to the address on file; otherwise (no address yet, or it
/// could not be sent by itself) the student types the email first.
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.maatramId, this.sent = false});
  final String maatramId;

  /// Whether the database has emailed a code to the address on file.
  final bool sent;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  StudentLogin? _student;

  /// The typed email the code went to, when it wasn't sent by the database.
  String? _sentTo;
  String? _error;
  late bool _byItself = widget.sent;
  bool _busy = false, _done = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final s = AuthStore.I.scanned;
    if (s == null || s.maatramId != widget.maatramId) {
      _load();
      return;
    }
    _student = s;
    _countDown(s.wait);
    // Say why the email has to be typed, or why no new code was sent.
    if (s.status == 'too_many_codes' ||
        s.status == 'mail_failed' ||
        s.status == 'busy') {
      _error = s.message;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Runs [work], showing a spinner and any error.
  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After a page refresh the scan result is gone, so look the ID up again.
  Future<void> _load() => _run(() async {
    final s = await AuthStore.I.findStudent(widget.maatramId);
    if (!mounted) return;
    setState(() {
      if (s.found) {
        _student = s;
      } else {
        _error = s.message;
      }
    });
  });

  Future<void> _send() => _run(() async {
    final email = _email.text.trim().toLowerCase();
    final check = await AuthStore.I.findStudent(widget.maatramId, email);
    if (check.status != 'ok') {
      if (mounted) setState(() => _error = check.message);
      return;
    }
    await AuthStore.I.sendCode(email);
    if (!mounted) return;
    _code.clear();
    setState(() => _sentTo = email);
    _countDown(60);
  });

  Future<void> _sendAgain() => _byItself
      ? _run(() async {
          final s = await AuthStore.I.emailCode(widget.maatramId);
          if (!mounted) return;
          _countDown(s.wait);
          if (s.status == 'sent') {
            _code.clear();
          } else if (s.status != 'wait') {
            setState(() {
              _byItself = !s.mustTypeEmail;
              _error = s.message;
            });
          }
        })
      : _send();

  /// Holds back the "new code" link for as long as the email service would.
  void _countDown(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _verify() => _run(() async {
    if (_byItself) {
      await AuthStore.I.verifyEmailedCode(widget.maatramId, _code.text);
    } else {
      await AuthStore.I.verifyCode(
        maatramId: widget.maatramId,
        email: _sentTo!,
        code: _code.text,
      );
    }
    if (!mounted) return;
    setState(() => _done = true);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (mounted) navReplace(context, '/verified');
  });

  @override
  Widget build(BuildContext context) {
    final s = _student;
    final typeEmail = !_byItself && _sentTo == null;
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.waves,
      children: [
        const TopNav(back: '/login'),
        const SizedBox(height: 14),
        Center(
          child: _Emblem(done: _done, sent: !typeEmail),
        ),
        const SizedBox(height: 14),
        MqTitle(
          _done
              ? const ["You're ", HlText('Verified!')]
              : typeEmail
              ? const ['Confirm Your ', HlText('Email')]
              : const ['Enter the ', HlText('Code')],
        ),
        MqSub(
          _done
              ? 'Opening your Maatram profile…'
              : typeEmail
              ? 'We will send a one-time code to your email to make sure it is you.'
              : 'We sent a code to ${_sentTo ?? s?.hint ?? 'your email'}. It can take a minute to arrive, so check spam too.',
        ),
        if (s != null && !_done) ...[
          const SizedBox(height: 12),
          Center(child: _StudentChip(s)),
        ],
        const SizedBox(height: 14),
        if (!_done)
          Enter(
            key: ValueKey(typeEmail),
            dy: 14,
            ms: 320,
            curve: easeOutExpo,
            child: RegCard(
              children: s == null
                  ? _loadingForm()
                  : typeEmail
                  ? _emailForm(s)
                  : _codeForm(),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }

  List<Widget> _loadingForm() => [
    if (_busy)
      const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(color: MqColors.yellow)),
      ),
    if (_error != null) ...[
      FormError(_error!),
      const SizedBox(height: 14),
      PrimaryButton(label: 'Try Again', onPressed: _busy ? null : _load),
      TextLink('Scan another ID', onTap: () => navReplace(context, '/login')),
    ],
  ];

  List<Widget> _emailForm(StudentLogin s) => [
    FieldRow(
      icon: 'Mail',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text('Email ID', style: regLabelStyle(context)),
          ),
          TextField(
            controller: _email,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _send(),
            style: regInputStyle(context),
            cursorColor: MqColors.ink,
            decoration: regInputDecoration(
              context,
              hint: s.hint ?? 'Enter your email address',
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 8),
    Text(
      s.hint != null
          ? 'Enter the email on file for this ID: ${s.hint}'
          : 'No email is on file for this ID yet. The email you verify now will be saved to your student record.',
      style: mqText(size: 11, height: 1.45, color: MqColors.muted),
    ),
    if (_error != null) FormError(_error!),
    const SizedBox(height: 16),
    PrimaryButton(
      label: _busy ? 'Sending…' : 'Send Code',
      showArrow: !_busy,
      onPressed: _busy ? null : _send,
    ),
  ];

  List<Widget> _codeForm() => [
    CodeBoxes(
      controller: _code,
      enabled: !_busy,
      onChanged: () => setState(() => _error = null),
      onSubmitted: _code.text.length >= 6 ? _verify : null,
    ),
    if (_error != null) FormError(_error!),
    const SizedBox(height: 16),
    PrimaryButton(
      label: _busy ? 'Checking…' : 'Verify & Log In',
      showArrow: !_busy,
      onPressed: _busy || _code.text.length < 6 ? null : _verify,
    ),
    const SizedBox(height: 6),
    TextLink(
      _wait > 0 ? 'Send a new code in ${_wait}s' : 'Send a new code',
      onTap: _busy || _wait > 0 ? null : _sendAgain,
    ),
    if (_byItself)
      Text(
        'Not your email any more? Ask the Maatram team to update your record.',
        textAlign: TextAlign.center,
        style: mqText(size: 11, height: 1.45, color: MqColors.muted),
      )
    else
      TextLink(
        'Use a different email',
        onTap: _busy
            ? null
            : () => setState(() {
                _sentTo = null;
                _error = null;
              }),
      ),
  ];
}

/// One box per digit. A single text field sits on top, so typing, pasting and
/// "code from messages" autofill all work normally. Starts with six boxes and
/// grows if the project is set to send longer codes (up to eight).
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.enabled = true,
  });
  final TextEditingController controller;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;
  final bool enabled;

  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  late final FocusNode _focus = FocusNode()..addListener(() => setState(() {}));

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final count = text.length.clamp(6, 8);
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: 7),
                  Expanded(child: _box(i, text)),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Semantics(
              label: 'One-time code',
              // The digits are drawn by the boxes, so hide the highlight too.
              child: TextSelectionTheme(
                data: const TextSelectionThemeData(
                  selectionColor: Colors.transparent,
                ),
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: true,
                  showCursor: false,
                  enableInteractiveSelection: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    // While checking, ignore typing. Making the field read-only
                    // instead breaks it for screen readers on the web.
                    if (!widget.enabled)
                      TextInputFormatter.withFunction((old, _) => old),
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                  onChanged: (_) => widget.onChanged(),
                  onSubmitted: (_) => widget.onSubmitted?.call(),
                  style: const TextStyle(
                    color: Colors.transparent,
                    fontSize: 24,
                  ),
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(int i, String text) {
    final filled = i < text.length;
    final active = _focus.hasFocus && i == text.length;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 56,
      decoration: BoxDecoration(
        color: filled ? MqColors.yellowPale : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: filled || active ? MqColors.yellow : MqColors.border,
          width: active ? 2 : 1.4,
        ),
        boxShadow: active
            ? [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.35))]
            : [cssShadow(0, 2, 6, rgba(0, 0, 0, 0.05))],
      ),
      child: Center(
        child: filled
            ? Enter(
                key: ValueKey('$i${text[i]}'),
                scale: 0.5,
                ms: 180,
                curve: easeOutBack,
                child: Text(
                  text[i],
                  style: mqText(
                    size: 22,
                    weight: FontWeight.w800,
                    color: MqColors.ink,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _StudentChip extends StatelessWidget {
  const _StudentChip(this.s);
  final StudentLogin s;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      gradient: const LinearGradient(
        colors: [Color(0xFFFFF4C4), Color(0xFFFFE88A)],
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Lucide('QrCode', size: 15, color: MqColors.text),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            '${s.firstName} · ${s.maatramId}',
            overflow: TextOverflow.ellipsis,
            style: mqText(
              size: 12,
              weight: FontWeight.w700,
              color: MqColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Round badge at the top: a mail icon, a shield once the code is on its way,
/// then a tick.
class _Emblem extends StatelessWidget {
  const _Emblem({required this.done, required this.sent});
  final bool done, sent;

  @override
  Widget build(BuildContext context) {
    final icon = done
        ? 'Check'
        : sent
        ? 'ShieldCheck'
        : 'Mail';
    return Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: MqColors.yellowPale,
        border: Border.all(color: MqColors.yellowSoft, width: 2),
      ),
      child: Center(
        child: Enter(
          key: ValueKey(icon),
          scale: 0.4,
          ms: 460,
          curve: easeOutBack,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MqColors.yellow,
              boxShadow: [cssShadow(0, 8, 20, rgba(254, 200, 2, 0.45))],
            ),
            child: Center(
              child: Lucide(
                icon,
                size: 34,
                strokeWidth: done ? 3.2 : 2.2,
                color: MqColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

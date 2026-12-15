import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';

/// Plays while the scanned ID is matched and a one-time code is emailed to the
/// student, then celebrates and opens the code screen.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, required this.maatramId});
  final String maatramId;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen>
    with TickerProviderStateMixin {
  int _active = 2;
  String? _error;
  StudentLogin? _student;
  bool _matched = false;

  /// Seconds until the email service accepts another request for this student.
  int _left = 0;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  List<(String, String)> get _steps => [
    ('QR Code Scanned', 'ID detected: ${widget.maatramId}'),
    ('Finding Your Record', 'Searching the Maatram database...'),
    ('Matching Your ID', 'Checking your student record...'),
    (
      'Preparing Secure Login',
      _student?.hint == null
          ? 'Almost there...'
          : _left > 0
          ? 'Sending a new code in ${_left}s...'
          : 'Sending a code to ${_student!.hint}...',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _active = 2;
      _error = null;
    });
    Future<void> beat(int ms) =>
        Future<void>.delayed(Duration(milliseconds: ms));
    final id = widget.maatramId;
    try {
      // The scan page has just looked the ID up; after a page refresh, do it again.
      final scanned = AuthStore.I.scanned;
      final lookup = scanned != null && scanned.maatramId == id && scanned.found
          ? Future.value(scanned)
          : AuthStore.I.findStudent(id);
      // Each step stays long enough to be read, even on a fast connection.
      final (s, _) = await (lookup, beat(900)).wait;
      if (!mounted) return;
      if (!s.found) {
        setState(() => _error = s.message);
        return;
      }
      AuthStore.I.scanned = _student = s;
      // Without an email on file the student types one on the next screen.
      var result = s;
      final sending = s.status == 'has_email'
          ? (AuthStore.I.emailCode(id)..ignore())
          : null;
      for (final step in [3, 4]) {
        setState(() => _active = step);
        await beat(650);
        if (!mounted) return;
      }
      setState(() => _active = 5);
      if (sending != null) {
        result = await sending;
        while (result.status == 'wait') {
          for (_left = result.wait; _left > 0; _left--) {
            if (!mounted) return;
            setState(() {});
            await beat(1000);
          }
          if (!mounted) return;
          setState(() {});
          result = await AuthStore.I.emailCode(id);
        }
        if (!mounted) return;
      }
      // After "too many codes" the newest one can still be entered.
      final sent = result.status == 'sent' || result.status == 'too_many_codes';
      if (!sent && !result.mustTypeEmail && !result.found) {
        setState(() => _error = result.message);
        return;
      }
      AuthStore.I.scanned = result;
      setState(() {
        _active = 6;
        _matched = true;
      });
      _burst.forward();
      await beat(1700);
      if (mounted) navReplace(context, loginStep('/otp', id, sent: sent));
    } on ParallelWaitError catch (e) {
      final cause = (e.errors as (AsyncError?, AsyncError?)).$1?.error ?? e;
      if (mounted) setState(() => _error = accountError(cause));
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _blink.dispose();
    _burst.dispose();
    super.dispose();
  }

  Widget _badge(double w) => SizedBox(
    width: w,
    height: w,
    child: Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          left: -w * 0.35,
          right: -w * 0.35,
          top: -w * 0.35,
          bottom: -w * 0.35,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _BurstPainter(_burst)),
            ),
          ),
        ),
        Image.asset(
          a('illustrations/verification-id-badge.png'),
          width: w,
          semanticLabel: 'Maatram ID being verified',
        ),
        Positioned(
          left: -w * 0.04,
          top: -w * 0.04,
          width: w * 1.08,
          height: w * 1.08,
          child: RotationTransition(
            turns: _spin,
            child: CustomPaint(painter: _SpinRingPainter()),
          ),
        ),
        if (_matched)
          Enter(
            scale: 0.2,
            ms: 560,
            curve: easeOutBack,
            child: Container(
              width: w * 0.5,
              height: w * 0.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: MqColors.yellow,
                border: Border.all(color: Colors.white, width: 5),
                boxShadow: [cssShadow(0, 10, 26, rgba(254, 200, 2, 0.6))],
              ),
              child: Center(
                child: Lucide(
                  'Check',
                  size: w * 0.27,
                  strokeWidth: 3.4,
                  color: MqColors.ink,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return MqScreen(
      deco: Deco.tl,
      footer: Footer.building,
      children: [
        const SizedBox(height: 26),
        const Logo(),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, c) =>
              Center(child: _badge(math.min(c.maxWidth * 0.56, 240.0))),
        ),
        const SizedBox(height: 20),
        if (_error != null) ...[
          const MqTitle(["We Couldn't ", HlText('Verify')], size: TitleSize.md),
          FormError(_error!),
          const SizedBox(height: 18),
          PrimaryButton(label: 'Try Again', onPressed: _run),
          TextLink(
            'Scan another ID',
            onTap: () => navReplace(context, '/login'),
          ),
        ] else if (_matched) ...[
          Enter(
            dy: 16,
            ms: 420,
            curve: easeOutBack,
            child: Column(
              children: [
                MqTitle(['Hi ', HlText('${_student?.firstName}!')]),
                const MqSub('Your Maatram ID is matched. One last step…'),
              ],
            ),
          ),
        ] else ...[
          const MqTitle([
            'Verifying Your ',
            HlText('Maatram'),
            ' ID...',
          ], size: TitleSize.md),
          const MqSub('Matching your card with the Maatram database'),
        ],
        const SizedBox(height: 14),
        if (_error == null)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Column(
                children: [
                  for (var i = 0; i < steps.length; i++)
                    _TimelineRow(
                      title: steps[i].$1,
                      sub: steps[i].$2,
                      state: i + 1 < _active
                          ? _S.done
                          : i + 1 == _active
                          ? _S.active
                          : _S.idle,
                      last: i == steps.length - 1,
                      blink: _blink,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Two gold rings and a ring of confetti flying outwards.
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  static const _colors = [
    MqColors.yellow,
    MqColors.gold,
    Color(0xFF0B1B3D),
    Color(0xFFFFE88A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t.value == 0) return;
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    for (final delay in const [0.0, 0.18]) {
      final p = ((t.value - delay) / 0.7).clamp(0.0, 1.0);
      canvas.drawCircle(
        c,
        r * (0.35 + 0.6 * Curves.easeOut.transform(p)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * (1 - p)
          ..color = MqColors.yellow.withValues(alpha: p == 0 ? 0 : 1 - p),
      );
    }
    final fly = easeOutExpo.transform(t.value);
    final fade = (1 - (t.value - 0.55) / 0.45).clamp(0.0, 1.0);
    for (var i = 0; i < 30; i++) {
      final angle = i / 30 * 2 * math.pi;
      final reach = r * (0.62 + (i % 4) * 0.12) * fly;
      canvas
        ..save()
        ..translate(
          c.dx + math.cos(angle) * reach,
          c.dy + math.sin(angle) * reach + 24 * t.value * t.value,
        )
        ..rotate(angle + t.value * 5)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 5 + (i % 3) * 2,
              height: 9 + (i % 2) * 4,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = _colors[i % 4].withValues(alpha: fade),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

class _SpinRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    final paint = Paint()
      ..color = MqColors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * scale
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(
      center: Offset(50 * scale, 50 * scale),
      radius: 47 * scale,
    );
    final circ = 2 * math.pi * 47 * scale;
    const pattern = [40.0, 18.0, 8.0, 30.0];
    // SVG circles start at 3 o'clock and go clockwise.
    var pos = 0.0;
    var i = 0;
    while (pos < circ) {
      final len = pattern[i % 4] * scale;
      if (i.isEven) {
        final sweep = math.min(len, circ - pos) / circ * 2 * math.pi;
        canvas.drawArc(rect, pos / circ * 2 * math.pi, sweep, false, paint);
      }
      pos += len;
      i++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

enum _S { done, active, idle }

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.title,
    required this.sub,
    required this.state,
    required this.last,
    required this.blink,
  });
  final String title, sub;
  final _S state;
  final bool last;
  final Animation<double> blink;

  @override
  Widget build(BuildContext context) {
    Widget dot;
    switch (state) {
      case _S.done:
        dot = Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: MqColors.yellow,
            border: Border.all(color: MqColors.yellow, width: 2),
          ),
          child: const Center(
            child: Lucide(
              'Check',
              size: 12,
              strokeWidth: 3.5,
              color: Colors.white,
            ),
          ),
        );
      case _S.active:
        dot = Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: MqColors.yellow,
            border: Border.all(color: const Color(0xFFFFF0B0), width: 4),
            boxShadow: [
              const BoxShadow(color: Color(0xFFFFF8DC), spreadRadius: 4),
              cssShadow(0, 0, 14, rgba(254, 200, 2, 0.6)),
            ],
          ),
        );
      case _S.idle:
        dot = Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: const Color(0xFFBFC2C9), width: 2),
          ),
        );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (!last)
          Positioned(
            left: 10,
            top: 32,
            bottom: -14 + 0,
            child: CustomPaint(
              painter: _DashedLine(),
              size: const Size(2, double.infinity),
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: Align(alignment: Alignment.centerLeft, child: dot),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: state == _S.idle
                    ? Text(title, style: mqText(size: 12, color: MqColors.ink))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: mqText(
                              size: 12.5,
                              weight: FontWeight.w800,
                              color: MqColors.text,
                            ),
                          ),
                          Text(
                            sub,
                            style: mqText(size: 9.5, color: MqColors.navy),
                          ),
                        ],
                      ),
              ),
              const SizedBox(width: 12),
              if (state == _S.active)
                AnimatedBuilder(
                  animation: blink,
                  builder: (context, _) => Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Opacity(
                          opacity: _blinkOpacity((blink.value - i * 0.2) % 1),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: MqColors.yellow,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// keyframes mq-blink: 0%,100% → 0.3 · 50% → 1 (ease).
  static double _blinkOpacity(double t) {
    final p = t < 0.5 ? t * 2 : (1 - t) * 2;
    return 0.3 + 0.7 * Curves.ease.transform(p);
  }
}

class _DashedLine extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFC9CBD1)
      ..strokeWidth = 2;
    var y = 0.0;
    while (y < size.height) {
      canvas.drawLine(Offset(1, y), Offset(1, math.min(y + 6, size.height)), p);
      y += 12;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

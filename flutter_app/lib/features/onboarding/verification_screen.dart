import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';

/// Port of `routes/verification.tsx`.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen>
    with TickerProviderStateMixin {
  int _active = 2;
  Timer? _t;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  List<(String, String)> get _steps => [
    ('QR Code Scanned', 'ID Detected: ${MockData.I.student['maatramId']}'),
    ('Fetching Your Details', 'Retrieving from Maatram database...'),
    ('Verifying Profile', 'Matching your student record...'),
    ('Preparing Your Dashboard', 'Almost there...'),
  ];

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _t?.cancel();
    if (_active > _steps.length) {
      _t = Timer(const Duration(milliseconds: 500), () {
        if (mounted) navTo(context, '/verified');
      });
      return;
    }
    _t = Timer(const Duration(milliseconds: 1300), () {
      if (!mounted) return;
      setState(() => _active++);
      _schedule();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _spin.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return MqScreen(
      deco: Deco.tl,
      footer: Footer.building,
      children: [
        const SizedBox(height: 26),
        const Logo(),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, c) {
            final w = math.min(c.maxWidth * 0.56, 240.0);
            return Center(
              child: SizedBox(
                width: w,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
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
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        const MqTitle([
          'Verifying Your ',
          HlText('Maatram'),
          ' ID...',
        ], size: TitleSize.md),
        const MqSub(
          'Scanning and fetching your profile details from the Maatram database',
        ),
        const SizedBox(height: 14),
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

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';

/// In-memory registration draft shared across the registration steps. Nothing
/// is sent until "Create Account".
class RegDraft {
  static String? name;
  static String? mobile;
  static String? email;
  static String? password;
  static String? photoPath;
  static UploadFile? photo;

  /// Whether the last sign-up still needs its email confirmed.
  static bool confirmEmail = false;
}

/// `.mq-regcard` — white card with a 4px yellow top border.
class RegCard extends StatelessWidget {
  const RegCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const r = 22.0;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        boxShadow: [cssShadow(0, 8, 22, rgba(0, 0, 0, 0.08))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFFF0EEE8))),
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: r,
              child: ColoredBox(color: MqColors.yellow),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(1, 4, 1, 1),
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  top: Radius.elliptical(r - 1, r - 4),
                  bottom: Radius.circular(r - 1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.mq-sechead`
class SecHead extends StatelessWidget {
  const SecHead({super.key, required this.title, required this.sub});
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: MqColors.yellow,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: mqText(
                      size: vw(context, 4.4, 16, 21),
                      weight: FontWeight.w800,
                      letterSpacingEm: -0.02,
                      height: 1.1,
                      color: MqColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: mqText(
                      size: vw(context, 2.6, 9.5, 12.5),
                      color: MqColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle regLabelStyle(BuildContext context) => mqText(
  size: vw(context, 2.8, 10, 13),
  weight: FontWeight.w700,
  color: MqColors.ink,
);

TextStyle regInputStyle(BuildContext context) =>
    mqText(size: vw(context, 2.6, 9.5, 13), color: MqColors.text);

InputDecoration regInputDecoration(
  BuildContext context, {
  String? hint,
  Widget? suffix,
  Widget? prefix,
}) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(7),
    borderSide: BorderSide(color: c, width: 1),
  );
  return InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: regInputStyle(context).copyWith(color: const Color(0xFF757575)),
    contentPadding: EdgeInsets.symmetric(
      horizontal: prefix == null ? 10 : 0,
      vertical: 7,
    ),
    border: b(const Color(0xFFC5C8CF)),
    enabledBorder: b(const Color(0xFFC5C8CF)),
    focusedBorder: b(MqColors.yellow),
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffix,
    suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 26),
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minWidth: 26, minHeight: 26),
  );
}

/// `.mq-frow` (icon + label + control). [boxed] = `.mq-frow--box`.
class FieldRow extends StatelessWidget {
  const FieldRow({
    super.key,
    required this.icon,
    required this.child,
    this.boxed = false,
  });
  final String icon;
  final Widget child;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: boxed
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 26,
            child: boxed
                ? Container(
                    margin: const EdgeInsets.only(top: 2),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Lucide(icon, size: 16, color: MqColors.text),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Center(
                      child: Lucide(icon, size: 18, color: MqColors.text),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// `.mq-chip` toggle chip.
class RegChip extends StatelessWidget {
  const RegChip({
    super.key,
    required this.label,
    required this.icon,
    required this.pressed,
    required this.onTap,
  });
  final String label, icon;
  final bool pressed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: pressed,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 26),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: pressed
                  ? const Color(0xFFF5CE3C)
                  : const Color(0xFFCDD0D6),
            ),
            color: pressed ? null : Colors.white,
            gradient: pressed
                ? cssGradient(100, const [Color(0xFFFFF0B0), Color(0xFFFFE07A)])
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Lucide(icon, size: 12, color: MqColors.ink),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: mqText(
                    size: vw(context, 2.3, 8.5, 12),
                    weight: pressed ? FontWeight.w700 : FontWeight.w400,
                    color: MqColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dashed circle border (`border: 2px dashed` on a round element).
class DashedCirclePainter extends CustomPainter {
  DashedCirclePainter({this.color = const Color(0xFFC9CBD1), this.width = 2});
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final r = size.width / 2 - width / 2;
    final circ = 2 * math.pi * r;
    final dash = width * 3;
    final n = (circ / (dash * 2)).floor();
    final step = 2 * math.pi / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: size.center(Offset.zero), radius: r),
        i * step,
        step / 2,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DashedCirclePainter old) =>
      old.color != color || old.width != width;
}

/// Dashed rounded-rect border painter (`border: 1.5px dashed`).
class DashedRRectPainter extends CustomPainter {
  DashedRRectPainter({
    this.color = const Color(0xFFB9BCC4),
    this.width = 1.5,
    this.radius = 9,
    this.dash = 4.5,
  });
  final Color color;
  final double width, radius, dash;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final rr = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rr);
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + dash), p);
        d += dash * 2;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRectPainter old) => false;
}

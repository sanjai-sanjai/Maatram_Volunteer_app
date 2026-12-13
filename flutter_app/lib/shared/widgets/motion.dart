import 'package:material_ui/material_ui.dart';

/// CSS easing curves used by the original design.
const easeOutExpo = Cubic(0.16, 1, 0.3, 1);
const easeOutBack = Cubic(0.34, 1.56, 0.64, 1);

/// One-shot entrance: fades in while moving from [dy] and scaling from
/// [scale] (`adc-slide-*`, `ma-popup-fade`, `ma-tour-slide-*`, `vl-pop` …).
class Enter extends StatelessWidget {
  const Enter({
    super.key,
    required this.child,
    this.dy = 0,
    this.scale = 1,
    this.ms = 250,
    this.curve = Curves.easeOut,
    this.alignment = Alignment.center,
  });
  final Widget child;
  final double dy, scale;
  final int ms;
  final Curve curve;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: curve,
      builder: (_, v, child) => _pose(v, dy, scale, alignment, child!),
      child: child,
    );
  }
}

Widget _pose(double v, double dy, double scale, Alignment at, Widget child) =>
    Opacity(
      opacity: v.clamp(0, 1),
      child: Transform.translate(
        offset: Offset(0, dy * (1 - v)),
        child: Transform.scale(
          scale: scale + (1 - scale) * v,
          alignment: at,
          child: child,
        ),
      ),
    );

/// Route transition for popups: fading backdrop + `ma-popup-fade` style card.
RouteTransitionsBuilder popTransition({
  double dy = 12,
  double scale = 0.94,
  Curve curve = easeOutBack,
}) => (context, anim, _, child) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  final c = CurvedAnimation(
    parent: anim,
    curve: curve,
    reverseCurve: Curves.easeIn,
  );
  return AnimatedBuilder(
    animation: c,
    builder: (_, child) => _pose(c.value, dy, scale, Alignment.center, child!),
    child: child,
  );
};

/// `showDialog` with the design's bouncy entrance (`ma-popup-fade` 0.25s).
Future<T?> showPopDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required Color barrierColor,
  bool barrierDismissible = true,
  double dy = 12,
  double scale = 0.94,
  Curve curve = easeOutBack,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: 'Close',
  barrierColor: barrierColor,
  transitionDuration: const Duration(milliseconds: 250),
  pageBuilder: (ctx, _, _) => SafeArea(child: Builder(builder: builder)),
  transitionBuilder: popTransition(dy: dy, scale: scale, curve: curve),
);

/// `ma-camera-flash-fade`: white at 0.9 fading out over 0.2s.
class CameraFlash extends StatelessWidget {
  const CameraFlash({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.9, end: 0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (_, v, _) =>
          ColoredBox(color: Colors.white.withValues(alpha: v)),
    ),
  );
}

/// CSS `:active { transform: scale(x) }` press feedback (0.15s ease).
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.95});
  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? widget.scale : 1,
      duration: const Duration(milliseconds: 150),
      curve: Curves.ease,
      child: widget.child,
    ),
  );
}

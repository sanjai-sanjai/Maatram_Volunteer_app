import 'package:flutter/widgets.dart';

/// CSS `clamp(min, <pct>vw, max)` equivalent.
double vw(BuildContext context, double pct, double min, double max) {
  final w = MediaQuery.sizeOf(context).width;
  return (w * pct / 100).clamp(min, max).toDouble();
}

/// Page gutter: `clamp(16px, 4.5vw, 28px)`.
double gutter(BuildContext context) => vw(context, 4.5, 16, 28);

/// Width of the centred phone column (`min(100%, 520px)`).
double screenWidth(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w > 520 ? 520 : w;
}

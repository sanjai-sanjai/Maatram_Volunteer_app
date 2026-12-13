import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Design tokens ported 1:1 from `src/styles/tokens.css`.
abstract final class MqColors {
  static const yellow = Color(0xFFFEC802);
  static const yellowBright = Color(0xFFFFD000);
  static const yellowSoft = Color(0xFFFFE36B);
  static const yellowPale = Color(0xFFFFF3C6);
  static const cream = Color(0xFFFFFAEE);
  static const gold = Color(0xFFD99A00);

  static const ink = Color(0xFF08090D);
  static const text = Color(0xFF12141B);
  static const navy = Color(0xFF273653);
  static const muted = Color(0xFF626B7B);
  static const subtle = Color(0xFF8A909B);

  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFEFC);
  static const surfaceWarm = Color(0xFFFFFBF2);
  static const surfaceYellow = Color(0xFFFFF7DF);

  static const border = Color(0xFFD9DCE3);
  static const borderSoft = Color(0xFFECEEF2);
  static const divider = Color(0xFFE6E2D8);

  static const success = Color(0xFF20B83A);
  static const successDark = Color(0xFF087B25);
  static const successSoft = Color(0xFFE8FBE9);
  static const error = Color(0xFFE53935);
  static const info = Color(0xFF2B4EBC);
  static const infoSoft = Color(0xFFF0F1FF);
}

abstract final class MqFonts {
  static const poppins = 'Poppins';
  static const chakra = 'ChakraPetch';
  static const rajdhani = 'Rajdhani';
}

/// Converts a CSS `box-shadow` (x y blur spread color) into a Flutter [BoxShadow].
/// CSS blur radius b ≙ Gaussian sigma b/2; Flutter sigma = r * 0.57735 + 0.5.
BoxShadow cssShadow(
  double x,
  double y,
  double blur,
  Color color, [
  double spread = 0,
]) {
  final sigma = blur / 2;
  final r = math.max(0.0, (sigma - 0.5) / 0.57735);
  return BoxShadow(
    offset: Offset(x, y),
    blurRadius: r,
    spreadRadius: spread,
    color: color,
  );
}

/// Converts a CSS `linear-gradient(<deg>, …)` into a [LinearGradient].
LinearGradient cssGradient(
  double deg,
  List<Color> colors, [
  List<double>? stops,
]) {
  final rad = deg * math.pi / 180;
  final dx = math.sin(rad);
  final dy = -math.cos(rad);
  // Scale so the larger component reaches the box edge.
  final s = 1 / math.max(dx.abs(), dy.abs());
  return LinearGradient(
    begin: Alignment(-dx * s, -dy * s),
    end: Alignment(dx * s, dy * s),
    colors: colors,
    stops: stops,
  );
}

Color rgba(int r, int g, int b, double a) => Color.fromRGBO(r, g, b, a);

abstract final class MqShadows {
  static final xs = [cssShadow(0, 2, 5, rgba(14, 18, 28, 0.06))];
  static final sm = [cssShadow(0, 4, 10, rgba(14, 18, 28, 0.08))];
  static final md = [cssShadow(0, 8, 22, rgba(14, 18, 28, 0.09))];
  static final button = [cssShadow(0, 7, 14, rgba(14, 18, 28, 0.12))];
}

/// The shared yellow gradient used by `.mq-btn` and `.mq-hl`.
final mqButtonGradient = cssGradient(
  100,
  const [Color(0xFFFFE45E), Color(0xFFFFD21A), Color(0xFFFEC400)],
  const [0, 0.45, 1],
);

final mqHlGradient = cssGradient(
  100,
  const [Color(0xFFFFE987), Color(0xFFFFD21A), Color(0xFFFEC400)],
  const [0, 0.45, 1],
);

TextStyle mqText({
  double size = 16,
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.text,
  double? height,
  double? letterSpacingEm,
  bool italic = false,
  String family = MqFonts.poppins,
  TextDecoration? decoration,
}) {
  return TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacingEm == null ? null : letterSpacingEm * size,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    decoration: decoration,
    decorationColor: color,
  );
}

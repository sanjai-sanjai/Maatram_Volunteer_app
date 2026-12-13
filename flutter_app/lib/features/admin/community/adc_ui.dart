import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../admin_ui.dart';
import '../../../shared/widgets/motion.dart';

/// Shared `adc-*` pieces from `src/styles/admin-community.css`.

const adcInk = Color(0xFF111827);
const adcGray = Color(0xFF6B7280);
const adcGray6 = Color(0xFF4B5563);
const adcGray7 = Color(0xFF374151);
const adcLine = Color(0xFFE5E7EB);
const adcSoft = Color(0xFFF3F4F6);
const adcFaint = Color(0xFFF9FAFB);
const adcYellow = Color(0xFFFEC802);
const adcAmber = Color(0xFFD97706);
const adcAmberSoft = Color(0xFFFEF3C7);
const adcAmberInk = Color(0xFF92400E);
const adcGreen = Color(0xFF16A34A);
const adcGreenSoft = Color(0xFFDCFCE7);
const adcRed = Color(0xFFEF4444);
const adcRedSoft = Color(0xFFFEE2E2);
const adcBlue = Color(0xFF2563EB);
const adcBlueSoft = Color(0xFFDBEAFE);

TextStyle adcText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = adcInk,
  double? height,
  FontStyle? style,
}) => adText(
  size,
  weight: weight,
  color: color,
  height: height,
).copyWith(fontStyle: style);

/// `.adc-modal-overlay` + `.adc-modal-card`.
Future<T?> showAdcModal<T>(
  BuildContext context, {
  required String title,
  String? icon,
  Color iconColor = adcAmber,
  Color titleColor = adcInk,
  double maxWidth = 440,
  required Widget Function(BuildContext ctx) builder,
  bool center = false,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close',
  barrierColor: rgba(10, 12, 16, 0.7),
  transitionDuration: const Duration(milliseconds: 250),
  pageBuilder: (ctx, _, _) => BackdropFilter(
    filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
    child: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
            ),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                label: title,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    22,
                    20,
                    22 + MediaQuery.viewInsetsOf(ctx).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: center
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          children: [
                            if (icon != null) ...[
                              Lucide(icon, size: 18, color: iconColor),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                title,
                                style: adcText(
                                  17,
                                  weight: FontWeight.w800,
                                  color: titleColor,
                                ),
                              ),
                            ),
                            AdcCloseBtn(onTap: () => Navigator.of(ctx).pop()),
                          ],
                        ),
                      ),
                      builder(ctx),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
  // adc-slide-down 0.25s
  transitionBuilder: popTransition(dy: -12, scale: 1, curve: easeOutExpo),
);

class AdcCloseBtn extends StatelessWidget {
  const AdcCloseBtn({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    onTap: onTap,
    button: true,
    label: 'Close',
    excludeSemantics: true,
    child: Material(
      color: adcSoft,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 32,
          height: 32,
          child: Center(child: Lucide('X', size: 16, color: adcGray)),
        ),
      ),
    ),
  );
}

enum AdcBtnKind { primary, danger, ghost, dark, success }

class AdcButton extends StatelessWidget {
  const AdcButton(
    this.label, {
    super.key,
    this.icon,
    required this.onTap,
    this.kind = AdcBtnKind.primary,
    this.expand = true,
    this.busy = false,
    this.fontSize,
  });
  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final AdcBtnKind kind;
  final bool expand, busy;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, radius, pad, fs, weight, side, shadow) = switch (kind) {
      AdcBtnKind.primary => (
        adcYellow,
        adcInk,
        14.0,
        const EdgeInsets.all(14),
        14.0,
        FontWeight.w800,
        BorderSide.none,
        [cssShadow(0, 4, 14, rgba(254, 200, 2, 0.4))],
      ),
      AdcBtnKind.danger => (
        adcRed,
        Colors.white,
        12.0,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        13.5,
        FontWeight.w700,
        BorderSide.none,
        <BoxShadow>[],
      ),
      AdcBtnKind.ghost => (
        Colors.transparent,
        adcGray,
        12.0,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        13.0,
        FontWeight.w600,
        const BorderSide(color: Color(0xFFD1D5DB)),
        <BoxShadow>[],
      ),
      AdcBtnKind.dark => (
        adcInk,
        Colors.white,
        12.0,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        12.0,
        FontWeight.w700,
        BorderSide.none,
        <BoxShadow>[],
      ),
      AdcBtnKind.success => (
        adcGreen,
        Colors.white,
        12.0,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        13.5,
        FontWeight.w700,
        BorderSide.none,
        <BoxShadow>[],
      ),
    };
    final disabled = onTap == null || busy;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Lucide(icon!, size: 15, color: fg),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: adcText(fontSize ?? fs, weight: weight, color: fg),
          ),
        ),
      ],
    );
    return Semantics(
      onTap: disabled ? null : onTap,
      button: true,
      enabled: !disabled,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: disabled && !busy ? 0.55 : 1,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: disabled ? null : shadow,
          ),
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: side,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: disabled ? null : onTap,
              child: Padding(padding: pad, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.adc-form-group` with a label.
class AdcField extends StatelessWidget {
  const AdcField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text(
            label,
            style: adcText(12.5, weight: FontWeight.w700, color: adcGray7),
          ),
        ),
        child,
      ],
    ),
  );
}

InputDecoration adcInput({String? hint, String? error}) => InputDecoration(
  isDense: true,
  hintText: hint,
  errorText: error,
  hintStyle: adcText(13.5, color: const Color(0xFF9CA3AF)),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
  filled: true,
  fillColor: Colors.white,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: adcYellow, width: 2),
  ),
);

/// Dark top toast (`toastMessage` in the React dashboard).
class AdcToast extends StatelessWidget {
  const AdcToast({super.key, required this.text, required this.onClose});
  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Positioned(
    top: 20 + MediaQuery.paddingOf(context).top,
    left: 16,
    right: 16,
    child: Center(
      child: Enter(
        dy: -12,
        ms: 200,
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: adcInk,
            shape: const StadiumBorder(),
            elevation: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      text,
                      style: adcText(
                        13,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Dismiss',
                    child: GestureDetector(
                      onTap: onClose,
                      child: const Lucide(
                        'X',
                        size: 14,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Replaces the Web Audio oscillator "squelch" in `playWalkieSquelch`:
/// synthesises the same short tone as 16-bit PCM WAV and plays it.
class WalkieSquelch {
  WalkieSquelch._();
  static final _player = AudioPlayer();

  static Uint8List tone({required bool start, int rate = 22050}) {
    final dur = start ? 0.1 : 0.06;
    final n = (rate * dur).round();
    final data = ByteData(44 + n * 2);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + n * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, rate, Endian.little)
      ..setUint32(28, rate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, n * 2, Endian.little);
    var phase = 0.0;
    final g0 = start ? 0.12 : 0.09;
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      // start: sine 920→1450 Hz exponential over 70 ms; stop: 440 Hz triangle.
      final f = start
          ? 920 * math.pow(1450 / 920, math.min(t / 0.07, 1))
          : 440.0;
      phase += 2 * math.pi * f / rate;
      final wave = start
          ? math.sin(phase)
          : (2 / math.pi) * math.asin(math.sin(phase));
      final gain = g0 * math.pow(0.001 / g0, t / dur);
      data.setInt16(44 + i * 2, (wave * gain * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }

  static Future<void> play(bool start) async {
    try {
      await _player.play(
        BytesSource(tone(start: start), mimeType: 'audio/wav'),
      );
    } on Exception catch (e) {
      // Audio output is a non-essential cue (React swallows it too); log only.
      debugPrint('Walkie squelch unavailable: $e');
    }
  }
}

/// Scrollable management pane with an optional `.adc-fixed-action-bar`.
class AdcPane extends StatelessWidget {
  const AdcPane({
    super.key,
    required this.children,
    this.bottomBar,
    this.padding = const EdgeInsets.all(16),
  });
  final List<Widget> children;
  final Widget? bottomBar;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: SingleChildScrollView(
            padding: padding.copyWith(
              bottom: padding.bottom + (bottomBar != null ? 90 : 0) + bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        if (bottomBar != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: const Border(top: BorderSide(color: adcLine)),
                  boxShadow: [cssShadow(0, -4, 16, rgba(0, 0, 0, 0.05))],
                ),
                child: bottomBar,
              ),
            ),
          ),
      ],
    );
  }
}

/// Back button + title row used by every management sub-view.
class AdcSubHeader extends StatelessWidget {
  const AdcSubHeader({
    super.key,
    required this.title,
    required this.sub,
    required this.onBack,
    this.trailing,
  });
  final String title, sub;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Semantics(
          onTap: onBack,
          button: true,
          label: 'Back to Event Management',
          excludeSemantics: true,
          child: Material(
            color: adcSoft,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onBack,
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Center(
                  child: Lucide(
                    'ArrowLeft',
                    size: 18,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: adcText(18, weight: FontWeight.w800)),
              ),
              const SizedBox(height: 2),
              Text(sub, style: adcText(12, color: adcGray)),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// `.adc-summary-card`.
class AdcSummaryCard extends StatelessWidget {
  const AdcSummaryCard({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.sub,
    this.valueColor = adcInk,
  });
  final String title, icon, value, sub;
  final Color iconColor, valueColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: adcLine),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: adcText(11.5, weight: FontWeight.w600, color: adcGray),
              ),
            ),
            Lucide(icon, size: 14, color: iconColor),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Text(
            value,
            style: adcText(24, weight: FontWeight.w800, color: valueColor),
          ),
        ),
        Text(sub, style: adcText(11, color: const Color(0xFF9CA3AF))),
      ],
    ),
  );
}

/// 2-column grid of summary cards.
Widget adcSummaryGrid(List<Widget> cards) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Column(
    children: [
      for (var i = 0; i < cards.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[i]),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < cards.length ? cards[i + 1] : const SizedBox(),
              ),
            ],
          ),
        ),
      ],
    ],
  ),
);

/// `.adc-subtabs-row`.
class AdcSubTabs extends StatelessWidget {
  const AdcSubTabs({
    super.key,
    required this.tabs,
    required this.value,
    required this.onChanged,
  });
  final List<(String key, String icon, String label, int? count)> tabs;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: adcSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final (key, icon, label, count) in tabs)
          Expanded(
            child: Semantics(
              button: true,
              selected: value == key,
              child: GestureDetector(
                onTap: () => onChanged(key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: value == key ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: value == key
                        ? [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.08))]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon.isNotEmpty) ...[
                        Lucide(
                          icon,
                          size: 14,
                          color: value == key ? adcInk : adcGray,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adcText(
                            13,
                            weight: FontWeight.w700,
                            color: value == key ? adcInk : adcGray,
                          ),
                        ),
                      ),
                      if (count != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: value == key ? adcYellow : adcLine,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            '$count',
                            style: adcText(
                              10.5,
                              weight: FontWeight.w800,
                              color: value == key ? adcInk : adcGray7,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Search box with leading icon (`.adc-form-input` + Search).
class AdcSearch extends StatelessWidget {
  const AdcSearch({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Semantics(
      label: hint,
      child: TextField(
        onChanged: onChanged,
        style: adcText(13),
        decoration: adcInput(hint: hint).copyWith(
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 12, right: 8),
            child: Lucide('Search', size: 16, color: Color(0xFF9CA3AF)),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
        ),
      ),
    ),
  );
}

/// Empty-state box.
Widget adcEmpty(String title, String sub, {String icon = 'FileText'}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      decoration: BoxDecoration(
        color: adcFaint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: adcLine),
      ),
      child: Column(
        children: [
          Lucide(icon, size: 32, color: const Color(0xFF9CA3AF)),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: adcText(14, weight: FontWeight.w700, color: adcGray7),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: adcText(12, color: adcGray),
          ),
        ],
      ),
    );

/// Round avatar from a web/asset path.
Widget adcAvatar(String src, {double size = 44, String? label}) => ClipOval(
  child: SizedBox(
    width: size,
    height: size,
    child: adImage(src, width: size, height: size, semanticLabel: label),
  ),
);

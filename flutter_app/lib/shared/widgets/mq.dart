import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../icons/lucide.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';

/// Port of `src/components/mq.tsx`.

class Logo extends StatelessWidget {
  const Logo({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = math.min(
          c.maxWidth * (small ? 0.32 : 0.38),
          small ? 140.0 : 170.0,
        );
        return Center(
          child: Image.asset(
            a('brand/maatram-foundation-logo.png'),
            width: w,
            semanticLabel: 'Maatram Foundation',
          ),
        );
      },
    );
  }
}

enum Deco { tr, tl, both }

enum Footer { building, waves, landscape, none }

/// `.mq-shell > .mq-screen` with corner decoration and footer art.
class MqScreen extends StatelessWidget {
  const MqScreen({
    super.key,
    required this.children,
    this.deco = Deco.tr,
    this.footer = Footer.building,
    this.overlay,
  });

  final List<Widget> children;
  final Deco deco;
  final Footer footer;

  /// Absolutely positioned children (e.g. the ☰ shortcut button).
  final List<Widget>? overlay;

  @override
  Widget build(BuildContext context) {
    final g = gutter(context);
    final top = math.max(20.0, MediaQuery.paddingOf(context).top);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final sw = screenWidth(context);

    Widget footerArt() {
      switch (footer) {
        case Footer.building:
          return Image.asset(
            a('composites/foundation-building-footer.png'),
            width: sw,
            fit: BoxFit.fitWidth,
          );
        case Footer.landscape:
          return Image.asset(
            a('decorations/foundation-footer-landscape-composite.png'),
            width: sw,
            fit: BoxFit.fitWidth,
          );
        case Footer.waves:
          return SizedBox(
            height: 70,
            width: sw,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  bottom: 0,
                  width: sw * 0.55,
                  child: Image.asset(
                    a('decorations/bottom-wave-left.png'),
                    fit: BoxFit.fitWidth,
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  width: sw * 0.55,
                  child: Image.asset(
                    a('decorations/bottom-wave-right.png'),
                    fit: BoxFit.fitWidth,
                  ),
                ),
              ],
            ),
          );
        case Footer.none:
          return const SizedBox.shrink();
      }
    }

    final screen = Container(
      width: sw,
      decoration: BoxDecoration(
        color: MqColors.white,
        boxShadow: wide ? [cssShadow(0, 0, 40, rgba(0, 0, 0, 0.06))] : null,
      ),
      clipBehavior: Clip.hardEdge,
      // Content in a box adapter + footer in SliverFillRemaining keeps the
      // footer pinned to the bottom on short pages without asking the page
      // content for intrinsic sizes (which LayoutBuilder children reject).
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                if (deco == Deco.tr || deco == Deco.both)
                  Positioned(
                    top: 0,
                    right: 0,
                    width: math.min(sw * 0.34, 170),
                    child: Image.asset(
                      a('decorations/corner-wave-top-right.png'),
                      fit: BoxFit.fitWidth,
                    ),
                  ),
                if (deco == Deco.tl || deco == Deco.both)
                  Positioned(
                    top: 0,
                    left: 0,
                    width: math.min(sw * 0.28, 140),
                    child: Transform.flip(
                      flipX: true,
                      child: Image.asset(
                        a('decorations/corner-wave-top-right.png'),
                        fit: BoxFit.fitWidth,
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(g, top, g, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
                ...?overlay,
              ],
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Align(alignment: Alignment.bottomCenter, child: footerArt()),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: wide ? const Color(0xFFF4F2EC) : MqColors.white,
      body: Center(child: screen),
    );
  }
}

/// `.mq-back`
class MqBackButton extends StatelessWidget {
  const MqBackButton({super.key, this.to});
  final String? to;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Go back',
      child: Material(
        color: const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => navBack(context, to),
          child: const SizedBox(
            width: 34,
            height: 34,
            child: Lucide('ArrowLeft', size: 20, color: MqColors.ink),
          ),
        ),
      ),
    );
  }
}

/// `.mq-topnav` — 40px | 1fr | 40px.
class TopNav extends StatelessWidget {
  const TopNav({super.key, this.back});
  final String? back;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 40,
          child: Align(
            alignment: Alignment.centerLeft,
            child: MqBackButton(to: back),
          ),
        ),
        const Expanded(child: Logo(small: true)),
        const SizedBox(width: 40),
      ],
    );
  }
}

/// `.mq-hl` highlighted, skewed inline pill. Use inside [Text.rich].
InlineSpan hl(String text, TextStyle style) {
  final fs = style.fontSize ?? 16;
  const skew = -8 * math.pi / 180;
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: Transform(
      transform: Matrix4.skewX(skew),
      alignment: Alignment.center,
      child: Container(
        padding: EdgeInsets.fromLTRB(0.22 * fs, 0, 0.22 * fs, 0.04 * fs),
        decoration: BoxDecoration(
          gradient: mqHlGradient,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(0.38 * fs),
            topRight: Radius.circular(0.5 * fs),
            bottomRight: Radius.circular(0.38 * fs),
            bottomLeft: Radius.circular(0.5 * fs),
          ),
        ),
        child: Transform(
          transform: Matrix4.skewX(-skew),
          alignment: Alignment.center,
          child: Text(text, style: style.copyWith(fontStyle: FontStyle.italic)),
        ),
      ),
    ),
  );
}

enum TitleSize { xl, lg, md }

/// `.mq-title` style.
TextStyle mqTitleStyle(
  BuildContext context,
  TitleSize size, {
  bool italic = false,
}) {
  final fs = switch (size) {
    TitleSize.xl => vw(context, 8, 28, 40),
    TitleSize.lg => vw(context, 5.6, 20, 28),
    TitleSize.md => vw(context, 5.3, 19, 26),
  };
  return mqText(
    size: fs,
    weight: FontWeight.w800,
    color: MqColors.ink,
    height: 1.15,
    letterSpacingEm: -0.035,
    italic: italic,
  );
}

/// `.mq-title` heading made of plain text + highlighted parts.
class MqTitle extends StatelessWidget {
  const MqTitle(
    this.spans, {
    super.key,
    this.size = TitleSize.lg,
    this.italic = false,
    this.noWrap = false,
  });

  /// Each entry is either a String (plain) or an [HlText] (highlighted).
  final List<Object> spans;
  final TitleSize size;
  final bool italic;
  final bool noWrap;

  @override
  Widget build(BuildContext context) {
    final style = mqTitleStyle(context, size, italic: italic);
    final text = Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final s in spans)
            s is HlText ? hl(s.text, style) : TextSpan(text: s as String),
        ],
      ),
      textAlign: TextAlign.center,
      softWrap: !noWrap,
    );
    return noWrap ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
  }
}

class HlText {
  const HlText(this.text);
  final String text;
}

/// `.mq-sub`
class MqSub extends StatelessWidget {
  const MqSub(this.text, {super.key, this.marginTop = 6, this.maxWidthCh = 40});
  final String text;
  final double marginTop;
  final double? maxWidthCh;

  @override
  Widget build(BuildContext context) {
    final fs = vw(context, 3.15, 11.5, 15);
    // 1ch ≈ width of "0" in Poppins ≈ 0.62em
    final maxW = maxWidthCh == null ? double.infinity : maxWidthCh! * fs * 0.62;
    return Padding(
      padding: EdgeInsets.only(top: marginTop),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: mqText(size: fs, color: MqColors.navy, height: 1.45),
          ),
        ),
      ),
    );
  }
}

/// Positioned `.mq-strokes` decoration over a title (`position: relative` wrapper).
class WithStrokes extends StatelessWidget {
  const WithStrokes({
    super.key,
    required this.child,
    this.rightPct = 0.02,
    this.top = 0,
    this.alt = false,
    this.marginTop = 0,
  });
  final Widget child;
  final double rightPct;
  final double top;
  final bool alt;
  final double marginTop;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: marginTop),
      child: LayoutBuilder(
        builder: (context, c) {
          return Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [
              child,
              Positioned(
                right: c.maxWidth * rightPct,
                top: top,
                width: 44,
                child: IgnorePointer(
                  child: Image.asset(
                    a(
                      'decorations/${alt ? 'yellow-emphasis-strokes-alt' : 'yellow-emphasis-strokes'}.png',
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// `.mq-btn` primary pill with trailing arrow.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.showArrow = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final fs = vw(context, 3.8, 14, 18);
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Container(
        decoration: BoxDecoration(
          gradient: mqButtonGradient,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [cssShadow(0, 7, 14, rgba(14, 18, 28, 0.14))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: mqText(
                          size: fs,
                          weight: FontWeight.w800,
                          color: MqColors.ink,
                        ),
                      ),
                    ),
                    if (showArrow) ...[
                      const SizedBox(width: 10),
                      const Lucide(
                        'ArrowRight',
                        size: 20,
                        color: MqColors.ink,
                        strokeWidth: 2.4,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.mq-stepper2` (Basic Details · Volunteer Details · Verification).
class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    const labels = ['Basic Details', 'Volunteer Details', 'Verification'];
    final fs = vw(context, 2.3, 8.5, 11.5);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final colW = c.maxWidth / 3;
          return Stack(
            children: [
              // connectors
              for (var i = 0; i < 2; i++)
                Positioned(
                  top: 11,
                  left: colW * i + colW / 2 + 14,
                  width: colW - 28,
                  height: 2,
                  child: ColoredBox(
                    color: i + 1 < step
                        ? MqColors.yellow
                        : const Color(0xFFBFC2C9),
                  ),
                ),
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    SizedBox(
                      width: colW,
                      child: _StepItem(
                        n: i + 1,
                        label: labels[i],
                        step: step,
                        fs: fs,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({
    required this.n,
    required this.label,
    required this.step,
    required this.fs,
  });
  final int n;
  final String label;
  final int step;
  final double fs;

  @override
  Widget build(BuildContext context) {
    final done = n < step;
    final active = n == step;
    return Column(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? MqColors.yellow : Colors.white,
            border: Border.all(
              width: 1.5,
              color: active || done ? MqColors.yellow : const Color(0xFFBFC2C9),
            ),
          ),
          child: Text(
            done ? '✓' : '$n',
            style: mqText(
              size: 11,
              weight: FontWeight.w700,
              color: active
                  ? MqColors.ink
                  : done
                  ? MqColors.yellow
                  : const Color(0xFF5A606C),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          style: mqText(
            size: fs,
            weight: active ? FontWeight.w800 : FontWeight.w400,
            color: active ? MqColors.ink : const Color(0xFF555B68),
          ),
        ),
      ],
    );
  }
}

/// `RegHeader` — top nav, title, subtitle and stepper.
class RegHeader extends StatelessWidget {
  const RegHeader({super.key, required this.step, required this.back});
  final int step;
  final String back;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TopNav(back: back),
        const WithStrokes(
          marginTop: 12,
          rightPct: 0.04,
          top: -34,
          child: MqTitle(
            ['Other ', HlText('Volunteer'), ' Registration'],
            size: TitleSize.md,
            italic: true,
            noWrap: true,
          ),
        ),
        const MqSub(
          'Create your account and join the Maatram community.',
          marginTop: 4,
          maxWidthCh: null,
        ),
        Stepper2(step: step),
      ],
    );
  }
}

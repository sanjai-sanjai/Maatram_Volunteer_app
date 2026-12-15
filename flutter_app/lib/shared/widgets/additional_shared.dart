import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../icons/lucide.dart';
import 'app_nav.dart';

/// Port of `additional-shared.tsx` (scoped `ma-*` design language).

const Map<String, String> maPhotos = {
  'planting': 'assets/src/additional/planting-clean.jpg',
  'verification-team': 'assets/src/additional/verification-team.jpg',
  'cleanup': 'assets/src/additional/cleanup.jpg',
  'palm-team': 'assets/src/additional/palm-team.jpg',
  'interview': 'assets/src/additional/interview.jpg',
  'school': 'assets/src/additional/school.jpg',
  'cover': 'assets/src/additional/community-cover-clean.jpg',
  'hero': 'assets/src/additional/planting-hero-clean.jpg',
  'coordinator': 'assets/src/additional/coordinator.jpg',
  'kaviya': 'assets/src/additional/kaviya.jpg',
};

String maPhoto(String key) => maPhotos[key] ?? maPhotos['planting']!;

/// An event picture: a sample key (`planting`), a bundled asset
/// (`/assets/...`) or the address of one an admin uploaded.
class EventPhoto extends StatelessWidget {
  const EventPhoto(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
  });
  final String source;
  final double? width, height;
  final BoxFit fit;
  final Alignment alignment;
  final String? semanticLabel;

  static ImageProvider provider(String source) => source.startsWith('http')
      ? NetworkImage(source)
      : AssetImage(source.startsWith('/') ? asset(source) : maPhoto(source));

  @override
  Widget build(BuildContext context) => Image(
    image: provider(source),
    width: width,
    height: height,
    fit: fit,
    alignment: alignment,
    semanticLabel: semanticLabel,
    errorBuilder: (_, _, _) => Image.asset(
      maPhoto('planting'),
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
    ),
  );
}

/// `.ma-action` (ghost pill button).
class MaAction extends StatelessWidget {
  const MaAction({
    super.key,
    required this.child,
    this.onTap,
    this.background,
    this.gradient,
    this.border,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.minHeight = 30,
    this.radius = 999,
    this.fontSize = 11,
    this.fontWeight = FontWeight.w600,
    this.color = MqColors.ink,
    this.gap = 8,
    this.iconSize = 17,
    this.shadow,
    this.width,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? background;
  final Gradient? gradient;
  final BoxBorder? border;
  final EdgeInsets padding;
  final double minHeight;
  final double radius;
  final double fontSize;
  final FontWeight fontWeight;
  final Color color;
  final double gap;
  final double iconSize;
  final List<BoxShadow>? shadow;
  final double? width;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: background,
            gradient: gradient,
            border: border,
            borderRadius: r,
            boxShadow: shadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: r,
              hoverColor: MqColors.cream,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Padding(
                  padding: padding,
                  child: IconTheme.merge(
                    data: IconThemeData(size: iconSize, color: color),
                    child: DefaultTextStyle.merge(
                      style: mqText(
                        size: fontSize,
                        weight: fontWeight,
                        color: color,
                        height: 1.2,
                      ),
                      textAlign: TextAlign.center,
                      child: Center(widthFactor: 1, child: child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Row with gap helper used inside buttons.
class Gap extends StatelessWidget {
  const Gap(
    this.children, {
    super.key,
    this.gap = 8,
    this.mainAxisSize = MainAxisSize.min,
  });
  final List<Widget> children;
  final double gap;
  final MainAxisSize mainAxisSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: mainAxisSize,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          children[i],
        ],
      ],
    );
  }
}

/// `.ma-primary` (full width yellow pill).
class MaPrimary extends StatelessWidget {
  const MaPrimary({
    super.key,
    required this.child,
    this.onTap,
    this.minHeight = 36,
    this.fontSize = 13,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.radius = 999,
    this.shadow,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double minHeight;
  final double fontSize;
  final EdgeInsets padding;
  final double radius;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    return MaAction(
      onTap: onTap,
      width: double.infinity,
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [MqColors.yellowBright, MqColors.yellow],
      ),
      minHeight: minHeight,
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      padding: padding,
      radius: radius,
      shadow: shadow ?? MqShadows.xs,
      child: child,
    );
  }
}

/// `.ma-icon` round icon button.
class MaIconAction extends StatelessWidget {
  const MaIconAction({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.size = 34,
    this.iconSize = 17,
    this.iconWidget,
  });
  final String icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Widget? iconWidget;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: MqShadows.sm,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(
                child:
                    iconWidget ??
                    Lucide(icon, size: iconSize, color: MqColors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.ma-header` — back button, small logo, tools.
class MaHeader extends StatelessWidget {
  const MaHeader({
    super.key,
    this.back = '/dashboard',
    this.tools = const [],
    this.onBack,
    this.height = 59,
    this.showLogo = true,
    this.marginBottom = 8,
  });
  final String back;
  final List<Widget> tools;
  final VoidCallback? onBack;
  final double height;
  final bool showLogo;
  final double marginBottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: marginBottom),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, c) {
            return Row(
              children: [
                MaIconAction(
                  icon: 'ArrowLeft',
                  label: 'Go back',
                  onTap: () {
                    if (onBack != null) {
                      onBack!();
                    } else {
                      // history.back() when possible, otherwise the explicit target.
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).maybePop();
                      } else {
                        navReplace(context, back);
                      }
                    }
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: showLogo
                      ? Center(
                          child: Image.asset(
                            a('brand/maatram-foundation-logo.png'),
                            width: math.min(132, c.maxWidth * 0.4),
                            semanticLabel: 'Maatram Foundation',
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 34),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < tools.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        tools[i],
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// `.ma-page` — centred 520px column with corner wave, bottom wave and
/// optional bottom navigation.
class MaPage extends StatelessWidget {
  const MaPage({
    super.key,
    required this.children,
    this.active,
    this.padding,
    this.overlays = const [],
    this.background = Colors.white,
    this.controller,
  });
  final List<Widget> children;
  final String? active;
  final EdgeInsets? padding;
  final List<Widget> overlays;
  final Color background;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final w = math.min(mq.size.width, 520.0);
    final bottomPad = active != null
        ? 94.0 + mq.padding.bottom
        : 38.0 + mq.padding.bottom;
    return Scaffold(
      backgroundColor: background,
      body: Stack(
        children: [
          Center(
            child: SizedBox(
              width: w,
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    right: 0,
                    width: 95,
                    child: IgnorePointer(
                      child: Image.asset(
                        a('decorations/corner-wave-top-right.png'),
                        fit: BoxFit.fitWidth,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: SingleChildScrollView(
                      controller: controller,
                      padding:
                          padding ??
                          EdgeInsets.fromLTRB(
                            16,
                            14 + mq.padding.top,
                            16,
                            bottomPad,
                          ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                  // `.ma-bottom-wave` final style: yellow 17px chevron band.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 17,
                    child: IgnorePointer(
                      child: ClipPath(
                        clipper: _WaveClipper(),
                        child: const ColoredBox(color: MqColors.yellow),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (active != null) MaBottomNav(active: active!),
          ...overlays,
        ],
      ),
    );
  }
}

class _WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width * 0.15, s.height * 0.65)
    ..lineTo(s.width * 0.5, s.height)
    ..lineTo(s.width * 0.85, s.height * 0.65)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// `.ma-page > .mq-dashboard__bottom-nav` variant.
class MaBottomNav extends StatelessWidget {
  const MaBottomNav({super.key, required this.active});
  final String active;

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.sizeOf(context).width - 20, 498.0);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 10 + MediaQuery.paddingOf(context).bottom,
      child: Center(
        child: Container(
          width: w,
          height: 59,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: MqColors.borderSoft),
            boxShadow: MqShadows.sm,
          ),
          child: Row(
            children: [
              for (var i = 0; i < BottomNav.items.length; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: _MaNavItem(
                    item: BottomNav.items[i],
                    current: BottomNav.items[i].$2 == active,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MaNavItem extends StatelessWidget {
  const _MaNavItem({required this.item, required this.current});
  final (String, String, String) item;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: current,
      button: true,
      child: Material(
        color: current ? MqColors.yellow : Colors.transparent,
        borderRadius: BorderRadius.circular(40),
        child: InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: () => navTo(context, item.$1),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Lucide(
                item.$3,
                size: 22,
                strokeWidth: 1.8,
                color: current ? MqColors.ink : const Color(0xFF0D142D),
                fill: current ? MqColors.yellow : null,
              ),
              const SizedBox(height: 1),
              Text(
                item.$2,
                maxLines: 1,
                style: mqText(
                  size: 10,
                  height: 1.2,
                  weight: current ? FontWeight.w700 : FontWeight.w400,
                  color: current ? MqColors.ink : const Color(0xFF0D142D),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.ma-heading` — yellow left border + title + subtitle.
class MaHeading extends StatelessWidget {
  const MaHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.titleSize = 21,
    this.subSize = 11,
    this.borderWidth = 7,
    this.paddingLeft = 10,
    // 13px top margin collapses with the header's 8px bottom margin in CSS.
    this.margin = const EdgeInsets.only(top: 5, bottom: 15),
  });
  final String title;
  final String? subtitle;
  final double titleSize;
  final double subSize;
  final double borderWidth;
  final double paddingLeft;
  final EdgeInsets margin;

  /// `.ma-details .ma-heading` preset.
  MaHeading.details({
    super.key,
    required this.title,
    this.subtitle,
    this.titleSize = 17,
    double top = 11,
  }) : subSize = 9,
       borderWidth = 5,
       paddingLeft = 7,
       margin = EdgeInsets.only(top: top, bottom: 11);

  /// `.ma-modal .ma-heading` preset.
  const MaHeading.modal({super.key, required this.title, this.subtitle})
    : titleSize = 18,
      subSize = 9,
      borderWidth = 7,
      paddingLeft = 10,
      margin = const EdgeInsets.symmetric(vertical: 10);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border(
            left: BorderSide(color: MqColors.yellow, width: borderWidth),
          ),
        ),
        padding: EdgeInsets.only(left: paddingLeft),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: mqText(
                size: titleSize,
                weight: FontWeight.w800,
                height: 1.2,
                color: MqColors.ink,
              ),
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  subtitle!,
                  style: mqText(
                    size: subSize,
                    height: 1.25,
                    color: MqColors.navy,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.ma-meta` — location · date · time.
class MaMeta extends StatelessWidget {
  const MaMeta({
    super.key,
    required this.location,
    required this.date,
    required this.time,
    this.fontSize = 8,
    this.iconSize = 10,
  });
  final String location, date, time;
  final double fontSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    Widget item(String icon, String t, bool first) => Container(
      padding: EdgeInsets.only(left: first ? 0 : 4),
      decoration: first
          ? null
          : const BoxDecoration(
              border: Border(left: BorderSide(color: MqColors.border)),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lucide(icon, size: iconSize, color: MqColors.ink),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              t,
              style: mqText(size: fontSize, height: 1.25, color: MqColors.ink),
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        item('MapPin', location, true),
        item('CalendarDays', date, false),
        item('Clock3', time, false),
      ],
    );
  }
}

/// `.ma-progress`
class MaProgress extends StatelessWidget {
  const MaProgress({
    super.key,
    required this.value,
    required this.max,
    this.height = 7,
    this.color = MqColors.yellow,
  });
  final num value;
  final num max;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final f = max <= 0 ? 0.0 : (value / max).clamp(0, 1).toDouble();
    return Semantics(
      label: '$value of $max',
      child: Container(
        width: double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: MqColors.divider,
          borderRadius: BorderRadius.circular(8),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: f,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.ma-category` pill.
class MaCategory extends StatelessWidget {
  const MaCategory(
    this.text, {
    super.key,
    this.background = MqColors.yellowPale,
    this.fontSize = 8,
    this.weight = FontWeight.w600,
  });
  final String text;
  final Color background;
  final double fontSize;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Lucide('Leaf', size: 11, color: MqColors.ink),
          const SizedBox(width: 4),
          Text(
            text,
            style: mqText(
              size: fontSize,
              weight: weight,
              height: 1.1,
              color: MqColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// `.ma-overlay` + `.ma-modal` dialog (Radix Dialog equivalent).
Future<T?> showMaModal<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  Color background = Colors.white,
  double maxWidth = 420,
  bool sheet = false,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.48),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, a1, a2) {
      final mq = MediaQuery.of(ctx);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
        child: SafeArea(
          bottom: !sheet,
          child: Align(
            alignment: sheet ? Alignment.bottomCenter : Alignment.center,
            child: Container(
              // `.ma-modal--sheet`: full width up to 520, top corners 25.
              width: sheet
                  ? math.min(mq.size.width, 520)
                  : math.min(mq.size.width - 36, maxWidth),
              constraints: BoxConstraints(
                maxHeight: mq.size.height - 32 - mq.padding.vertical,
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: sheet
                    ? const BorderRadius.vertical(top: Radius.circular(25))
                    : BorderRadius.circular(22),
                boxShadow: MqShadows.md,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  scopesRoute: true,
                  explicitChildNodes: true,
                  namesRoute: true,
                  label: title,
                  child: Stack(
                    children: [
                      SingleChildScrollView(
                        padding: sheet
                            ? const EdgeInsets.fromLTRB(20, 17, 20, 35)
                            : const EdgeInsets.fromLTRB(18, 22, 18, 16),
                        child: DefaultTextStyle.merge(
                          style: mqText(size: 11, color: MqColors.ink),
                          child: builder(ctx),
                        ),
                      ),
                      Positioned(
                        right: 9,
                        top: 9,
                        child: MaIconAction(
                          icon: 'X',
                          label: 'Close',
                          size: 26,
                          iconSize: 16,
                          onTap: () => Navigator.of(ctx).pop(),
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
    },
    transitionBuilder: (ctx, anim, _, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

/// `.ma-modal > .mq-logo` (115px centred).
class MaModalLogo extends StatelessWidget {
  const MaModalLogo({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Center(
      child: Image.asset(
        a('brand/maatram-foundation-logo.png'),
        width: 115,
        semanticLabel: 'Maatram Foundation',
      ),
    ),
  );
}

/// `.ma-feedback` status message.
class MaFeedback extends StatelessWidget {
  const MaFeedback(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: MqColors.yellowPale,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: mqText(size: 11, color: MqColors.ink)),
    ),
  );
}

/// `.ma-notice` info banner.
class MaNotice extends StatelessWidget {
  const MaNotice({super.key, required this.text, this.icon = 'Info'});
  final String text;
  final String icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: MqColors.yellowPale,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Lucide(icon, size: 18, color: MqColors.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: mqText(size: 10, height: 1.35, color: MqColors.ink),
          ),
        ),
      ],
    ),
  );
}

/// Generic radial confetti burst (`ma-celebrate-confetti`/`mq-blast-confetti`).
class ConfettiPiece {
  const ConfettiPiece({
    required this.tx,
    required this.ty,
    required this.rot,
    required this.delay,
    required this.color,
    required this.w,
    required this.h,
    this.circle = false,
  });
  final double tx, ty, rot, delay, w, h;
  final Color color;
  final bool circle;
}

class ConfettiBurst extends StatelessWidget {
  const ConfettiBurst({
    super.key,
    required this.pieces,
    required this.elapsed,
    this.duration = 1.15,
    this.curve = const Cubic(0.15, 0.8, 0.35, 1),
    this.fadeInAt = 0.12,
    this.startScale = 0.3,
    this.endScale = 1,
  });
  final List<ConfettiPiece> pieces;

  /// Seconds since the burst started.
  final double elapsed;
  final double duration;
  final Curve curve;
  final double fadeInAt;
  final double startScale, endScale;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        for (final p in pieces)
          Builder(
            builder: (context) {
              final raw = ((elapsed - p.delay) / duration).clamp(0.0, 1.0);
              if (raw <= 0) return const SizedBox.shrink();
              final t = curve.transform(raw);
              final op = raw < fadeInAt
                  ? raw / fadeInAt
                  : 1 - (raw - fadeInAt) / (1 - fadeInAt);
              return Transform.translate(
                offset: Offset(p.tx * t, p.ty * t),
                child: Transform.rotate(
                  angle: p.rot * math.pi / 180 * t,
                  child: Transform.scale(
                    scale: startScale + (endScale - startScale) * t,
                    child: Opacity(
                      opacity: op.clamp(0.0, 1.0),
                      child: Container(
                        width: p.w,
                        height: p.h,
                        decoration: BoxDecoration(
                          color: p.color,
                          borderRadius: p.circle
                              ? BorderRadius.all(
                                  Radius.elliptical(p.w / 2, p.h / 2),
                                )
                              : BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// `Forward` — primary pill with trailing arrow that navigates.
class MaForward extends StatelessWidget {
  const MaForward({
    super.key,
    required this.to,
    required this.children,
    this.onTap,
    this.large = false,
  });
  final String to;
  final List<Widget> children;
  final VoidCallback? onTap;

  /// `.ma-community-detail > .ma-primary` variant.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final icon = large ? 21.0 : 17.0;
    return MaPrimary(
      onTap: () {
        onTap?.call();
        navTo(context, to);
      },
      minHeight: large ? 54 : 36,
      fontSize: large ? 16.5 : 13,
      padding: large
          ? const EdgeInsets.symmetric(horizontal: 22, vertical: 14)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shadow: large ? [cssShadow(0, 6, 18, rgba(254, 200, 2, 0.38))] : null,
      child: IconTheme.merge(
        data: IconThemeData(size: icon),
        child: Gap([
          ...children,
          Lucide('ArrowRight', size: icon, color: MqColors.ink),
        ], gap: large ? 10 : 8),
      ),
    );
  }
}

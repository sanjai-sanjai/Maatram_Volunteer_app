import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../chat/live_chat.dart' show PrivateImage;
import '../../core/platform/local_media.dart';
import '../../shared/widgets/floating_panel.dart';

/// Port of `src/components/admin/admin-ui.tsx` and the `.ad-*` tokens in
/// `src/styles/admin.css`.
abstract final class Ad {
  static const yellow = Color(0xFFFFC900);
  static const yellowDeep = Color(0xFFF5B900);
  static const yellowSoft = Color(0xFFFFF0A8);
  static const cream = Color(0xFFFFF9EC);
  static const cream1 = Color(0xFFFFFDF0);
  static const cream2 = Color(0xFFFFF8E1);
  static const cream3 = Color(0xFFFFF2CC);
  static const gold = Color(0xFFFDB813);
  static const goldDeep = Color(0xFFF6BE33);
  static const goldSoft = Color(0xFFFDE682);
  static const badge = Color(0xFFFFE8A3);
  static const crown = Color(0xFFEAA023);
  static const headline = Color(0xFF0B1B3D);
  static const subtext = Color(0xFF43526E);
  static const ink = Color(0xFF101116);
  static const navy = Color(0xFF26345F);
  static const muted = Color(0xFF65708A);
  static const border = Color(0xFFE7E8ED);
  static const green = Color(0xFF16B52B);
  static const greenDark = Color(0xFF08751B);
  static const greenSoft = Color(0xFFE9FBEA);
  static const blue = Color(0xFF2E75D4);
  static const blueSoft = Color(0xFFEAF3FF);
  static const purple = Color(0xFF7A4FD6);
  static const purpleSoft = Color(0xFFF2ECFF);
  static const danger = Color(0xFFE83C3C);
  static final shadow = [cssShadow(0, 6, 18, rgba(16, 17, 22, 0.06))];
}

TextStyle adText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = Ad.ink,
  double? height,
  double? letterSpacingEm,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
  letterSpacingEm: letterSpacingEm,
);

/// Image from a web path (`/src/assets/...`, `/assets/...`), a web link, a
/// `private:bucket/path` file, or a local file.
Widget adImage(
  String src, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  String? semanticLabel,
}) {
  if (src.isEmpty) src = 'assets/src/admin/palm-seeds-event-image.png';
  if (src.startsWith('private:')) {
    final cut = src.indexOf('/');
    return PrivateImage(
      src.substring(8, cut),
      src.substring(cut + 1),
      width: width,
      height: height,
      fit: fit,
      label: semanticLabel ?? 'Photo',
    );
  }
  if (src.startsWith('https://') || src.startsWith('http://')) {
    return Image.network(
      src,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder: (_, _, _) => Image.asset(
        'assets/src/admin/palm-seeds-event-image.png',
        width: width,
        height: height,
        fit: fit,
        semanticLabel: semanticLabel,
      ),
    );
  }
  if (src.startsWith('/')) {
    final mapped = asset(src);
    if (!mapped.startsWith('/')) {
      return Image.asset(
        mapped,
        width: width,
        height: height,
        fit: fit,
        semanticLabel: semanticLabel,
      );
    }
  }
  return Image(
    image: localImageProvider(src),
    width: width,
    height: height,
    fit: fit,
    semanticLabel: semanticLabel,
  );
}

/// `AdminFrame` — `.ad-shell` + `.ad-page` (+ fixed bottom nav when [nav]).
class AdminFrame extends StatelessWidget {
  const AdminFrame({
    super.key,
    required this.children,
    this.nav,
    this.wide = false,
    this.gap = 16,
    this.overlays = const [],
    this.controller,
    this.bottomBar,
    this.gradient,
  });
  final List<Widget> children;
  final String? nav;
  final bool wide;
  final double gap;
  final List<Widget> overlays;
  final ScrollController? controller;

  /// Optional fixed bar at the bottom (e.g. wizard actions) when no nav.
  final Widget? bottomBar;

  /// Page background (e.g. `.ad-page--success` radial gradient).
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final maxW = wide ? 928.0 : 560.0;
    final desktop = mq.size.width >= 700;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // Floating dropdowns take no space, so they add no gap either.
      if (i > 0 && children[i] is! FloatingPanel) {
        items.add(SizedBox(height: wide ? 20 : gap));
      }
      items.add(children[i]);
    }
    return Scaffold(
      backgroundColor: desktop ? Ad.cream : Colors.white,
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: math.min(mq.size.width, maxW),
              decoration: BoxDecoration(
                color: desktop || gradient != null ? Colors.white : null,
                gradient: gradient,
                boxShadow: desktop
                    ? [cssShadow(0, 0, 40, rgba(0, 0, 0, 0.05))]
                    : null,
              ),
              child: SingleChildScrollView(
                controller: controller,
                padding: EdgeInsets.fromLTRB(
                  desktop ? 16 : 12,
                  18 + mq.padding.top,
                  desktop ? 16 : 12,
                  (nav != null ? 104 : 28) +
                      mq.padding.bottom +
                      (bottomBar != null ? 90 : 0),
                ),
                child: DefaultTextStyle.merge(
                  style: adText(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: items,
                  ),
                ),
              ),
            ),
          ),
          if (nav != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Center(
                child: SizedBox(
                  width: math.min(mq.size.width, maxW),
                  child: AdminBottomNav(active: nav!),
                ),
              ),
            ),
          if (bottomBar != null && nav == null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Center(
                child: SizedBox(
                  width: math.min(mq.size.width, maxW),
                  child: bottomBar,
                ),
              ),
            ),
          ...overlays,
        ],
      ),
    );
  }
}

/// `AdminBack` — `.ad-round-btn`; [to] null → history back.
class AdminBack extends StatelessWidget {
  const AdminBack({super.key, this.to, this.onTap});
  final String? to;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AdRoundBtn(
    icon: 'ArrowLeft',
    label: 'Go back',
    onTap:
        onTap ??
        () {
          if (to != null) {
            navReplace(context, to!);
          } else if (context.canPop()) {
            context.pop();
          } else {
            navReplace(context, '/admin');
          }
        },
  );
}

class AdRoundBtn extends StatelessWidget {
  const AdRoundBtn({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.size = 44,
    this.iconSize = 24,
    this.child,
  });
  final String icon, label;
  final VoidCallback? onTap;
  final double size, iconSize;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: Ad.border)),
      elevation: 0,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: Ad.shadow,
          ),
          child: Center(
            child: child ?? Lucide(icon, size: iconSize, color: Ad.ink),
          ),
        ),
      ),
    ),
  );
}

/// `PageHeader`
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.sub,
    this.back,
    this.icon,
    this.right,
    this.onBack,
  });
  final String title;
  final String? sub;
  final String? back;
  final Widget? icon;
  final Widget? right;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AdminBack(to: back, onTap: onBack),
      const SizedBox(width: 12),
      if (icon != null) ...[
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: Ad.yellowSoft,
            shape: BoxShape.circle,
          ),
          child: Center(child: icon),
        ),
        const SizedBox(width: 12),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: adText(
                22,
                weight: FontWeight.w700,
                height: 1.2,
                letterSpacingEm: -0.02,
              ),
            ),
            if (sub != null) ...[
              const SizedBox(height: 2),
              Text(sub!, style: adText(14, color: Ad.navy, height: 1.35)),
            ],
          ],
        ),
      ),
      if (right != null) ...[const SizedBox(width: 12), right!],
    ],
  );
}

const _navItems = [
  ('Home', '/admin', 'House'),
  ('Events', '/admin/manage/events', 'CalendarDays'),
  ('Communities', '/admin/communities', 'UsersRound'),
  ('Volunteers', '/admin/volunteers', 'Users'),
  ('Reports', '/admin/reports', 'ChartNoAxesColumnIncreasing'),
];

/// `AdminBottomNav`
class AdminBottomNav extends StatelessWidget {
  const AdminBottomNav({super.key, required this.active});
  final String active;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Admin navigation',
    container: true,
    child: Container(
      padding: EdgeInsets.fromLTRB(
        6,
        8,
        6,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Ad.border)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [cssShadow(0, -6, 20, rgba(16, 17, 22, 0.05))],
      ),
      child: Row(
        children: [
          for (final (label, to, icon) in _navItems)
            Expanded(
              child: Semantics(
                selected: active == label,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => navReplace(context, to),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: active == label ? Ad.yellow : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Lucide(
                          icon,
                          size: 22,
                          color: active == label ? Ad.ink : Ad.navy,
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: adText(
                              11,
                              weight: active == label
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: active == label ? Ad.ink : Ad.navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

const _steps = [
  ('Event Details', 'CalendarDays', '/admin/opportunities/new'),
  ('Event Guide', 'BookOpen', '/admin/opportunities/new/guide'),
  ('Review & Publish', 'CircleCheck', '/admin/opportunities/new/review'),
];

/// `WizardHeader`
class WizardHeader extends StatelessWidget {
  const WizardHeader({super.key, required this.step, this.onStep});
  final int step;
  final ValueChanged<String>? onStep;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          AdminBack(to: step == 1 ? '/admin' : _steps[step - 2].$3),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create Opportunity',
                  style: adText(
                    22,
                    weight: FontWeight.w700,
                    height: 1.2,
                    letterSpacingEm: -0.02,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Add a new volunteering event',
                  style: adText(14, color: Ad.navy, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Step $step of 3',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$step / 3', style: adText(16, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var n = 1; n <= 3; n++) ...[
                      if (n > 1) const SizedBox(width: 4),
                      Container(
                        width: 18,
                        height: 6,
                        decoration: BoxDecoration(
                          color: n <= step ? Ad.yellow : Ad.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Ad.cream,
          border: Border.all(color: const Color(0xFFF2E6C4)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            for (final (i, (label, icon, to)) in _steps.indexed)
              Expanded(
                child: Opacity(
                  opacity: i + 1 > step ? 0.75 : 1,
                  child: InkWell(
                    onTap: i + 1 > step ? null : () => onStep?.call(to),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: i + 1 == step
                            ? const Color(0xFFFFF8DC)
                            : Colors.transparent,
                        border: Border(
                          bottom: BorderSide(
                            color: i + 1 == step
                                ? Ad.yellow
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Lucide(
                            icon,
                            size: 18,
                            color: i + 1 == step ? Ad.ink : Ad.navy,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: adText(
                                13,
                                weight: FontWeight.w600,
                                color: i + 1 == step ? Ad.ink : Ad.navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// `SectionHead`
class SectionHead extends StatelessWidget {
  const SectionHead({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.art,
    this.trailing,
  });
  final Widget icon;
  final String title;
  final String? sub;
  final Widget? art;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AdIconTile(large: true, child: icon),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: adText(20, weight: FontWeight.w700)),
            if (sub != null) ...[
              const SizedBox(height: 2),
              Text(sub!, style: adText(14, color: Ad.navy)),
            ],
          ],
        ),
      ),
      if (art != null) ...[const SizedBox(width: 12), art!],
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ],
  );
}

/// `.ad-icon-tile`
class AdIconTile extends StatelessWidget {
  const AdIconTile({
    super.key,
    required this.child,
    this.large = false,
    this.size,
    this.background = Ad.yellowSoft,
    this.radius,
  });
  final Widget child;
  final bool large;
  final double? size;
  final Color background;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final s = size ?? (large ? 52.0 : 44.0);
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius ?? (large ? s / 2 : 14)),
      ),
      child: Center(
        child: IconTheme.merge(
          data: const IconThemeData(color: Ad.ink),
          child: child,
        ),
      ),
    );
  }
}

enum ChipTone { yellow, green, blue, purple, mint, gray, live }

(Color, Color) chipColors(ChipTone t) => switch (t) {
  ChipTone.yellow => (Ad.yellowSoft, const Color(0xFF6B4E00)),
  ChipTone.green || ChipTone.live => (Ad.greenSoft, Ad.greenDark),
  ChipTone.blue => (Ad.blueSoft, Ad.blue),
  ChipTone.purple => (Ad.purpleSoft, Ad.purple),
  ChipTone.mint => (const Color(0xFFE3F7EE), const Color(0xFF11804D)),
  ChipTone.gray => (const Color(0xFFF0F1F4), Ad.muted),
};

/// `Chip` (`.ad-chip--tone`)
class AdChip extends StatelessWidget {
  const AdChip(
    this.label, {
    super.key,
    this.tone = ChipTone.yellow,
    this.icon,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });
  final String label;
  final ChipTone tone;
  final String? icon;
  final double fontSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = chipColors(tone);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tone == ChipTone.live) ...[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Ad.green,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (icon != null) ...[
            Lucide(icon!, size: fontSize + 2, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: adText(fontSize, weight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

ChipTone categoryTone(String c) => switch (c) {
  'Community Service' => ChipTone.purple,
  'Environment' => ChipTone.mint,
  'Event Support' => ChipTone.purple,
  _ => ChipTone.yellow,
};

/// `.ad-card`
class AdCard extends StatelessWidget {
  const AdCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 20,
    this.color = Colors.white,
    this.border,
    this.onTap,
    this.clip = false,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color color;
  final BoxBorder? border;
  final VoidCallback? onTap;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: color,
        border: border ?? Border.all(color: Ad.border),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: Ad.shadow,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// `EventSummaryCard`
class EventSummaryCard extends StatelessWidget {
  const EventSummaryCard({
    super.key,
    required this.name,
    required this.category,
    required this.fullLocation,
    required this.date,
    required this.time,
    required this.needed,
    required this.image,
    this.onEdit,
    this.badge,
  });
  final String name, category, fullLocation, date, time, image;
  final int needed;
  final VoidCallback? onEdit;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width <= 380;
    Widget meta(String icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Lucide(icon, size: 16, color: Ad.ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: adText(13, color: Ad.navy)),
          ),
        ],
      ),
    );
    return AdCard(
      padding: const EdgeInsets.all(12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 140),
                child: adImage(
                  image,
                  width: narrow ? 96 : 128,
                  semanticLabel: name,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AdChip(category, tone: categoryTone(category)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (onEdit != null) EditBtn(onTap: onEdit!),
                      ?badge,
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(name, style: adText(18, weight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  meta('MapPin', fullLocation),
                  meta('CalendarDays', date),
                  meta('Clock', time),
                  meta('Users', '$needed Volunteers Needed'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `EditBtn`
class EditBtn extends StatelessWidget {
  const EditBtn({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Ad.cream,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Color(0xFFEBCB6A)),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Lucide('Pencil', size: 18, color: Ad.ink),
            const SizedBox(width: 4),
            Text('Edit', style: adText(13, weight: FontWeight.w600)),
          ],
        ),
      ),
    ),
  );
}

/// `Progress` — `.ad-progress`
class AdProgress extends StatelessWidget {
  const AdProgress({
    super.key,
    required this.value,
    this.height = 8,
    this.color = Ad.green,
    this.track = const Color(0xFFEDEEF2),
  });
  final num value;
  final double height;
  final Color color, track;

  @override
  Widget build(BuildContext context) => Semantics(
    value: '${value.round()}%',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: track)),
            Positioned.fill(
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 200),
                curve: Curves.ease,
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                widthFactor: (value.toDouble() / 100).clamp(0.0, 1.0),
                child: ColoredBox(color: color),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Yellow primary button used across admin (`.ad-btn--primary`).
class AdButton extends StatelessWidget {
  const AdButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.primary = true,
    this.minHeight = 52,
    this.fontSize = 16,
    this.expand = true,
    this.color,
    this.textColor,
    this.border,
  });
  final String label;
  final String? icon, trailingIcon;
  final VoidCallback? onTap;
  final bool primary, expand;
  final double minHeight, fontSize;
  final Color? color, textColor;
  final BorderSide? border;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? (primary ? Ad.yellow : Colors.white);
    final fg = textColor ?? Ad.ink;
    final btn = Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side:
              border ??
              (primary ? BorderSide.none : const BorderSide(color: Ad.border)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Lucide(icon!, size: fontSize + 4, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: adText(
                        fontSize,
                        weight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 8),
                    Lucide(trailingIcon!, size: fontSize + 4, color: fg),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return btn;
  }
}

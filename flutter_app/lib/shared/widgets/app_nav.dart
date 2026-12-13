import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../icons/lucide.dart';

/// Port of `AppNav.tsx` BottomNav (`.mq-dashboard__bottom-nav`).
class BottomNav extends StatelessWidget {
  const BottomNav({super.key, required this.active});
  final String active;

  static const items = [
    ('/dashboard', 'Home', 'House'),
    ('/explore', 'Explore', 'Compass'),
    ('/community', 'Community', 'Users'),
    ('/impact', 'Impact', 'ChartNoAxesColumnIncreasing'),
    ('/profile', 'Profile', 'UserRound'),
  ];

  /// Height of the floating bar + its bottom offset (for content padding).
  static double reserved(BuildContext context) =>
      62 + 10 + MediaQuery.paddingOf(context).bottom;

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
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            boxShadow: [cssShadow(0, 6, 22, rgba(0, 0, 0, 0.12))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                decoration: BoxDecoration(
                  color: const Color.fromRGBO(255, 255, 255, 0.96),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0xFFF1F0EF)),
                ),
                child: Semantics(
                  label: 'Main navigation',
                  child: Row(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(width: 3),
                        Expanded(
                          child: _NavItem(
                            item: items[i],
                            current: active == items[i].$2,
                          ),
                        ),
                      ],
                    ],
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

class _NavItem extends StatelessWidget {
  const _NavItem({required this.item, required this.current});
  final (String, String, String) item;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: current,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => navTo(context, item.$1),
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: current
                  ? cssGradient(110, const [
                      Color(0xFFFFE979),
                      Color(0xFFFFC900),
                    ])
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Lucide(
                  item.$3,
                  size: 22,
                  strokeWidth: 1.8,
                  color: current ? MqColors.ink : const Color(0xFF0D142D),
                  fill: current ? MqColors.ink : null,
                ),
                const SizedBox(height: 3),
                Text(
                  item.$2,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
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
      ),
    );
  }
}

/// `.mq-dashboard__nav-wave` — decorative waves under the bottom nav.
class NavWave extends StatelessWidget {
  const NavWave({super.key});

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.sizeOf(context).width, 520.0);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Center(
          child: SizedBox(
            width: w,
            height: 46,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  left: 0,
                  bottom: 0,
                  width: w * 0.55,
                  child: Image.asset(
                    a('decorations/bottom-wave-left.png'),
                    fit: BoxFit.fitWidth,
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  width: w * 0.55,
                  child: Image.asset(
                    a('decorations/bottom-wave-right.png'),
                    fit: BoxFit.fitWidth,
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

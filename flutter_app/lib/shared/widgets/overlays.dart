import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import '../icons/lucide.dart';

const _scrim = Color.fromRGBO(8, 9, 13, 0.45);

/// `.mq-overlay > .mq-drawer` — left drawer.
Future<void> showSideDrawer(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: _scrim,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, a1, a2) {
      final w = math.min(MediaQuery.sizeOf(ctx).width * 0.82, 320.0);
      return Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: w,
            height: double.infinity,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                18,
                24 + MediaQuery.paddingOf(ctx).top,
                18,
                24,
              ),
              child: builder(ctx),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(-1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
      child: child,
    ),
  );
}

/// `.mq-overlay > .mq-sheet` — bottom sheet with SheetHead (title + close).
Future<T?> showMqSheet<T>(
  BuildContext context, {
  String? title,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: _scrim,
    builder: (ctx) {
      final maxH = MediaQuery.sizeOf(ctx).height * 0.85;
      return Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: maxH),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                22,
                20,
                24 + MediaQuery.paddingOf(ctx).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null)
                    SheetHead(
                      title: title,
                      onClose: () => Navigator.of(ctx).pop(),
                    ),
                  builder(ctx),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class SheetHead extends StatelessWidget {
  const SheetHead({super.key, required this.title, required this.onClose});
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: mqText(
                size: 20,
                weight: FontWeight.w800,
                color: MqColors.text,
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Close',
            child: Material(
              color: const Color(0xFFF1F1F1),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onClose,
                child: const SizedBox(
                  width: 34,
                  height: 34,
                  child: Center(
                    child: Lucide('X', size: 20, color: MqColors.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.mq-list-item`
class MqListItem extends StatelessWidget {
  const MqListItem({
    super.key,
    required this.label,
    this.icon,
    this.iconColor,
    this.onTap,
  });
  final String label;
  final String? icon;
  final Color? iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: MqColors.borderSoft)),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Lucide(icon!, size: 18, color: iconColor ?? MqColors.ink),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                label,
                style: mqText(weight: FontWeight.w600, color: MqColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

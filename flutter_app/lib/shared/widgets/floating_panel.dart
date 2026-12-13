import 'package:material_ui/material_ui.dart';

/// A dropdown that floats over the page (CSS `position: absolute`) instead of
/// pushing the content below it down. Takes no space in the layout.
class FloatingPanel extends StatefulWidget {
  const FloatingPanel({
    super.key,
    required this.child,
    this.left = false,
    this.offset = Offset.zero,
  });
  final Widget child;

  /// Align with the left edge of the slot instead of the right edge.
  final bool left;
  final Offset offset;

  @override
  State<FloatingPanel> createState() => _FloatingPanelState();
}

class _FloatingPanelState extends State<FloatingPanel> {
  final _link = LayerLink();
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) {
    final target = widget.left ? Alignment.bottomLeft : Alignment.bottomRight;
    final follower = widget.left ? Alignment.topLeft : Alignment.topRight;
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) => Align(
          alignment: follower,
          child: CompositedTransformFollower(
            link: _link,
            targetAnchor: target,
            followerAnchor: follower,
            offset: widget.offset,
            child: Material(
              type: MaterialType.transparency,
              // Column gives the panel unbounded height, so it hugs its content.
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [widget.child],
              ),
            ),
          ),
        ),
        child: const SizedBox(width: double.infinity),
      ),
    );
  }
}

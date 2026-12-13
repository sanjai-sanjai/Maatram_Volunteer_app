import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'lucide_data.dart';

/// Renders a lucide-react icon with identical geometry, stroke width and fill
/// support (`<Icon size strokeWidth fill color />`).
class Lucide extends StatelessWidget {
  const Lucide(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
    this.fill,
    this.semanticLabel,
  });

  final String name;
  final double size;
  final Color? color;
  final double strokeWidth;
  final Color? fill;
  final String? semanticLabel;

  static final Map<String, String> _cache = {};

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final body = lucideData[name];
    assert(body != null, 'Unknown lucide icon $name');
    final c =
        color ??
        DefaultTextStyle.of(context).style.color ??
        const Color(0xFF000000);
    final fillAttr = fill == null ? 'none' : _hex(fill!);
    final fillOpacity = fill == null ? 1.0 : fill!.a;
    final key = '$name|${_hex(c)}|${c.a}|$strokeWidth|$fillAttr|$fillOpacity';
    final svg = _cache.putIfAbsent(
      key,
      () =>
          '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
          'fill="$fillAttr" fill-opacity="$fillOpacity" stroke="${_hex(c)}" stroke-opacity="${c.a}" '
          'stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round">${body ?? ''}</svg>',
    );
    // Center keeps the requested size even inside a tight SizedBox.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        semanticsLabel: semanticLabel,
      ),
    );
  }
}

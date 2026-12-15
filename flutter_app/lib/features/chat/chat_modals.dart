import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart' show accountError;
import '../../core/data/mock_data.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/media/geotag_proof_flow.dart'
    show DeviceLocation, fetchDeviceLocation;
import '../../shared/widgets/motion.dart';
import '../account/account_ui.dart' show FormError;

/// Modals from `chat-screen.tsx` that share the `.ma-assigned-modal` shell.

const _ink = Color(0xFF0F172A);
const _slate = Color(0xFF64748B);

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _ink,
  double? height,
  bool italic = false,
  double? ls,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
  italic: italic,
).copyWith(letterSpacing: ls);

/// `.ma-assigned-modal-backdrop` + `.ma-assigned-modal` — bottom-anchored sheet.
Future<T?> showAssignedModal<T>(
  BuildContext context, {
  required String label,
  required WidgetBuilder builder,
  double maxWidth = 480,
  double widthFactor = 1,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: label,
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.55),
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (ctx, _, _) {
      final size = MediaQuery.sizeOf(ctx);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: math.min(size.width * widthFactor, maxWidth),
            constraints: BoxConstraints(maxHeight: size.height * 0.88),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              boxShadow: [cssShadow(0, -8, 30, rgba(0, 0, 0, 0.2))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                label: label,
                child: builder(ctx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, _, child) {
      final c = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.16, 1, 0.3, 1),
      );
      return FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.15),
            end: Offset.zero,
          ).animate(c),
          child: child,
        ),
      );
    },
  );
}

/// `.ma-assigned-modal-head`
class AssignedModalHead extends StatelessWidget {
  const AssignedModalHead({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.sub,
    this.iconSize = 18,
    this.boxSize = 36,
  });
  final String icon;
  final Color iconBg, iconColor;
  final String title, sub;
  final double iconSize, boxSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: const BoxDecoration(
        color: Color(0xFFFAFAFA),
        border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Lucide(
                icon,
                size: iconSize,
                strokeWidth: 2.4,
                color: iconColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _t(15, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(sub, style: _t(11, color: _slate)),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Close',
            child: InkResponse(
              onTap: () => Navigator.of(context).pop(),
              radius: 20,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Lucide('X', size: 18, color: Color(0xFF6B7280)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.ma-assigned-modal-foot`
class AssignedModalFoot extends StatelessWidget {
  const AssignedModalFoot({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.background = const Color(0xFFFAFAFA),
  });
  final List<Widget> children;
  final EdgeInsets padding;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: background,
      border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
    ),
    child: Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          children[i],
        ],
      ],
    ),
  );
}

class ModalBtn extends StatelessWidget {
  const ModalBtn({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.leading,
    this.trailing,
    this.height = 42,
    this.fontSize = 13,
    this.radius = 12,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final String? leading, trailing;
  final double height, fontSize, radius;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? _ink : const Color(0xFF334155);
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: primary ? MqColors.yellow : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(radius),
          border: primary ? null : Border.all(color: const Color(0xFFCBD5E1)),
          boxShadow: primary && onTap != null
              ? [cssShadow(0, 2, 8, rgba(254, 200, 2, 0.4))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leading != null) ...[
                    Lucide(leading!, size: 16, strokeWidth: 2.4, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(
                        fontSize,
                        weight: primary ? FontWeight.w800 : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 6),
                    Lucide(trailing!, size: 14, color: fg),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.ma-status-pill` variants.
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.text, {
    super.key,
    required this.tone,
    this.icon,
    this.fontSize = 11,
  });
  final String text;
  final String tone; // green | amber | blue | red | gray
  final String? icon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      'green' => (
        const Color(0xFFDCFCE7),
        const Color(0xFF15803D),
        const Color(0xFF86EFAC),
      ),
      'amber' => (
        const Color(0xFFFEF3C7),
        const Color(0xFFD97706),
        const Color(0xFFFDE68A),
      ),
      'blue' => (
        const Color(0xFFEFF6FF),
        const Color(0xFF2563EB),
        const Color(0xFFDBEAFE),
      ),
      'red' => (
        const Color(0xFFFEF2F2),
        const Color(0xFFDC2626),
        const Color(0xFFFECACA),
      ),
      _ => (
        const Color(0xFFF1F5F9),
        const Color(0xFF334155),
        const Color(0xFFF1F5F9),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Lucide(icon!, size: 12, strokeWidth: 3, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: _t(fontSize, weight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Full-screen photo preview used by the proof / bill modals.
Future<void> showPhotoLightbox(
  BuildContext context,
  String assetPath, {
  String? caption,
  bool dark = false,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Photo preview',
    barrierColor: Color.fromRGBO(0, 0, 0, dark ? 0.88 : 0.85),
    pageBuilder: (ctx, _, _) {
      final size = MediaQuery.sizeOf(ctx);
      final img = ClipRRect(
        borderRadius: BorderRadius.circular(dark ? 8 : 12),
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          semanticLabel: caption ?? 'Enlarged proof',
        ),
      );
      return GestureDetector(
        onTap: () => Navigator.of(ctx).pop(),
        child: Material(
          type: MaterialType.transparency,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: dark
                  ? GestureDetector(
                      onTap: () {},
                      child: Container(
                        width: math.min(440, size.width * 0.92),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _ink,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Stack(
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: size.height * 0.75,
                                  ),
                                  child: Container(
                                    color: const Color(0xFF1E293B),
                                    child: img,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  caption ?? '',
                                  textAlign: TextAlign.center,
                                  style: _t(
                                    12,
                                    weight: FontWeight.w600,
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                              ],
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: InkResponse(
                                onTap: () => Navigator.of(ctx).pop(),
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: const BoxDecoration(
                                    color: Color.fromRGBO(255, 255, 255, 0.25),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: Lucide(
                                      'X',
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: size.width * 0.92,
                            maxHeight: size.height * 0.75,
                          ),
                          child: img,
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(
                            'Close Full Photo',
                            style: _t(12, weight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// GPS attendance radius modal
// ---------------------------------------------------------------------------

/// Returns `true` when the user tapped "Great! View in Action Centre".
Future<bool?> showGpsAttendanceModal(
  BuildContext context, {
  required String eventName,
  required bool initialAttended,
  required Future<Json> Function(DeviceLocation? at) onConfirmed,
  Json? live,
}) {
  return showAssignedModal<bool>(
    context,
    label: 'Location Precision & Perfection',
    maxWidth: 440,
    widthFactor: 0.94,
    builder: (_) => _GpsAttendance(
      eventName: eventName,
      initialAttended: initialAttended,
      onConfirmed: onConfirmed,
      live: live,
    ),
  );
}

class _GpsAttendance extends StatefulWidget {
  const _GpsAttendance({
    required this.eventName,
    required this.initialAttended,
    required this.onConfirmed,
    this.live,
  });
  final String eventName;
  final bool initialAttended;

  /// Records the attendance. Gets the phone's position when signed in.
  final Future<Json> Function(DeviceLocation? at) onConfirmed;

  /// The event's Action Centre data; null in the demo.
  final Json? live;

  @override
  State<_GpsAttendance> createState() => _GpsAttendanceState();
}

class _GpsAttendanceState extends State<_GpsAttendance>
    with TickerProviderStateMixin {
  late String _step = widget.initialAttended ? 'confirmed' : 'precision';
  String _precision = 'high';
  int _phase = 0;
  late int _distance = widget.live == null
      ? 300
      : (_att?['distance'] as num? ?? _radius).toInt();
  String? _error;
  DeviceLocation? _at;
  late String _markedAt = '${_att?['markedAt'] ?? ''}';

  Json? get _event => widget.live?['event'] as Json?;
  Json? get _att => widget.live?['attendance'] as Json?;
  num get _radius => _event?['radius'] as num? ?? 300;
  String get _accuracy => _at == null ? '…' : '±${_at!.accuracy} m';

  String _status = 'Calibrating High-Precision GPS...';
  final List<Timer> _timers = [];
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  /// Reads the real position and lets the server measure the distance.
  Future<void> _scanLive() async {
    setState(() {
      _step = 'scanning';
      _error = null;
      _phase = 1;
      _distance = _radius.toInt();
      _status = 'Reading your location…';
    });
    try {
      final at = await fetchDeviceLocation(
        timeout: const Duration(seconds: 20),
      );
      if (!mounted) return;
      if (at == null) {
        throw const FormatException(
          'Your location could not be read. Turn on location and allow access for this app, then try again.',
        );
      }
      setState(() {
        _at = at;
        _phase = 2;
        _status = 'Measuring the distance to the event…';
      });
      final r = await widget.onConfirmed(at);
      if (!mounted) return;
      setState(() {
        _phase = 4;
        _distance = (r['distance'] as num).toInt();
        _markedAt = '${r['markedAt']}';
        _status = 'Verified! You are $_distance m from the event.';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted) setState(() => _step = 'confirmed');
    } catch (e) {
      if (mounted) {
        setState(() {
          _step = 'precision';
          _error = accountError(e);
        });
      }
    }
  }

  void _startScan() {
    if (widget.live != null) {
      _scanLive();
      return;
    }
    setState(() => _step = 'scanning');
    void at(int ms, VoidCallback f) => _timers.add(
      Timer(Duration(milliseconds: ms), () {
        if (mounted) setState(f);
      }),
    );
    at(700, () {
      _phase = 1;
      _status = 'Locking onto Satellites (14 NavIC/GPS signals)...';
      _distance = 235;
    });
    at(1500, () {
      _phase = 2;
      _status = 'Acquiring High-Precision Coordinates (Accuracy: ±2.1m)...';
      _distance = 158;
    });
    at(2300, () {
      _phase = 3;
      _status = 'Measuring Geofence Radius to Event Ground Zero...';
      _distance = 98;
    });
    at(3100, () {
      _phase = 4;
      _status = 'Geofence Verified! You are 72m inside the 300m Zone.';
      _distance = 72;
    });
    at(3900, () {
      _step = 'confirmed';
      widget.onConfirmed(null);
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return switch (_step) {
      'precision' => _precisionStep(),
      'scanning' => _scanningStep(),
      _ => _confirmedStep(),
    };
  }

  Widget _chip(String a, String b) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFFCD34D)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$a '),
          TextSpan(
            text: b,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFFB45309),
            ),
          ),
        ],
      ),
      style: _t(10.5, color: const Color(0xFF78350F)),
    ),
  );

  Widget _option(
    String key,
    String title,
    String text, {
    bool recommended = false,
  }) {
    final sel = _precision == key;
    return GestureDetector(
      onTap: () => setState(() => _precision = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: sel ? const Color(0xFFFFFDF0) : Colors.white,
          border: Border.all(
            color: sel ? MqColors.yellow : const Color(0xFFE2E8F0),
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: sel ? [cssShadow(0, 2, 8, rgba(254, 200, 2, 0.2))] : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: sel
                      ? const Color(0xFFD97706)
                      : const Color(0xFFCBD5E1),
                  width: 2,
                ),
              ),
              child: sel
                  ? Center(
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD97706),
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: _t(12.5, weight: FontWeight.w700),
                        ),
                      ),
                      if (recommended)
                        const StatusPill(
                          'Recommended',
                          tone: 'amber',
                          fontSize: 9.5,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(text, style: _t(11, color: _slate, height: 1.35)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _precisionStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AssignedModalHead(
          icon: 'Navigation',
          iconBg: Color(0xFFFEF3C7),
          iconColor: Color(0xFFD97706),
          title: 'Location Precision & Perfection',
          sub: 'High-Accuracy GPS Geofence Check',
          iconSize: 20,
          boxSize: 38,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'TARGET GEOFENCE ZONE',
                              style: _t(
                                10.5,
                                weight: FontWeight.w700,
                                color: const Color(0xFFD97706),
                                ls: 0.5,
                              ),
                            ),
                          ),
                          const StatusPill(
                            '● Active Event',
                            tone: 'green',
                            fontSize: 10,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.eventName,
                        style: _t(14, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Lucide(
                            'MapPin',
                            size: 13,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _event == null
                                  ? 'Chembarambakkam Lake Bund, Chennai'
                                  : '${_event!['fullLocation']}',
                              style: _t(11.5, color: const Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _chip('Allowed Radius:', '$_radius meters'),
                          _chip('Perimeter:', 'Strict Geofence'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Select Location Accuracy Level:',
                  style: _t(
                    12.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 8),
                _option(
                  'high',
                  'High-Precision Ground GPS',
                  'Combines Multi-Band GPS, GLONASS & Wi-Fi for sub-3 meter accuracy. Required for real-time radius matching.',
                  recommended: true,
                ),
                const SizedBox(height: 8),
                _option(
                  'standard',
                  'Standard Cellular Location',
                  'Cell tower triangulation only (~50m - 100m accuracy). May require re-scanning if outside radius.',
                ),
                Container(
                  margin: const EdgeInsets.only(top: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      for (final t in [
                        if (widget.live != null) ...[
                          'Your location is used once, to check you are at the event',
                          'Stand outdoors for the best accuracy',
                        ] else ...[
                          'Hardware GPS Sensor Active',
                          'Digital Compass & Gyroscope Calibrated',
                        ],
                        'Event Radius Threshold Configured (${_radius}m)',
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              const Lucide(
                                'Check',
                                size: 13,
                                strokeWidth: 3,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  t,
                                  style: _t(
                                    11,
                                    weight: FontWeight.w600,
                                    color: const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: FormError(_error!),
          ),
        AssignedModalFoot(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          background: Colors.white,
          children: [
            ModalBtn(
              label: 'Cancel',
              radius: 10,
              fontSize: 12,
              onTap: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ModalBtn(
                label: 'Fetch & Scan Location Radius',
                primary: true,
                radius: 10,
                leading: 'Radio',
                trailing: 'ArrowRight',
                onTap: _startScan,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _scanningStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RotationTransition(
                            turns: _loop,
                            child: const Lucide(
                              'Radio',
                              size: 12,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Live Satellite Scan',
                            style: _t(
                              10,
                              weight: FontWeight.w800,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Measuring Geofence Radius',
                      style: _t(16, weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Precision', style: _t(9.5, color: _slate)),
                    Text(
                      widget.live == null ? '±2.1 m' : _accuracy,
                      style: _t(
                        12,
                        weight: FontWeight.w700,
                        color: const Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedBuilder(
            animation: _loop,
            builder: (_, _) => _radar(_loop.value),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF060D1A),
              border: Border.all(color: const Color(0xFF1E293B)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$_distance',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: MqColors.yellow,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'meters',
                      style: _t(
                        13,
                        weight: FontWeight.w700,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 1, bottom: 10),
                  child: Text(
                    'Current Distance to Event Location',
                    style: _t(10.5, color: _slate),
                  ),
                ),
                Container(
                  height: 8,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Stack(
                    children: [
                      AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 300),
                        widthFactor:
                            math.max(
                              15,
                              (_radius - _distance) / _radius * 100,
                            ) /
                            100,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), MqColors.yellow],
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: -1,
                        child: Text(
                          '${_radius}m Limit',
                          style: _t(
                            7,
                            weight: FontWeight.w800,
                            color: const Color(0xFF94A3B8),
                            ls: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(15, 23, 42, 0.75),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _loop,
                        builder: (_, _) => Opacity(
                          opacity: (_loop.value * 2400 % 1600) < 800
                              ? 1 - (_loop.value * 2400 % 800) / 800 * 0.7
                              : 0.3 + (_loop.value * 2400 % 800) / 800 * 0.7,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF38BDF8),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xFF38BDF8),
                                  blurRadius: 3,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _status,
                          textAlign: TextAlign.center,
                          style: _t(
                            11.5,
                            weight: FontWeight.w600,
                            color: const Color(0xFF38BDF8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.only(top: 10),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFF1E293B))),
                  ),
                  child: Row(
                    children: [
                      for (final (l, v, c) in [
                        if (widget.live == null)
                          ('Satellites', '14 Locked', const Color(0xFFF8FAFC))
                        else
                          ('GPS Accuracy', _accuracy, const Color(0xFFF8FAFC)),
                        (
                          'Allowed Radius',
                          '$_radius m',
                          const Color(0xFFF8FAFC),
                        ),
                        (
                          'Current Radius',
                          '$_distance m ${_phase >= 3 ? '(PASS)' : ''}',
                          _phase >= 3
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B),
                        ),
                      ])
                        Expanded(
                          child: Column(
                            children: [
                              Text(l, style: _t(9.5, color: _slate)),
                              const SizedBox(height: 2),
                              Text(
                                v,
                                textAlign: TextAlign.center,
                                style: _t(
                                  11.5,
                                  weight: FontWeight.w700,
                                  color: c,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _radar(double t) {
    Widget ripple(double delay) {
      final p = ((t - delay) % 1 + 1) % 1;
      final d = 20 + 200 * Curves.easeOut.transform(p);
      return Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Color.fromRGBO(14, 165, 233, 0.8 * (0.9 * (1 - p))),
            width: 1.5,
          ),
        ),
      );
    }

    Widget label(String s) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(15, 23, 42, 0.8),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        s,
        style: _t(
          7.5,
          weight: FontWeight.w800,
          color: const Color(0xFFFEF08A),
          ls: 0.5,
        ),
      ),
    );

    final blip = (t * 2400 % 1200) / 1200;
    return Container(
      width: 240,
      height: 240,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF0B1E38), Color(0xFF030712)],
        ),
        border: Border.all(color: const Color(0xFF0284C7), width: 2),
        boxShadow: [cssShadow(0, 0, 25, rgba(2, 132, 199, 0.4))],
      ),
      child: ClipOval(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 1,
              color: const Color.fromRGBO(56, 189, 248, 0.35),
            ),
            Container(
              width: 1,
              color: const Color.fromRGBO(56, 189, 248, 0.35),
            ),
            CustomPaint(
              size: const Size(200, 200),
              painter: _DashedCircle(
                color: const Color.fromRGBO(254, 200, 2, 0.85),
              ),
            ),
            Positioned(top: 20 + 4, child: label('${_radius}M PERIMETER')),
            Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color.fromRGBO(56, 189, 248, 0.35),
                ),
              ),
            ),
            Container(
              width: 65,
              height: 65,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color.fromRGBO(56, 189, 248, 0.45),
                ),
              ),
            ),
            // conic sweep (2.2s per turn)
            Transform.rotate(
              angle: (t * 2400 / 2200) * 2 * math.pi,
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    startAngle: -math.pi / 2,
                    endAngle: 3 * math.pi / 2,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Color.fromRGBO(254, 200, 2, 0.04),
                      Color.fromRGBO(254, 200, 2, 0.42),
                    ],
                    stops: [0, 0.75, 0.833, 1],
                  ),
                ),
              ),
            ),
            ripple(0),
            ripple(1 / 3),
            ripple(2 / 3),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: MqColors.yellow,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [
                      BoxShadow(color: MqColors.yellow, blurRadius: 5),
                      BoxShadow(color: Color(0xFFF59E0B), blurRadius: 10),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                label('Event Center'),
              ],
            ),
            if (_phase >= 1)
              Positioned(
                top: 240 * 0.36,
                right: 240 * 0.36,
                child: AnimatedScale(
                  scale: _phase >= 3 ? 1 : 0.8,
                  duration: const Duration(milliseconds: 300),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: blip < 0.5
                                ? 0.9 + blip
                                : 1.4 + (blip - 0.5) * 0.4,
                            child: Opacity(
                              opacity: blip < 0.5
                                  ? 0.8 - blip * 1.2
                                  : 0.2 - (blip - 0.5) * 0.4,
                              child: Container(
                                width: 17,
                                height: 17,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF10B981),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0xFF10B981),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(16, 185, 129, 0.95),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [cssShadow(0, 2, 4, rgba(0, 0, 0, 0.3))],
                        ),
                        child: Text(
                          widget.live == null ? 'You · 72m' : 'You',
                          style: _t(
                            8,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _confirmedStep() {
    Widget item(String l, String v, {Color color = _ink}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.toUpperCase(),
          style: _t(9.5, weight: FontWeight.w600, color: _slate),
        ),
        const SizedBox(height: 2),
        Text(
          v,
          style: _t(11.5, weight: FontWeight.w700, color: color),
        ),
      ],
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16).copyWith(top: 20, bottom: 20),
      child: Column(
        children: [
          SizedBox(
            height: 130,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipOval(
                  child: Image.asset(
                    a('illustrations/success-checkmark.png'),
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    semanticLabel: 'Attendance confirmed',
                  ),
                ),
                const Positioned(
                  bottom: 10,
                  child: Text('🎉 🛡️', style: TextStyle(fontSize: 22)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Attendance Marked Successfully!',
              textAlign: TextAlign.center,
              style: _t(20, weight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text:
                        'You have been verified within the event perimeter for ',
                  ),
                  TextSpan(
                    text: widget.eventName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              textAlign: TextAlign.center,
              style: _t(12, color: const Color(0xFF475569), height: 1.45),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.only(bottom: 10),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Lucide(
                        'ShieldCheck',
                        size: 16,
                        color: Color(0xFF059669),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'GPS Geofence Verified & Confirmed',
                          style: _t(
                            12,
                            weight: FontWeight.w700,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                      ),
                      const StatusPill(
                        '● Confirmed',
                        tone: 'green',
                        fontSize: 10,
                      ),
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: item(
                        'Volunteer',
                        widget.live == null
                            ? 'Sanjai R (MT4507)'
                            : '${MockData.I.student['name']} (${MockData.I.student['maatramId']})',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: item(
                        'Verified Distance',
                        '${widget.live == null ? 72 : _distance} meters (Within ${_radius}m)',
                        color: const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: item(
                        'GPS Precision',
                        widget.live == null
                            ? 'High (±2.1m Accuracy)'
                            : _at == null
                            ? 'Verified at check-in'
                            : '$_accuracy accuracy',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: item(
                        'Check-In Time',
                        widget.live == null ? 'Today · 9:15 AM' : _markedAt,
                      ),
                    ),
                  ],
                ),
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Lucide(
                        'Clock3',
                        size: 14,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.live == null
                              ? '3 Volunteering Contribution Hours Recorded in Roster'
                              : 'Upload your proof next. Your hours are credited once it is approved.',
                          style: _t(
                            11,
                            weight: FontWeight.w700,
                            color: const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: MqColors.yellow,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [cssShadow(0, 3, 10, rgba(254, 200, 2, 0.4))],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).pop(true),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Lucide(
                          'Check',
                          size: 18,
                          strokeWidth: 2.8,
                          color: _ink,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Great! View in Action Centre',
                          style: _t(14, weight: FontWeight.w800),
                        ),
                      ],
                    ),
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

class _DashedCircle extends CustomPainter {
  _DashedCircle({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = size.width / 2 - 0.75;
    final c = size.center(Offset.zero);
    const seg = 0.06;
    for (double a = 0; a < 2 * math.pi; a += seg * 2) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a, seg, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCircle old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Shared review-modal pieces
// ---------------------------------------------------------------------------

Widget _sectionHead(String icon, String title) => Padding(
  padding: const EdgeInsets.only(bottom: 9),
  child: Row(
    children: [
      Lucide(icon, size: 15, color: _ink),
      const SizedBox(width: 8),
      Expanded(
        child: Text(title, style: _t(13, weight: FontWeight.w800)),
      ),
    ],
  ),
);

/// `.ma-proof-timeline` step. [state] = complete | rejected | review | pending.
Widget timelineStep({
  required String state,
  required String title,
  required String time,
  required InlineSpan body,
  String? number,
}) {
  final (bg, marker) = switch (state) {
    'rejected' => (
      const Color(0xFFEF4444),
      const Lucide('X', size: 11, strokeWidth: 3.5, color: Colors.white)
          as Widget,
    ),
    'review' => (
      const Color(0xFF2563EB),
      const Lucide('Hourglass', size: 11, strokeWidth: 2.5, color: Colors.white)
          as Widget,
    ),
    'pending' => (
      const Color(0xFF94A3B8),
      Text(
            number ?? '',
            style: _t(10, weight: FontWeight.w700, color: Colors.white),
          )
          as Widget,
    ),
    _ => (
      const Color(0xFF10B981),
      const Lucide('Check', size: 11, strokeWidth: 3, color: Colors.white)
          as Widget,
    ),
  };
  final titleColor = switch (state) {
    'rejected' => const Color(0xFFDC2626),
    'review' => const Color(0xFF1D4ED8),
    'pending' => _slate,
    _ => _ink,
  };
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: _t(12, weight: FontWeight.w700, color: titleColor),
                  ),
                ),
                Text(
                  time,
                  style: _t(
                    10.5,
                    weight: state == 'review'
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: state == 'review' ? const Color(0xFF2563EB) : _slate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text.rich(
              body,
              style: _t(
                11,
                color: state == 'pending'
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF475569),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
      Positioned(
        left: -15,
        top: 2,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Center(child: marker),
        ),
      ),
    ],
  );
}

Widget timeline(List<Widget> steps) => Container(
  margin: const EdgeInsets.only(left: 10),
  padding: const EdgeInsets.only(left: 6),
  decoration: const BoxDecoration(
    border: Border(left: BorderSide(color: Color(0xFFE2E8F0), width: 2)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        steps[i],
      ],
    ],
  ),
);

// ---------------------------------------------------------------------------
// Rejected proof modal
// ---------------------------------------------------------------------------

/// Returns `true` when "Resubmit Proof" was tapped.
Future<bool?> showRejectedProofModal(BuildContext context) =>
    showAssignedModal<bool>(
      context,
      label: 'Proof Submission Review',
      builder: (ctx) => const _RejectedProof(),
    );

class _RejectedProof extends StatelessWidget {
  const _RejectedProof();

  @override
  Widget build(BuildContext context) {
    Widget photo(
      String path,
      String flag,
      String coords,
      String title,
      String meta,
    ) => Expanded(
      child: GestureDetector(
        onTap: () => showPhotoLightbox(context, path),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.04))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 105,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: _ink,
                      child: Image.asset(
                        path,
                        fit: BoxFit.cover,
                        semanticLabel: title,
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(220, 38, 38, 0.9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          flag,
                          style: _t(
                            8.5,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 4,
                      left: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(15, 23, 42, 0.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            const Lucide(
                              'MapPin',
                              size: 9,
                              color: Color(0xFFF8FAFC),
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                coords,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _t(
                                  8,
                                  weight: FontWeight.w600,
                                  color: const Color(0xFFF8FAFC),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _t(11.5, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(meta, style: _t(10, color: _slate)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AssignedModalHead(
          icon: 'Camera',
          iconBg: Color(0xFFFEF2F2),
          iconColor: Color(0xFFDC2626),
          title: 'Proof Submission Review',
          sub: 'Palm Seeds Plantation · Ref #PRF-8924',
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    border: Border.all(color: const Color(0xFFFECACA)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Lucide(
                        'XCircle',
                        size: 15,
                        strokeWidth: 2.6,
                        color: Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Rejected by Admin Operations',
                          style: _t(
                            12,
                            weight: FontWeight.w800,
                            color: const Color(0xFFDC2626),
                          ),
                        ),
                      ),
                      Text(
                        'Today · 11:30 AM',
                        style: _t(
                          11,
                          weight: FontWeight.w600,
                          color: const Color(0xFF991B1B),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Lucide(
                            'AlertTriangle',
                            size: 17,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Reason for Rejection:',
                            style: _t(
                              13,
                              weight: FontWeight.w800,
                              color: const Color(0xFF92400E),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '"Photograph is blurred and does not clearly show active plantation work or volunteer badge. GPS coordinates were also slightly outside the permitted lake bund planting perimeter. Please retake clear, well-lit photos with face and saplings clearly visible."',
                        style: _t(
                          12,
                          color: const Color(0xFF78350F),
                          height: 1.45,
                          italic: true,
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(254, 243, 199, 0.65),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            for (final f in const [
                              'Photograph is blurred & low resolution',
                              'Volunteer face / Maatram badge not recognizable',
                              'GPS coordinates (+42m) outside lake bund boundary',
                            ])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2.5,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '✕',
                                      style: _t(
                                        11,
                                        weight: FontWeight.w900,
                                        color: const Color(0xFFDC2626),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        f,
                                        style: _t(
                                          11,
                                          weight: FontWeight.w700,
                                          color: const Color(0xFFB45309),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.only(top: 7),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFFDE68A)),
                          ),
                        ),
                        child: Text.rich(
                          const TextSpan(
                            children: [
                              TextSpan(text: 'Reviewed by: '),
                              TextSpan(
                                text: 'Karthikeyan M (Operations Lead)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          style: _t(11, color: const Color(0xFF92400E)),
                        ),
                      ),
                    ],
                  ),
                ),
                _sectionHead('Image', 'Attached Proof Images (2 Photos)'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    photo(
                      a('additional/planting-clean.jpg'),
                      'Flagged: Blurry',
                      '13.0827° N, 80.2707° E',
                      'Photo 1: Sapling Bed 04',
                      'Taken Today, 09:42 AM · 2.4 MB',
                    ),
                    const SizedBox(width: 10),
                    photo(
                      a('additional/palm-team.jpg'),
                      'Flagged: Out of bounds',
                      '13.0831° N, 80.2714° E',
                      'Photo 2: Lake Bund Work Area',
                      'Taken Today, 09:44 AM · 3.1 MB',
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _sectionHead('Clock3', 'Verification Timeline'),
                timeline([
                  timelineStep(
                    state: 'complete',
                    title: 'Proof Uploaded & Submitted',
                    time: '09:45 AM',
                    body: const TextSpan(
                      text:
                          '2 geotagged photos uploaded with GPS telemetry by Sanjai R.',
                    ),
                  ),
                  timelineStep(
                    state: 'complete',
                    title: 'Admin Verification Underway',
                    time: '10:15 AM',
                    body: const TextSpan(
                      text:
                          'Assigned to Admin Operations team for perimeter & quality inspection.',
                    ),
                  ),
                  timelineStep(
                    state: 'rejected',
                    title: 'Rejected by Admin',
                    time: '11:30 AM',
                    body: const TextSpan(
                      text:
                          'Verification declined by Admin Operations. Reason logged with resubmission request.',
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
        AssignedModalFoot(
          children: [
            Expanded(
              child: ModalBtn(
                label: 'Close',
                onTap: () => Navigator.of(context).pop(false),
              ),
            ),
            Expanded(
              flex: 2,
              child: ModalBtn(
                label: 'Resubmit Proof',
                primary: true,
                leading: 'Camera',
                trailing: 'ArrowRight',
                onTap: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Funding request review modal
// ---------------------------------------------------------------------------

/// Returns `true` when "New Fund Request" was tapped.
Future<bool?> showFundingReviewModal(BuildContext context) =>
    showAssignedModal<bool>(
      context,
      label: 'Funding Request Details',
      builder: (ctx) => const _FundingReview(),
    );

class _FundingReview extends StatelessWidget {
  const _FundingReview();

  @override
  Widget build(BuildContext context) {
    const bill = 'assets/public/additional/bus-ticket-receipt.png';
    void openBill() => showPhotoLightbox(
      context,
      bill,
      caption: 'Official Bus Ticket & Receipt · ₹250 (MTC Chennai)',
      dark: true,
    );
    Widget meta(String l, String v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.toUpperCase(),
          style: _t(10, weight: FontWeight.w600, color: _slate, ls: 0.3),
        ),
        const SizedBox(height: 2),
        Text(v, style: _t(12, weight: FontWeight.w700)),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AssignedModalHead(
          icon: 'Wallet',
          iconBg: Color(0xFFEFF6FF),
          iconColor: Color(0xFF2563EB),
          title: 'Funding Request Details',
          sub: 'Palm Seeds Plantation · Ref #FND-2026-0842',
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Lucide(
                        'Hourglass',
                        size: 15,
                        color: Color(0xFF1D4ED8),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Under Review by Admin Operations',
                          style: _t(
                            12.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF1D4ED8),
                          ),
                        ),
                      ),
                      Text(
                        '1d ago',
                        style: _t(
                          11,
                          weight: FontWeight.w600,
                          color: const Color(0xFF3B82F6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'REQUESTED REIMBURSEMENT',
                                  style: _t(
                                    10.5,
                                    weight: FontWeight.w700,
                                    color: _slate,
                                    ls: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '₹ 250',
                                  style: _t(
                                    24,
                                    weight: FontWeight.w800,
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              border: Border.all(
                                color: const Color(0xFFFDE68A),
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Travel Allowance',
                              style: _t(
                                11.5,
                                weight: FontWeight.w700,
                                color: const Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      CustomPaint(
                        foregroundPainter: _DashBorder(
                          color: const Color(0xFFCBD5E1),
                          radius: 8,
                        ),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 0),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text.rich(
                            const TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Expense Purpose: ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      'Travelled to the event location (Chennai) for Palm Seeds Plantation.',
                                ),
                              ],
                            ),
                            style: _t(
                              12,
                              color: const Color(0xFF334155),
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.only(top: 6),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: meta('Expense Category', 'Travel'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: meta(
                                    'Payment Mode',
                                    'UPI (GPay / PhonePe)',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: meta('UPI ID', 'sanjai-1806@okaxis'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: meta(
                                    'Claimant Volunteer',
                                    'Sanjai R (MT4507)',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _sectionHead('FileText', 'Attached Bill / Proof (1 Document)'),
                Semantics(
                  button: true,
                  label: 'View attached bill',
                  child: GestureDetector(
                    onTap: openBill,
                    child: Container(
                      margin: const EdgeInsets.only(top: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: const Color(0xFFE2E8F0),
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 240,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  color: const Color(0xFF5B0C11),
                                  child: Image.asset(
                                    bill,
                                    fit: BoxFit.cover,
                                    alignment: const Alignment(0, -0.04),
                                    semanticLabel:
                                        'Attached Bus Travel Ticket Bill',
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color.fromRGBO(
                                        15,
                                        23,
                                        42,
                                        0.85,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color.fromRGBO(
                                          255,
                                          255,
                                          255,
                                          0.15,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Lucide(
                                          'Eye',
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Tap to view bill',
                                          style: _t(
                                            11,
                                            weight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: const BoxDecoration(
                              color: Color(0xFFF8FAFC),
                              border: Border(
                                top: BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Center(
                                    child: Lucide(
                                      'FileText',
                                      size: 16,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Bus_Ticket.jpg',
                                        style: _t(12, weight: FontWeight.w700),
                                      ),
                                      Text(
                                        'TNSTC Express · Kuzhithurai Depot · Rs. 61 · 44 KB',
                                        style: _t(10, color: _slate),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  'Verified Proof',
                                  style: _t(
                                    11,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF2563EB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                _sectionHead('Clock3', 'Request Status & Timeline'),
                timeline([
                  timelineStep(
                    state: 'complete',
                    title: 'Reimbursement Request Submitted',
                    time: 'Yesterday · 10:30 AM',
                    body: const TextSpan(
                      text:
                          'Claim for ₹250 submitted with travel bill (Bus_Ticket.jpg) and UPI ID.',
                    ),
                  ),
                  timelineStep(
                    state: 'review',
                    title: 'Under Review by Finance Desk',
                    time: 'In Progress',
                    body: const TextSpan(
                      text:
                          'Accounts team is verifying the travel receipt and attendance log. Expected turnaround: 24h.',
                    ),
                  ),
                  timelineStep(
                    state: 'pending',
                    number: '3',
                    title: 'Disbursement & Credit',
                    time: 'Upcoming',
                    body: const TextSpan(
                      children: [
                        TextSpan(
                          text:
                              'Upon approval, ₹250 will be credited directly to ',
                        ),
                        TextSpan(
                          text: 'sanjai-1806@okaxis',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: ' via UPI.'),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
        AssignedModalFoot(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          background: Colors.white,
          children: [
            ModalBtn(
              label: 'Close',
              height: 36,
              radius: 8,
              fontSize: 12,
              onTap: () => Navigator.of(context).pop(false),
            ),
            const Spacer(),
            ModalBtn(
              label: 'New Fund Request',
              height: 36,
              radius: 8,
              fontSize: 12,
              primary: true,
              leading: 'Plus',
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ],
    );
  }
}

class _DashBorder extends CustomPainter {
  _DashBorder({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          Radius.circular(radius),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashBorder old) => false;
}

// ---------------------------------------------------------------------------
// Thank-you note & certificate
// ---------------------------------------------------------------------------

Future<void> showThankNoteModal(BuildContext context) =>
    showAssignedModal<void>(
      context,
      label: 'Thank You Note & Certificate',
      builder: (ctx) => const _ThankNote(),
    );

class _ThankNote extends StatefulWidget {
  const _ThankNote();

  @override
  State<_ThankNote> createState() => _ThankNoteState();
}

class _ThankNoteState extends State<_ThankNote> {
  static const _cert = 'assets/public/impact/maatram-thank-you-certificate.png';
  bool _notice = false;
  String? _error;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _share() async {
    // The React app shares `${origin}/assets/impact/...`; a native app has no
    // web origin, so it uses the React code's own non-browser fallback URL.
    final certUrl = Uri.encodeComponent(
      'https://maatramfoundation.org/certificates/sample',
    );
    final ok = await launchUrl(
      Uri.parse('https://www.linkedin.com/sharing/share-offsite/?url=$certUrl'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      setState(() => _error = 'Could not open LinkedIn on this device.');
    }
  }

  Future<void> _download() async {
    try {
      final bytes = (await rootBundle.load(_cert)).buffer.asUint8List();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save certificate',
        fileName: 'Maatram_Volunteer_Certificate_Sanjai_R.png',
        bytes: bytes,
        mimeType: 'image/png',
      );
      if (saved == null) return; // user cancelled the save dialog
      if (!mounted) return;
      setState(() {
        _notice = true;
        _error = null;
      });
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted) setState(() => _notice = false);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not save the certificate: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width <= 360;
    Widget btn(
      String icon,
      String label,
      Color bg,
      Color fg,
      FontWeight w,
      Color glow,
      VoidCallback onTap,
    ) => Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [cssShadow(0, 3, 10, glow)],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Lucide(icon, size: 18, color: fg),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    style: _t(12.5, weight: w, color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final buttons = [
      btn(
        'Linkedin',
        'Share to LinkedIn',
        const Color(0xFF0A66C2),
        Colors.white,
        FontWeight.w700,
        rgba(10, 102, 194, 0.3),
        _share,
      ),
      btn(
        'Download',
        'Download Certificate',
        MqColors.yellow,
        _ink,
        FontWeight.w800,
        rgba(254, 200, 2, 0.35),
        _download,
      ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AssignedModalHead(
          icon: 'Award',
          iconBg: Color(0xFFFEF3C7),
          iconColor: Color(0xFFD97706),
          title: 'Thank You Note & Certificate',
          sub: 'Palm Seeds Plantation · Ref #CERT-2026-0914',
          iconSize: 22,
          boxSize: 38,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    border: Border.all(
                      color: const Color(0xFFA7F3D0),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Lucide(
                            'Check',
                            size: 13,
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Official Certificate Received & Verified',
                              style: _t(
                                12,
                                weight: FontWeight.w800,
                                color: const Color(0xFF065F46),
                              ),
                            ),
                            Text(
                              'Dispatched by Aravind K (Admin Operations)',
                              style: _t(10, color: const Color(0xFF047857)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          'Received',
                          style: _t(
                            10,
                            weight: FontWeight.w700,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [cssShadow(0, 4, 18, rgba(217, 119, 6, 0.12))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFFFAF8F2),
                          border: Border(
                            bottom: BorderSide(color: Color(0xFFFDE68A)),
                          ),
                        ),
                        child: Image.asset(
                          _cert,
                          fit: BoxFit.fitWidth,
                          semanticLabel:
                              'Official Maatram Appreciation Certificate',
                        ),
                      ),
                      Container(
                        color: const Color(0xFFFFFBEB),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Certificate of Appreciation',
                                    style: _t(12, weight: FontWeight.w700),
                                  ),
                                  Text.rich(
                                    const TextSpan(
                                      children: [
                                        TextSpan(text: 'Recipient: '),
                                        TextSpan(
                                          text: 'Sanjai R',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                        TextSpan(
                                          text:
                                              ' (MT4507) · Palm Seeds Plantation',
                                        ),
                                      ],
                                    ),
                                    style: _t(
                                      10.5,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(9999),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Lucide(
                                    'Sparkles',
                                    size: 11,
                                    color: Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Verified Credential',
                                    style: _t(
                                      11,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFAFA),
                    border: Border.all(
                      color: const Color(0xFFE5E7EB),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Lucide(
                            'Sparkles',
                            size: 14,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Personalized Note from Leadership',
                            style: _t(
                              12,
                              weight: FontWeight.w700,
                              color: const Color(0xFF1F2937),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        const TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '“Dear Sanjai R, On behalf of the entire Maatram Foundation team, we express our heartfelt gratitude for your dedicated volunteering at ',
                            ),
                            TextSpan(
                              text: 'Palm Seeds Plantation',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                              text:
                                  '. Your proactive service, teamwork, and positive energy made a real impact on our green environmental drive. You truly embody the spirit of giving back!”',
                            ),
                          ],
                        ),
                        style: _t(
                          11.5,
                          color: const Color(0xFF374151),
                          height: 1.5,
                          italic: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.only(top: 8),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFE5E7EB)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _sign(
                                'Sujith Kumar',
                                'Founder & Managing Trustee',
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 22,
                              color: const Color(0xFFE5E7EB),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _sign(
                                'Aravind K',
                                'Lead Operations & Coordinator',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_notice)
                  Enter(
                    dy: 6,
                    ms: 200,
                    curve: Curves.ease,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF065F46),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Lucide(
                            'Check',
                            size: 14,
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Certificate downloaded successfully! (Maatram_Volunteer_Certificate_Sanjai_R.png)',
                              style: _t(
                                11.5,
                                weight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _error!,
                      style: _t(
                        11.5,
                        weight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ),
                if (narrow)
                  Column(
                    children: [
                      buttons[0],
                      const SizedBox(height: 10),
                      buttons[1],
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(child: buttons[0]),
                      const SizedBox(width: 10),
                      Expanded(child: buttons[1]),
                    ],
                  ),
              ],
            ),
          ),
        ),
        AssignedModalFoot(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          background: Colors.white,
          children: [
            ModalBtn(
              label: 'Close',
              height: 36,
              radius: 8,
              fontSize: 12,
              onTap: () => Navigator.of(context).pop(),
            ),
            const Spacer(),
            Text(
              'Stored in your Impact Profile & Portfolio',
              style: _t(11, weight: FontWeight.w500, color: _slate),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sign(String name, String role) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name,
        style: _t(11, weight: FontWeight.w700, color: const Color(0xFF111827)),
      ),
      Text(role, style: _t(9.5, color: const Color(0xFF6B7280))),
    ],
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/live.dart';
import '../../core/assets.dart';
import '../../core/theme/tokens.dart';
import '../icons/lucide.dart';
import 'chat_media_capture.dart' show formatLiveTime;
import '../../core/platform/local_media.dart';
import '../widgets/motion.dart';

/// Port of `geotag-proof-flow.tsx`: geotag proof submission, live geotag
/// camera with GPS stamp, event feedback and issue-report modals.

const _g900 = Color(0xFF111827);
const _g600 = Color(0xFF4B5563);
const _g500 = Color(0xFF6B7280);

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _g900,
  double? height,
  String? family,
  double? ls,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
).copyWith(fontFamily: family, letterSpacing: ls);

class GeotaggedPhoto {
  const GeotaggedPhoto({
    required this.id,
    required this.path,
    required this.timestamp,
    required this.locationName,
    required this.coords,
    required this.lat,
    required this.lng,
    this.accuracy = 0,
    this.takenAt,
  });
  final String id, path, timestamp, locationName, coords;
  final double lat, lng, accuracy;
  final DateTime? takenAt;
}

class DeviceLocation {
  const DeviceLocation({
    required this.lat,
    required this.lng,
    required this.accuracy,
    required this.address,
    required this.locationName,
  });
  final double lat, lng, accuracy;
  final String address, locationName;

  static const fallback = DeviceLocation(
    lat: 13.0489,
    lng: 80.252,
    accuracy: 5.0,
    address: 'Semmozhi Poonga, Cathedral Rd, Chennai, Tamil Nadu 600086',
    locationName: 'Semmozhi Poonga, Chennai',
  );

  DeviceLocation copyWith({double? lat, double? lng, double? accuracy}) =>
      DeviceLocation(
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        accuracy: accuracy ?? this.accuracy,
        address: address,
        locationName: locationName,
      );

  String get coordsText => '${_num(lat)}° N, ${_num(lng)}° E';
}

/// JS `Number(x.toFixed(n))` then string conversion (drops trailing zeros).
String _num(double v) {
  final s = v.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

double _fixed(double v, int d) => double.parse(v.toStringAsFixed(d));

/// Gets the device position (requesting permission) and reverse-geocodes it
/// with OpenStreetMap Nominatim, exactly like the React flow. Returns null
/// when location is unavailable (the caller keeps its current value).
Future<DeviceLocation?> fetchDeviceLocation({
  Duration timeout = const Duration(seconds: 8),
}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: timeout,
      ),
    );
    final lat = _fixed(pos.latitude, 5);
    final lng = _fixed(pos.longitude, 5);
    final acc = _fixed(pos.accuracy == 0 ? 5 : pos.accuracy, 1);
    var address = '${_num(lat)}° N, ${_num(lng)}° E';
    var name = 'Current Location';
    try {
      // Only coordinates are sent. Browsers set their own User-Agent; on
      // phones Nominatim's policy asks for an identifying one.
      final res = await http
          .get(
            Uri.parse(
              'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&zoom=18&addressdetails=1',
            ),
            headers: {
              'Accept-Language': 'en',
              if (!kIsWeb) 'User-Agent': 'MaatramVolunteerQuest/1.0 (Flutter)',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if (data['display_name'] is String) {
          address = data['display_name'] as String;
          final a = (data['address'] as Map?) ?? const {};
          name =
              (a['suburb'] ??
                      a['neighbourhood'] ??
                      a['road'] ??
                      a['city'] ??
                      a['town'] ??
                      a['village'] ??
                      'Current Location')
                  as String;
        }
      }
    } catch (e) {
      // Reverse geocoding is best-effort; keep the coordinate label.
      debugPrint('Reverse geocoding failed: $e');
    }
    return DeviceLocation(
      lat: lat,
      lng: lng,
      accuracy: acc,
      address: address,
      locationName: name,
    );
  } catch (e) {
    debugPrint('Location unavailable: $e');
    return null;
  }
}

void _text(
  ui.Canvas c,
  String s,
  double x,
  double baseline,
  double size,
  Color color, {
  bool bold = false,
  bool mono = false,
  double maxW = 4000,
}) {
  final pb =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            fontFamily: mono ? 'monospace' : null,
            maxLines: 1,
            ellipsis: '...',
          ),
        )
        ..pushStyle(ui.TextStyle(color: color))
        ..addText(s);
  final p = pb.build()..layout(ui.ParagraphConstraints(width: maxW));
  c.drawParagraph(p, Offset(x, baseline - p.alphabeticBaseline));
}

/// `drawGeotagStamp()`
void drawGeotagStamp(
  ui.Canvas c,
  double w,
  double h,
  String eventName,
  String address,
  String coordsText,
  String time,
) {
  final bannerH = math.max(140.0, (h * 0.22).roundToDouble());
  final y = h - bannerH;
  c.drawRect(
    Rect.fromLTWH(0, y, w, bannerH),
    Paint()..color = const Color.fromRGBO(12, 13, 16, 0.90),
  );
  c.drawRect(Rect.fromLTWH(0, y, w, 4), Paint()..color = MqColors.yellow);
  const mapW = 96.0;
  final mapH = bannerH - 32;
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(16, y + 16, mapW, mapH),
      const Radius.circular(8),
    ),
    Paint()..color = const Color(0xFFE2E8F0),
  );
  c.drawCircle(
    Offset(16 + mapW / 2, y + 16 + mapH / 2),
    mapH * 0.38,
    Paint()..color = const Color(0xFF86EFAC),
  );
  final road = Paint()
    ..color = const Color(0xFF94A3B8)
    ..strokeWidth = 4
    ..style = PaintingStyle.stroke;
  c.drawLine(
    Offset(16, y + 16 + mapH * 0.55),
    Offset(16 + mapW, y + 16 + mapH * 0.45),
    road,
  );
  c.drawLine(
    Offset(16 + mapW * 0.5, y + 16),
    Offset(16 + mapW * 0.5, y + 16 + mapH),
    road,
  );
  final pin = Offset(16 + mapW * 0.5, y + 16 + mapH * 0.5);
  c.drawCircle(
    pin,
    14,
    Paint()..color = const Color.fromRGBO(239, 68, 68, 0.25),
  );
  c.drawCircle(pin, 6, Paint()..color = const Color(0xFFEF4444));
  c.drawCircle(pin, 2, Paint()..color = Colors.white);
  const x = 16 + mapW + 16;
  final maxW = w - x - 20;
  _text(
    c,
    '★ MAATRAM FOUNDATION · GPS VERIFIED PROOF',
    x,
    y + 30,
    16,
    MqColors.yellow,
    bold: true,
    maxW: maxW,
  );
  _text(c, eventName, x, y + 54, 15, Colors.white, bold: true, maxW: maxW);
  _text(c, address, x, y + 76, 13, const Color(0xFFE5E7EB), maxW: maxW);
  _text(
    c,
    '📍 $coordsText',
    x,
    y + 98,
    13,
    const Color(0xFFFDE68A),
    bold: true,
    mono: true,
    maxW: maxW,
  );
  _text(c, '⏱ $time', x, y + 118, 12, const Color(0xFF93C5FD), maxW: maxW);
}

const _eventLine = 'Sangamam Community · Palm Seeds Plantation';

/// A proof for a real event: it needs a real position, and [submit] stores it
/// and returns the reference number.
class ProofTarget {
  const ProofTarget({
    required this.eventName,
    required this.place,
    required this.photosNeeded,
    required this.submit,
  });
  final String eventName, place;
  final int photosNeeded;
  final Future<String> Function(List<GeotaggedPhoto> photos) submit;
}

Future<String> _savePng(ui.Image img) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return savePngBytes(data!.buffer.asUint8List());
}

/// Draws [src] stretched to w×h (canvas `drawImage(img, 0, 0, w, h)`), stamps it, saves PNG.
Future<String> _stampAndSave(
  ui.Image? src,
  double w,
  double h, {
  bool mirror = false,
  required DeviceLocation loc,
  required String time,
  String eventLine = _eventLine,
  Gradient? fallback,
}) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w, h));
  if (src != null) {
    final dst = Rect.fromLTWH(0, 0, w, h);
    final srcRect = Rect.fromLTWH(
      0,
      0,
      src.width.toDouble(),
      src.height.toDouble(),
    );
    if (mirror) {
      c.save();
      c.translate(w, 0);
      c.scale(-1, 1);
    }
    c.drawImageRect(
      src,
      srcRect,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    if (mirror) c.restore();
  } else {
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader =
            (fallback ??
                    const LinearGradient(
                      colors: [Color(0xFF1E3A2F), Color(0xFF0D1F17)],
                    ))
                .createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }
  drawGeotagStamp(
    c,
    w,
    h,
    eventLine,
    loc.address,
    '${loc.coordsText} · ±${_num(loc.accuracy)}m',
    time,
  );
  return _savePng(await rec.endRecording().toImage(w.round(), h.round()));
}

Future<ui.Image> _decode(List<int> bytes) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
  return (await codec.getNextFrame()).image;
}

String _timeOnly(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

// ---------------------------------------------------------------------------
// 1. Geotag proof submission
// ---------------------------------------------------------------------------

/// Opens the proof flow. [onSubmitSuccess] fires with the photo count when the
/// user confirms submission.
Future<void> showGeotagProofModal(
  BuildContext context, {
  required ValueChanged<int> onSubmitSuccess,
  ProofTarget? target,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Upload Event Proof',
    barrierColor: const Color.fromRGBO(0, 0, 0, 0.6),
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: popTransition(),
    pageBuilder: (ctx, _, _) => BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
      child: _GeotagProof(onSubmitSuccess: onSubmitSuccess, target: target),
    ),
  );
}

class _GeotagProof extends StatefulWidget {
  const _GeotagProof({required this.onSubmitSuccess, this.target});
  final ValueChanged<int> onSubmitSuccess;
  final ProofTarget? target;

  @override
  State<_GeotagProof> createState() => _GeotagProofState();
}

class _GeotagProofState extends State<_GeotagProof> {
  final List<GeotaggedPhoto> _photos = [];
  DeviceLocation _loc = DeviceLocation.fallback;
  bool _located = false, _busy = false;
  String? _error;

  String get _line => widget.target?.eventName ?? _eventLine;

  @override
  void initState() {
    super.initState();
    fetchDeviceLocation().then((l) {
      if (l != null && mounted) {
        setState(() {
          _loc = l;
          _located = true;
        });
      }
    });
  }

  /// A real proof must never carry the sample position.
  Future<bool> _hasLocation() async {
    if (widget.target == null || _located) return true;
    final l = await fetchDeviceLocation();
    if (!mounted) return false;
    setState(() {
      if (l == null) {
        _error =
            'Your location could not be read. Turn on location and allow access for this app, then try again.';
      } else {
        _loc = l;
        _located = true;
        _error = null;
      }
    });
    return l != null;
  }

  Future<void> _openCamera() async {
    final photo = await Navigator.of(context).push<GeotaggedPhoto>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LiveGeotagCamera(target: widget.target),
      ),
    );
    if (photo != null && mounted) setState(() => _photos.add(photo));
  }

  Future<void> _upload() async {
    if (!await _hasLocation()) return;
    try {
      final files = await ImagePicker().pickMultiImage();
      for (var i = 0; i < files.length; i++) {
        final img = await _decode(await files[i].readAsBytes());
        final now = DateTime.now();
        final path = await _stampAndSave(
          img,
          800,
          600,
          loc: _loc,
          time: formatLiveTime(now),
          eventLine: _line,
        );
        if (!mounted) return;
        setState(
          () => _photos.add(
            GeotaggedPhoto(
              id: 'photo-${now.millisecondsSinceEpoch}-$i',
              path: path,
              timestamp: _timeOnly(now),
              locationName: _loc.locationName,
              coords: _loc.coordsText,
              lat: _loc.lat,
              lng: _loc.lng,
              accuracy: _loc.accuracy,
              takenAt: now,
            ),
          ),
        );
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => _error = 'Could not open the gallery: ${e.message ?? e.code}',
        );
      }
    }
  }

  Future<void> _confirm() async {
    final n = _photos.length;
    final ok = await showPopDialog<bool>(
      context: context,
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.65),
      builder: (_) => _WarningDialog(count: n, target: widget.target),
    );
    if (ok != true || !mounted) return;
    String? reference;
    if (widget.target case final target?) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        reference = await target.submit(_photos);
      } catch (e) {
        if (mounted) setState(() => _error = accountError(e));
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (!mounted) return;
    }
    widget.onSubmitSuccess(n);
    await showPopDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.65),
      builder: (_) => _CongratsDialog(
        count: n,
        reference: reference,
        eventName: widget.target?.eventName,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final n = _photos.length;
    final size = MediaQuery.sizeOf(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: size.height * 0.92,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [cssShadow(0, 25, 50, rgba(0, 0, 0, 0.35), -12)],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFDF5),
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFFEF3C7)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Semantics(
                          button: true,
                          label: 'Back',
                          child: InkResponse(
                            onTap: () => Navigator.of(context).pop(),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                color: Color(0xFFF1F3F5),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: Lucide(
                                  'ArrowLeft',
                                  size: 20,
                                  color: Color(0xFF1F2937),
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
                              Text(
                                'Upload Event Proof',
                                style: _t(
                                  16,
                                  weight: FontWeight.w700,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(_line, style: _t(11, color: _g500)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: n >= 1
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            '$n Photo${n != 1 ? 's' : ''}',
                            style: _t(
                              11,
                              weight: FontWeight.w700,
                              color: n >= 1
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _instructions(),
                          const SizedBox(height: 16),
                          if (n == 0) _emptyFrame() else _gallery(),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                _error!,
                                style: _t(
                                  12,
                                  weight: FontWeight.w600,
                                  color: const Color(0xFFDC2626),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Color(0xFFF3F4F6))),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _pillBtn(
                          icon: 'CheckCircle2',
                          label: _busy
                              ? 'Uploading…'
                              : 'Submit Proof ($n Photo${n != 1 ? 's' : ''})',
                          onTap: _busy || n < (widget.target?.photosNeeded ?? 1)
                              ? null
                              : _confirm,
                          size: 14,
                          padding: 13,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.target == null
                              ? 'Your proofs will be reviewed by coordinator Aravind K before impact hours are credited.'
                              : 'Add at least ${widget.target!.photosNeeded} photo(s). An admin reviews them before your hours are credited.',
                          textAlign: TextAlign.center,
                          style: _t(10.5, color: _g500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _instructions() {
    Widget li(String b, String rest) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: _t(11.5, color: _g600, height: 1.35)),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: b,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: rest),
                ],
              ),
              style: _t(11.5, color: _g600, height: 1.35),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        border: Border.all(color: const Color(0xFFFDE68A)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Lucide('Info', size: 20, color: Color(0xFFD97706)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Instruction by Admin',
                  style: _t(
                    13,
                    weight: FontWeight.w700,
                    color: const Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 6),
                li(
                  'Minimum 1 photo required',
                  ' (Recommended 2–5 photos for fast approval).',
                ),
                li(
                  'GPS Geotag required:',
                  ' Live camera automatically embeds verified coordinates, timestamp, mini map & Maatram seal.',
                ),
                li(
                  'Visible activity:',
                  ' Ensure your face, active plantation work, or volunteer badge is visible in clear daylight.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillBtn({
    required String icon,
    required String label,
    required VoidCallback? onTap,
    bool primary = true,
    double size = 13.5,
    double padding = 12,
  }) {
    final bg = primary ? MqColors.yellow : const Color(0xFFF1F3F5);
    final fg = primary ? Colors.black : const Color(0xFF1F2937);
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9999),
          border: primary ? null : Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: primary && onTap != null
              ? [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.4))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(9999),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 20,
                vertical: primary ? padding : 10,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide(icon, size: 18, color: fg),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      style: _t(
                        primary ? size : 12.5,
                        weight: primary ? FontWeight.w700 : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyFrame() {
    return CustomPaint(
      foregroundPainter: _Dashed(
        color: const Color(0xFFF59E0B),
        radius: 20,
        width: 2,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [cssShadow(0, 4, 14, rgba(245, 158, 11, 0.2))],
              ),
              child: const Center(
                child: Lucide(
                  'Camera',
                  size: 44,
                  strokeWidth: 1.8,
                  color: Color(0xFFD97706),
                ),
              ),
            ),
            Text(
              'Capture Geotagged Proof',
              style: _t(17, weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                'Take live photos during the event. Location, time & Maatram seal are stamped automatically.',
                textAlign: TextAlign.center,
                style: _t(12.5, color: _g500, height: 1.4),
              ),
            ),
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _pillBtn(
                    icon: 'Camera',
                    label: 'Open Geotag Camera',
                    onTap: _openCamera,
                  ),
                  const SizedBox(height: 10),
                  _pillBtn(
                    icon: 'UploadCloud',
                    label: 'Upload from Device',
                    onTap: _upload,
                    primary: false,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Lucide(
                    'ShieldCheck',
                    size: 14,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'GPS Location Active · ${_loc.locationName}',
                      style: _t(
                        11,
                        weight: FontWeight.w600,
                        color: const Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gallery() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Attached Proofs (${_photos.length})',
                    style: _t(14.5, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'All photos verified with live GPS watermark',
                    style: _t(11, color: _g500),
                  ),
                ],
              ),
            ),
            Material(
              color: const Color(0xFFFEF3C7),
              shape: const StadiumBorder(
                side: BorderSide(color: Color(0xFFFDE68A)),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _openCamera,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Lucide('Plus', size: 16, color: Color(0xFF92400E)),
                      const SizedBox(width: 6),
                      Text(
                        'Add More',
                        style: _t(
                          12,
                          weight: FontWeight.w700,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final cols = math.max(1, ((c.maxWidth + 12) / (130 + 12)).floor());
            final w = (c.maxWidth - 12 * (cols - 1)) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < _photos.length; i++)
                  SizedBox(width: w, child: _photoCard(i)),
                SizedBox(
                  width: w,
                  height: 154,
                  child: GestureDetector(
                    onTap: _openCamera,
                    child: CustomPaint(
                      foregroundPainter: _Dashed(
                        color: const Color(0xFFD1D5DB),
                        radius: 14,
                        width: 2,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Lucide('Camera', size: 24, color: _g500),
                            const SizedBox(height: 8),
                            Text(
                              'Take Another Photo',
                              textAlign: TextAlign.center,
                              style: _t(
                                11,
                                weight: FontWeight.w600,
                                color: _g500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _photoCard(int i) {
    final p = _photos[i];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE5E7EB)),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.05))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 110,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: _g900,
                  child: Image(
                    image: localImageProvider(p.path),
                    fit: BoxFit.cover,
                    semanticLabel: 'Proof ${i + 1}',
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color.fromRGBO(0, 0, 0, 0.75),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Lucide(
                          'MapPin',
                          size: 10,
                          color: Color(0xFF86EFAC),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Geotagged',
                          style: _t(
                            9,
                            weight: FontWeight.w700,
                            color: const Color(0xFF86EFAC),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Semantics(
                    button: true,
                    label: 'Remove photo',
                    child: GestureDetector(
                      onTap: () => setState(
                        () => _photos.removeWhere((x) => x.id == p.id),
                      ),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          color: Color.fromRGBO(239, 68, 68, 0.85),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Lucide(
                            'Trash2',
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Photo #${i + 1}',
                  style: _t(11.5, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${p.timestamp} · ${p.locationName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(9.5, color: _g500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dashed extends CustomPainter {
  _Dashed({required this.color, required this.radius, required this.width});
  final Color color;
  final double radius, width;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 6), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Dashed old) => false;
}

Widget _centerCard({required List<Widget> children}) => Dialog(
  backgroundColor: Colors.white,
  insetPadding: const EdgeInsets.all(16),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 400),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  ),
);

Widget _roundBtn(
  String label,
  VoidCallback onTap, {
  bool primary = true,
  double size = 13,
}) => Container(
  decoration: BoxDecoration(
    color: primary ? MqColors.yellow : const Color(0xFFF1F3F5),
    borderRadius: BorderRadius.circular(9999),
    boxShadow: primary ? [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.4))] : null,
  ),
  child: Material(
    type: MaterialType.transparency,
    child: InkWell(
      borderRadius: BorderRadius.circular(9999),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: _t(
              size,
              weight: primary ? FontWeight.w700 : FontWeight.w600,
              color: primary ? Colors.black : const Color(0xFF374151),
            ),
          ),
        ),
      ),
    ),
  ),
);

class _WarningDialog extends StatelessWidget {
  const _WarningDialog({required this.count, this.target});
  final int count;
  final ProofTarget? target;

  @override
  Widget build(BuildContext context) {
    Widget row(String icon, Color c, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Lucide(icon, size: 14, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: _t(
                12,
                weight: FontWeight.w600,
                color: const Color(0xFF1F2937),
              ),
            ),
          ),
        ],
      ),
    );
    return _centerCard(
      children: [
        Container(
          width: 64,
          height: 64,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: const BoxDecoration(
            color: Color(0xFFFEF3C7),
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Lucide('AlertTriangle', size: 36, color: Color(0xFFD97706)),
          ),
        ),
        Text(
          'Confirm Proof Submission',
          textAlign: TextAlign.center,
          style: _t(18, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Are you sure you want to submit '),
              TextSpan(
                text: '$count geotagged photo${count != 1 ? 's' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(
                text: target == null
                    ? ' for the Sangamam Event?'
                    : ' for ${target!.eventName}?',
              ),
            ],
          ),
          textAlign: TextAlign.center,
          style: _t(13, color: _g600, height: 1.45),
        ),
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.only(bottom: 20),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF5),
            border: Border.all(color: const Color(0xFFFEF3C7)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              row(
                'MapPin',
                const Color(0xFFD97706),
                target?.place ?? 'Semmozhi Poonga, Chennai (13.0489° N)',
              ),
              row(
                'ShieldCheck',
                const Color(0xFF16A34A),
                'Geotag & Maatram Seal Verified',
              ),
              row('Clock', const Color(0xFF2563EB), 'Target: 12 Hours Credit'),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              flex: 10,
              child: _roundBtn(
                'Review Photos',
                () => Navigator.of(context).pop(false),
                primary: false,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 14,
              child: _roundBtn(
                'Yes, Confirm & Submit',
                () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CongratsDialog extends StatelessWidget {
  _CongratsDialog({required this.count, String? reference, this.eventName})
    : _ref = reference ?? 'SG-PRF-${1000 + math.Random().nextInt(9000)}';
  final int count;
  final String _ref;
  final String? eventName;

  @override
  Widget build(BuildContext context) {
    Widget row(String l, Widget v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(l, style: _t(12, color: _g600)),
          const Spacer(),
          v,
        ],
      ),
    );
    return _centerCard(
      children: [
        Image.asset(
          a('illustrations/success-checkmark.png'),
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          semanticLabel: 'Success',
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 12),
          child: Text('✨ 🌟 🎉', style: TextStyle(fontSize: 20)),
        ),
        Text(
          'Congratulations! Proof Submitted 🎉',
          textAlign: TextAlign.center,
          style: _t(19, weight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Your '),
              TextSpan(
                text: '$count event proof photo${count != 1 ? 's' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const TextSpan(
                text: ' have been successfully submitted and are now ',
              ),
              const TextSpan(
                text: 'under review',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const TextSpan(text: ' by the community coordinator.'),
            ],
          ),
          textAlign: TextAlign.center,
          style: _t(13, color: _g600, height: 1.45),
        ),
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.only(bottom: 20),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              row(
                'Status:',
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    border: Border.all(color: const Color(0xFFDBEAFE)),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    '⏳ Under Review',
                    style: _t(
                      11,
                      weight: FontWeight.w700,
                      color: const Color(0xFF2563EB),
                    ),
                  ),
                ),
              ),
              row(
                'Event:',
                Text(
                  eventName ?? 'Palm Seeds Plantation',
                  style: _t(12, weight: FontWeight.w700),
                ),
              ),
              row(
                'Reference ID:',
                Text(_ref, style: _t(12, family: 'monospace')),
              ),
              row(
                'Hours to Credit:',
                Text(
                  eventName == null ? '12h 30m' : 'After approval',
                  style: _t(
                    12,
                    weight: FontWeight.w700,
                    color: const Color(0xFFD97706),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: _roundBtn(
            'Done / Back to Action Centre',
            () => Navigator.of(context).pop(),
            size: 14,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Live geotag camera
// ---------------------------------------------------------------------------

class LiveGeotagCamera extends StatefulWidget {
  const LiveGeotagCamera({super.key, this.target});
  final ProofTarget? target;

  @override
  State<LiveGeotagCamera> createState() => _LiveGeotagCameraState();
}

class _LiveGeotagCameraState extends State<LiveGeotagCamera>
    with SingleTickerProviderStateMixin {
  CameraController? _ctrl;
  bool _front = false;
  bool _active = false;
  String? _cameraError;
  late String _clock = formatLiveTime(DateTime.now());
  Timer? _clockTimer;
  bool _flash = false;
  bool _locating = false;
  bool _busy = false;
  DeviceLocation _coords = DeviceLocation.fallback;
  bool _located = false;
  StreamSubscription<Position>? _watch;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _clock = formatLiveTime(DateTime.now())),
    );
    _startCamera();
    _refreshLocation().then((_) => _startWatch());
  }

  Future<void> _startWatch() async {
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever ||
        !mounted) {
      return;
    }
    _watch =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
          ),
        ).listen((pos) {
          if (mounted) {
            setState(() {
              _coords = _coords.copyWith(
                lat: _fixed(pos.latitude, 5),
                lng: _fixed(pos.longitude, 5),
                accuracy: _fixed(pos.accuracy == 0 ? 5 : pos.accuracy, 1),
              );
            });
          }
        }, onError: (Object e) => debugPrint('Location watch error: $e'));
  }

  Future<void> _refreshLocation() async {
    setState(() => _locating = true);
    _spin.repeat();
    final l = await fetchDeviceLocation(timeout: const Duration(seconds: 10));
    if (!mounted) return;
    _spin.stop();
    setState(() {
      if (l != null) {
        _coords = l;
        _located = true;
      }
      _locating = false;
    });
  }

  Future<void> _startCamera() async {
    setState(() => _cameraError = null);
    final old = _ctrl;
    _ctrl = null;
    setState(() => _active = false);
    await old?.dispose();
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _cameraError = 'No camera found on this device');
        return;
      }
      final want = _front
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      final ctrl = CameraController(
        cams.firstWhere(
          (c) => c.lensDirection == want,
          orElse: () => cams.first,
        ),
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _ctrl = ctrl;
        _active = true;
      });
    } on CameraException catch (e) {
      debugPrint('Camera access denied or unavailable: ${e.code}');
      if (mounted) {
        setState(
          () => _cameraError =
              e.description ?? 'Camera access denied or unavailable',
        );
      }
    }
  }

  Future<void> _snap() async {
    if (_busy) return;
    if (widget.target != null) {
      // Real proofs need the real camera and the real position.
      if (!_active) {
        setState(() => _cameraError ??= 'The camera is not ready yet.');
        return;
      }
      if (!_located) {
        setState(
          () => _cameraError =
              'Waiting for your location. Turn on location and allow access.',
        );
        if (!_locating) await _refreshLocation();
        if (!mounted || !_located) return;
        setState(() => _cameraError = null);
      }
    }
    setState(() {
      _flash = true;
      _busy = true;
    });
    Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _flash = false);
    });
    try {
      ui.Image? img;
      double w = 800, h = 600;
      final ctrl = _ctrl;
      if (_active && ctrl != null && ctrl.value.isInitialized) {
        img = await _decode(await (await ctrl.takePicture()).readAsBytes());
        w = img.width.toDouble();
        h = img.height.toDouble();
      } else {
        // Same fallback frame the React camera draws when no stream is available.
        try {
          img = await _decode(
            (await rootBundle.load(
              'assets/public/admin/palm-seeds-event-image.png',
            )).buffer.asUint8List(),
          );
        } catch (e) {
          debugPrint('Fallback frame unavailable: $e');
        }
      }
      final path = await _stampAndSave(
        img,
        w,
        h,
        mirror: _front && _active,
        loc: _coords,
        time: _clock,
        eventLine: widget.target?.eventName ?? _eventLine,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        GeotaggedPhoto(
          id: 'snap-${DateTime.now().millisecondsSinceEpoch}',
          path: path,
          timestamp: _clock,
          locationName: _coords.locationName,
          coords: _coords.coordsText,
          lat: _coords.lat,
          lng: _coords.lng,
          accuracy: _coords.accuracy,
          takenAt: DateTime.now(),
        ),
      );
    } on CameraException catch (e) {
      if (mounted) {
        setState(
          () => _cameraError = e.description ?? 'Could not capture the photo',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _watch?.cancel();
    _ctrl?.dispose();
    _spin.dispose();
    super.dispose();
  }

  Widget _glassRound(
    String icon,
    String label,
    VoidCallback onTap, {
    bool bordered = false,
  }) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color.fromRGBO(255, 255, 255, 0.2),
          shape: BoxShape.circle,
          border: bordered
              ? Border.all(color: const Color.fromRGBO(255, 255, 255, 0.3))
              : null,
        ),
        child: Center(
          child: Lucide(icon, size: icon == 'X' ? 22 : 20, color: Colors.white),
        ),
      ),
    ),
  );

  static const _mapSvg =
      '<svg viewBox="0 0 80 80" xmlns="http://www.w3.org/2000/svg"><rect width="80" height="80" fill="#E2E8F0" rx="8"/>'
      '<path d="M10,20 Q40,5 70,30 T60,75 L15,70 Z" fill="#BBF7D0"/><path d="M0,45 L80,35" stroke="#94A3B8" stroke-width="4"/>'
      '<path d="M40,0 L35,80" stroke="#94A3B8" stroke-width="4"/><circle cx="40" cy="40" r="14" fill="#EF4444" fill-opacity="0.2"/>'
      '<circle cx="40" cy="40" r="6" fill="#EF4444"/><circle cx="40" cy="40" r="2" fill="#FFFFFF"/></svg>';

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    final pad = MediaQuery.paddingOf(context);
    Widget corner(Alignment a) => Align(
      alignment: a,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          border: Border(
            top: a.y < 0
                ? const BorderSide(
                    color: Color.fromRGBO(254, 200, 2, 0.85),
                    width: 3,
                  )
                : BorderSide.none,
            bottom: a.y > 0
                ? const BorderSide(
                    color: Color.fromRGBO(254, 200, 2, 0.85),
                    width: 3,
                  )
                : BorderSide.none,
            left: a.x < 0
                ? const BorderSide(
                    color: Color.fromRGBO(254, 200, 2, 0.85),
                    width: 3,
                  )
                : BorderSide.none,
            right: a.x > 0
                ? const BorderSide(
                    color: Color.fromRGBO(254, 200, 2, 0.85),
                    width: 3,
                  )
                : BorderSide.none,
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            color: const Color(0xFF0A0A0C),
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          color: const Color(0xFF111215),
                          child:
                              _active &&
                                  ctrl != null &&
                                  ctrl.value.isInitialized
                              ? ClipRect(
                                  child: FittedBox(
                                    fit: BoxFit.cover,
                                    child: SizedBox(
                                      width:
                                          ctrl.value.previewSize?.height ?? 1,
                                      height:
                                          ctrl.value.previewSize?.width ?? 1,
                                      child: CameraPreview(ctrl),
                                    ),
                                  ),
                                )
                              : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(
                                      'assets/public/admin/palm-seeds-event-image.png',
                                      fit: BoxFit.cover,
                                      semanticLabel: 'Event Live View',
                                    ),
                                    Align(
                                      alignment: const Alignment(0, -0.2),
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 24,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color.fromRGBO(
                                            17,
                                            18,
                                            21,
                                            0.92,
                                          ),
                                          border: Border.all(
                                            color: const Color.fromRGBO(
                                              254,
                                              200,
                                              2,
                                              0.4,
                                            ),
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Lucide(
                                              'Camera',
                                              size: 26,
                                              color: MqColors.yellow,
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              _cameraError != null
                                                  ? 'Camera notice: $_cameraError'
                                                  : 'Connecting live device camera…',
                                              textAlign: TextAlign.center,
                                              style: _t(
                                                11.5,
                                                color: const Color(0xFFE5E7EB),
                                                height: 1.35,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Material(
                                              color: MqColors.yellow,
                                              shape: const StadiumBorder(),
                                              child: InkWell(
                                                customBorder:
                                                    const StadiumBorder(),
                                                onTap: _startCamera,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 14,
                                                        vertical: 6,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Lucide(
                                                        'RotateCcw',
                                                        size: 14,
                                                        color: Colors.black,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        'Connect Camera',
                                                        style: _t(
                                                          11.5,
                                                          weight:
                                                              FontWeight.w700,
                                                          color: Colors.black,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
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
                      ),
                      // reticle
                      Center(
                        child: SizedBox(
                          width: 140,
                          height: 140,
                          child: Stack(
                            children: [
                              corner(Alignment.topLeft),
                              corner(Alignment.topRight),
                              corner(Alignment.bottomLeft),
                              corner(Alignment.bottomRight),
                              Center(
                                child: Text(
                                  '+',
                                  style: _t(
                                    20,
                                    color: const Color.fromRGBO(
                                      254,
                                      200,
                                      2,
                                      0.85,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // top bar
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            16 + pad.top,
                            16,
                            16,
                          ),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color.fromRGBO(0, 0, 0, 0.7),
                                Colors.transparent,
                              ],
                            ),
                          ),
                          child: Row(
                            children: [
                              _glassRound(
                                'X',
                                'Close camera',
                                () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color.fromRGBO(0, 0, 0, 0.6),
                                  border: Border.all(
                                    color: const Color.fromRGBO(
                                      255,
                                      255,
                                      255,
                                      0.15,
                                    ),
                                  ),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF22C55E),
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Color(0xFF22C55E),
                                            blurRadius: 4,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'GPS Live · ±${_num(_coords.accuracy)}m',
                                      style: _t(
                                        11,
                                        weight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Semantics(
                                      button: true,
                                      label: 'Refresh GPS Location',
                                      child: GestureDetector(
                                        onTap: _locating
                                            ? null
                                            : _refreshLocation,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 3,
                                          ),
                                          child: RotationTransition(
                                            turns: _spin,
                                            child: const Lucide(
                                              'RefreshCw',
                                              size: 13,
                                              color: MqColors.yellow,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              _glassRound(
                                'SwitchCamera',
                                'Flip Camera (Front/Rear)',
                                () {
                                  _front = !_front;
                                  _startCamera();
                                },
                                bordered: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      // live geotag banner
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: const BoxDecoration(
                            color: Color.fromRGBO(12, 13, 16, 0.88),
                            border: Border(
                              top: BorderSide(color: MqColors.yellow, width: 3),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                children: [
                                  SvgPicture.string(
                                    _mapSvg,
                                    width: 64,
                                    height: 64,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'MAP VIEW',
                                    style: _t(
                                      8,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFF94A3B8),
                                      ls: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 22,
                                          height: 22,
                                          padding: const EdgeInsets.all(1),
                                          decoration: const BoxDecoration(
                                            color: MqColors.yellow,
                                            shape: BoxShape.circle,
                                          ),
                                          child: ClipOval(
                                            child: Image.asset(
                                              a(
                                                'brand/maatram-foundation-logo.png',
                                              ),
                                              semanticLabel:
                                                  'Maatram Foundation',
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          'MAATRAM FOUNDATION',
                                          style: _t(
                                            11,
                                            weight: FontWeight.w700,
                                            color: MqColors.yellow,
                                            ls: 0.5,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'OFFICIAL EVENT GEOTAG',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: _t(
                                              8.5,
                                              weight: FontWeight.w600,
                                              color: const Color(0xFF93C5FD),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      widget.target?.eventName ?? _eventLine,
                                      style: _t(
                                        11.5,
                                        weight: FontWeight.w700,
                                        color: Colors.white,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _coords.address,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _t(
                                        9.5,
                                        color: const Color(0xFFE2E8F0),
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 2,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '📍 ${_coords.coordsText}',
                                          style: _t(
                                            9.5,
                                            color: const Color(0xFFFDE68A),
                                            family: 'monospace',
                                          ),
                                        ),
                                        Text(
                                          '⏱ $_clock',
                                          style: _t(
                                            9.5,
                                            color: const Color(0xFFFDE68A),
                                            family: 'monospace',
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color.fromRGBO(
                                              34,
                                              197,
                                              94,
                                              0.15,
                                            ),
                                            border: Border.all(
                                              color: const Color.fromRGBO(
                                                34,
                                                197,
                                                94,
                                                0.3,
                                              ),
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              9999,
                                            ),
                                          ),
                                          child: Text(
                                            '±${_num(_coords.accuracy)}m',
                                            style: _t(
                                              8.5,
                                              weight: FontWeight.w600,
                                              color: const Color(0xFF86EFAC),
                                            ),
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
                      ),
                      if (_flash) const Positioned.fill(child: CameraFlash()),
                    ],
                  ),
                ),
                Container(
                  color: Colors.black,
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + pad.bottom),
                  child: Column(
                    children: [
                      Text(
                        'Tap button below to capture with verified GPS watermark',
                        textAlign: TextAlign.center,
                        style: _t(11, color: const Color(0xFF9CA3AF)),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        button: true,
                        label: 'Capture geotagged photo',
                        child: PressScale(
                          scale: 0.92,
                          child: GestureDetector(
                            onTap: _snap,
                            child: Container(
                              width: 72,
                              height: 72,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 4,
                                ),
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: MqColors.yellow,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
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
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Feedback modal
// ---------------------------------------------------------------------------

Future<void> showFeedbackModal(
  BuildContext context, {
  required FutureOr<void> Function(int rating, List<String> tags, String text)
  onSubmit,
  String eventName = 'Palm Seeds Plantation',
}) => showPopDialog(
  context: context,
  barrierColor: const Color.fromRGBO(0, 0, 0, 0.6),
  builder: (_) => _FeedbackModal(onSubmit: onSubmit, eventName: eventName),
);

Widget _modalCard({required Widget header, required Widget body}) => Dialog(
  backgroundColor: Colors.white,
  insetPadding: const EdgeInsets.all(16),
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: Color(0xFFFFFDF5),
            border: Border(bottom: BorderSide(color: Color(0xFFFEF3C7))),
          ),
          child: header,
        ),
        Flexible(child: SingleChildScrollView(child: body)),
      ],
    ),
  ),
);

Widget _closeX(BuildContext context) => Semantics(
  button: true,
  label: 'Close',
  child: InkResponse(
    onTap: () => Navigator.of(context).pop(),
    child: const Padding(
      padding: EdgeInsets.all(4),
      child: Lucide('X', size: 20, color: _g500),
    ),
  ),
);

InputDecoration _areaDecoration(
  String hint, {
  double radius = 12,
  Color border = const Color(0xFFD1D5DB),
  double width = 1,
}) => InputDecoration(
  hintText: hint,
  hintStyle: _t(12.5, color: const Color(0xFF9CA3AF)),
  contentPadding: const EdgeInsets.all(10),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(radius),
    borderSide: BorderSide(color: border, width: width),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(radius),
    borderSide: BorderSide(color: MqColors.yellow, width: width),
  ),
);

class _FeedbackModal extends StatefulWidget {
  const _FeedbackModal({required this.onSubmit, required this.eventName});
  final FutureOr<void> Function(int rating, List<String> tags, String text)
  onSubmit;
  final String eventName;

  @override
  State<_FeedbackModal> createState() => _FeedbackModalState();
}

class _FeedbackModalState extends State<_FeedbackModal> {
  // Real feedback starts empty; the demo shows a filled-in example.
  int _rating = Live.on ? 0 : 5;
  final Set<String> _tags = Live.on
      ? {}
      : {'Great Organization', 'Helpful Mentors'};
  bool _busy = false;
  String? _error;
  final _comment = TextEditingController();
  bool _submitted = false;
  Timer? _timer;
  static const _available = [
    'Great Organization',
    'Helpful Mentors',
    'Loved the Activity',
    'Well Coordinated',
    'Inspiring Team',
    'Timely Guidance',
  ];

  Future<void> _send() async {
    if (_rating == 0) {
      setState(() => _error = 'Choose a star rating first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_rating, _tags.toList(), _comment.text.trim());
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = accountError(e);
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _submitted = true);
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _modalCard(
      header: Row(
        children: [
          Expanded(
            child: Text(
              'Submit Event Feedback',
              style: _t(16, weight: FontWeight.w700),
            ),
          ),
          _closeX(context),
        ],
      ),
      body: _submitted
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
              child: Column(
                children: [
                  const Lucide(
                    'CheckCircle2',
                    size: 48,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Thank You For Your Feedback! 🎉',
                    textAlign: TextAlign.center,
                    style: _t(17, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Your input helps us improve future volunteer community events.',
                    textAlign: TextAlign.center,
                    style: _t(13, color: _g600),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'How was your experience participating in the ',
                        ),
                        TextSpan(
                          text: widget.eventName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const TextSpan(text: ' event?'),
                      ],
                    ),
                    style: _t(13, color: _g600, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var s = 1; s <= 5; s++)
                          Semantics(
                            button: true,
                            label: '$s star',
                            child: InkResponse(
                              onTap: () => setState(() => _rating = s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                child: Lucide(
                                  'Star',
                                  size: 28,
                                  color: MqColors.yellow,
                                  fill: s <= _rating ? MqColors.yellow : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in _available)
                        GestureDetector(
                          onTap: () => setState(
                            () => _tags.contains(t)
                                ? _tags.remove(t)
                                : _tags.add(t),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _tags.contains(t)
                                  ? const Color(0xFFFEF3C7)
                                  : const Color(0xFFF3F4F6),
                              border: Border.all(
                                color: _tags.contains(t)
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFE5E7EB),
                              ),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_tags.contains(t)) ...[
                                  const Lucide(
                                    'Check',
                                    size: 12,
                                    color: Color(0xFF92400E),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  t,
                                  style: _t(
                                    11.5,
                                    weight: FontWeight.w600,
                                    color: _tags.contains(t)
                                        ? const Color(0xFF92400E)
                                        : const Color(0xFF374151),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Your Comments & Suggestions:',
                    style: _t(
                      12,
                      weight: FontWeight.w600,
                      color: const Color(0xFF374151),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _comment,
                    minLines: 3,
                    maxLines: 6,
                    style: _t(12.5),
                    decoration: _areaDecoration(
                      'Share any special moments, suggestions for the coordinator, or ideas for the next drive…',
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) ...[
                    _inlineError(_error!),
                    const SizedBox(height: 10),
                  ],
                  _roundIconBtn(
                    'Send',
                    _busy ? 'Sending…' : 'Submit Feedback',
                    _busy ? null : _send,
                  ),
                ],
              ),
            ),
    );
  }
}

Widget _inlineError(String text) => Text(
  text,
  textAlign: TextAlign.center,
  style: _t(12, weight: FontWeight.w600, color: const Color(0xFFDC2626)),
);

Widget _roundIconBtn(String icon, String label, VoidCallback? onTap) => Opacity(
  opacity: onTap == null ? 0.5 : 1,
  child: Container(
    decoration: BoxDecoration(
      color: MqColors.yellow,
      borderRadius: BorderRadius.circular(9999),
      boxShadow: onTap == null
          ? null
          : [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.4))],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(9999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Lucide(icon, size: 16, color: Colors.black),
              const SizedBox(width: 8),
              Text(
                label,
                style: _t(13.5, weight: FontWeight.w700, color: Colors.black),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

// ---------------------------------------------------------------------------
// 4. Report issue modal
// ---------------------------------------------------------------------------

class IssueReport {
  const IssueReport({
    required this.category,
    required this.description,
    required this.priority,
    required this.id,
  });
  final String category, description, priority, id;
}

Future<void> showReportIssueModal(
  BuildContext context, {
  required FutureOr<String?> Function(IssueReport report) onSubmit,
}) => showPopDialog(
  context: context,
  barrierColor: const Color.fromRGBO(0, 0, 0, 0.6),
  builder: (_) => _ReportIssue(onSubmit: onSubmit),
);

class _ReportIssue extends StatefulWidget {
  const _ReportIssue({required this.onSubmit});

  /// Returns the stored reference, or null in the demo.
  final FutureOr<String?> Function(IssueReport report) onSubmit;

  @override
  State<_ReportIssue> createState() => _ReportIssueState();
}

class _ReportIssueState extends State<_ReportIssue> {
  String _category = 'Tools & Equipment';
  String _priority = 'Normal';
  final _desc = TextEditingController();
  bool _submitted = false, _busy = false;
  String? _error;
  String _id = '';
  static const _cats = [
    ('Tools & Equipment', 'Tools & Equipment', '🛠️'),
    ('GPS / Location', 'GPS / Attendance', '📍'),
    ('Transportation', 'Transportation', '🚌'),
    ('First Aid & Health', 'First Aid & Health', '🩹'),
    ('Other Issue', 'Other Issue', '💬'),
  ];

  @override
  void initState() {
    super.initState();
    _desc.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_desc.text.trim().isEmpty || _busy) return;
    final id = 'SG-REP-${1000 + math.Random().nextInt(9000)}';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final stored = await widget.onSubmit(
        IssueReport(
          category: _category,
          description: _desc.text.trim(),
          priority: _priority,
          id: id,
        ),
      );
      if (!mounted) return;
      setState(() {
        _id = stored ?? id;
        _submitted = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        s,
        style: _t(12, weight: FontWeight.w700, color: const Color(0xFF374151)),
      ),
    );
    Widget prio(String key, String icon, String text) {
      final sel = _priority == key;
      final urgent = key == 'Urgent';
      final bg = sel
          ? (urgent ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7))
          : const Color(0xFFF9FAFB);
      final bd = sel
          ? (urgent ? const Color(0xFFEF4444) : const Color(0xFFF59E0B))
          : const Color(0xFFE5E7EB);
      final fg = sel
          ? (urgent ? const Color(0xFFB91C1C) : const Color(0xFF92400E))
          : _g600;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _priority = key),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              border: Border.all(color: bd, width: 1.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Lucide(icon, size: 15, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: _t(
                      12,
                      weight: sel ? FontWeight.w700 : FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget summary(String l, Widget v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(l, style: _t(12, color: _g500)),
          const SizedBox(width: 8),
          const Spacer(),
          Flexible(child: v),
        ],
      ),
    );

    return _modalCard(
      header: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Lucide(
                'AlertTriangle',
                size: 20,
                strokeWidth: 2.4,
                color: Color(0xFFD97706),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Submit an Issue Report',
                  style: _t(16, weight: FontWeight.w700, height: 1.2),
                ),
                const SizedBox(height: 2),
                Text(
                  'Alert lead coordinator & event admin',
                  style: _t(11, color: _g500),
                ),
              ],
            ),
          ),
          _closeX(context),
        ],
      ),
      body: _submitted
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: Lucide(
                      'CheckCircle2',
                      size: 48,
                      color: Color(0xFF16A34A),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Report Submitted Successfully 🎉',
                    textAlign: TextAlign.center,
                    style: _t(17, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Your issue report has been logged and assigned directly to the Event Coordinator for immediate review.',
                    textAlign: TextAlign.center,
                    style: _t(13, color: _g600),
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 14, bottom: 18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        summary(
                          'Reference ID:',
                          Text(_id, style: _t(12, family: 'monospace')),
                        ),
                        summary(
                          'Category:',
                          Text(
                            _category,
                            textAlign: TextAlign.right,
                            style: _t(12, weight: FontWeight.w700),
                          ),
                        ),
                        summary(
                          'Urgency:',
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _priority == 'Urgent'
                                  ? const Color(0xFFFEE2E2)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Text(
                              '$_priority Priority',
                              style: _t(
                                11,
                                weight: FontWeight.w700,
                                color: _priority == 'Urgent'
                                    ? const Color(0xFFB91C1C)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ),
                        summary(
                          'Status:',
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Text(
                              '⏳ Under Review · Coordinator Alerted',
                              textAlign: TextAlign.center,
                              style: _t(
                                11,
                                weight: FontWeight.w700,
                                color: const Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _roundIconBtn(
                    'Check',
                    'Done / Return to Action Centre',
                    () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label('Select Issue Category:'),
                  LayoutBuilder(
                    builder: (context, c) {
                      final w = (c.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (id, l, icon) in _cats)
                            GestureDetector(
                              onTap: () => setState(() => _category = id),
                              child: Container(
                                width: w,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: _category == id
                                      ? const Color(0xFFFFFDF5)
                                      : const Color(0xFFF9FAFB),
                                  border: Border.all(
                                    color: _category == id
                                        ? MqColors.yellow
                                        : const Color(0xFFE5E7EB),
                                    width: _category == id ? 2.5 : 1.5,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      icon,
                                      style: const TextStyle(fontSize: 17),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l,
                                        style: _t(
                                          11.5,
                                          weight: FontWeight.w700,
                                          color: const Color(0xFF1F2937),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  label('Urgency Level:'),
                  Row(
                    children: [
                      prio('Normal', 'Clock', 'Normal Priority'),
                      const SizedBox(width: 8),
                      prio(
                        'Urgent',
                        'AlertTriangle',
                        'Urgent / Immediate Help',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  label('Describe the Issue or Shortage:'),
                  TextField(
                    controller: _desc,
                    minLines: 3,
                    maxLines: 6,
                    style: _t(12.5),
                    decoration: _areaDecoration(
                      'Explain what happened or what assistance you need (e.g. Broken shovels at row 3, or cannot mark GPS attendance)...',
                      border: const Color(0xFFE5E7EB),
                      width: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_error != null) ...[
                    _inlineError(_error!),
                    const SizedBox(height: 10),
                  ],
                  _roundIconBtn(
                    'Send',
                    'Submit Report to Coordinator',
                    _busy || _desc.text.trim().isEmpty ? null : _submit,
                  ),
                ],
              ),
            ),
    );
  }
}

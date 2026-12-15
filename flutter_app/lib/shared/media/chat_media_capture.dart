import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../../core/theme/tokens.dart';
import '../icons/lucide.dart';
import '../../core/platform/local_media.dart';
import '../widgets/motion.dart';

/// Port of `chat-media-capture.tsx`: live device camera (with optional geotag
/// watermark), real-time voice recorder and playable voice-note bubble.

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `toLocaleString("en-IN", {day:2-digit, month:short, year, hour:2-digit, minute, second, hour12})`
String formatLiveTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${two(d.day)} ${_months[d.month - 1]} ${d.year}, ${two(h12)}:${two(d.minute)}:${two(d.second)} ${d.hour < 12 ? 'am' : 'pm'}';
}

class GeotagEventDetails {
  const GeotagEventDetails({
    required this.communityName,
    required this.eventName,
    required this.address,
    this.coordsText,
    this.lat,
    this.lng,
  });
  final String communityName, eventName, address;
  final String? coordsText;
  final double? lat, lng;
}

class CapturedPhoto {
  const CapturedPhoto(this.path, this.caption);
  final String path;
  final String caption;
}

/// Draws a single line of text on [canvas] (canvas `fillText` equivalent).
void _fillText(
  ui.Canvas canvas,
  String text,
  double x,
  double baselineY, {
  required double size,
  required Color color,
  bool bold = false,
  bool mono = false,
  double? maxWidth,
}) {
  final pb =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            fontFamily: mono ? 'monospace' : null,
            maxLines: 1,
            ellipsis: '…',
          ),
        )
        ..pushStyle(ui.TextStyle(color: color))
        ..addText(text);
  final p = pb.build()
    ..layout(ui.ParagraphConstraints(width: maxWidth ?? 4000));
  canvas.drawParagraph(p, Offset(x, baselineY - p.alphabeticBaseline));
}

/// Composites the captured frame with the Maatram watermark, mirroring the
/// canvas drawing in `handleSnap()`. Returns PNG bytes.
Future<Uint8List> composeWatermark({
  required ui.Image? frame,
  required bool mirror,
  required bool withGeotag,
  GeotagEventDetails? event,
  required String liveTime,
}) async {
  final w = (frame?.width ?? 800).toDouble();
  final h = (frame?.height ?? 600).toDouble();
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec, Rect.fromLTWH(0, 0, w, h));
  if (frame != null) {
    if (mirror) {
      c.save();
      c.translate(w, 0);
      c.scale(-1, 1);
      c.drawImage(frame, Offset.zero, Paint());
      c.restore();
    } else {
      c.drawImage(frame, Offset.zero, Paint());
    }
  } else {
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), const [
          Color(0xFF1F2937),
          Color(0xFF111827),
        ]),
    );
  }
  if (withGeotag && event != null) {
    final bannerH = math.max(130.0, (h * 0.22).roundToDouble());
    final y = h - bannerH;
    c.drawRect(
      Rect.fromLTWH(0, y, w, bannerH),
      Paint()..color = const Color.fromRGBO(10, 12, 16, 0.90),
    );
    c.drawRect(Rect.fromLTWH(0, y, w, 4), Paint()..color = MqColors.yellow);
    const mapW = 90.0;
    final mapH = bannerH - 28;
    c.drawRect(
      Rect.fromLTWH(14, y + 14, mapW, mapH),
      Paint()..color = const Color(0xFFE2E8F0),
    );
    final centre = Offset(14 + mapW / 2, y + 14 + mapH / 2);
    c.drawCircle(centre, mapH * 0.35, Paint()..color = const Color(0xFF86EFAC));
    c.drawCircle(centre, 5, Paint()..color = const Color(0xFFEF4444));
    const x = 14 + mapW + 16;
    final maxW = w - x - 8;
    _fillText(
      c,
      '★ MAATRAM FOUNDATION · OFFICIAL GEOTAG',
      x,
      y + 28,
      size: 15,
      color: MqColors.yellow,
      bold: true,
      maxWidth: maxW,
    );
    _fillText(
      c,
      '${event.communityName} · ${event.eventName}',
      x,
      y + 50,
      size: 14,
      color: Colors.white,
      bold: true,
      maxWidth: maxW,
    );
    _fillText(
      c,
      event.address,
      x,
      y + 70,
      size: 12,
      color: const Color(0xFFD1D5DB),
      maxWidth: maxW,
    );
    _fillText(
      c,
      event.coordsText ??
          '📍 ${event.lat ?? 13.0067}° N, ${event.lng ?? 80.0033}° E · ±4.2m',
      x,
      y + 90,
      size: 12,
      color: const Color(0xFFFDE68A),
      bold: true,
      mono: true,
      maxWidth: maxW,
    );
    _fillText(
      c,
      '🕒 $liveTime',
      x,
      y + 108,
      size: 11,
      color: const Color(0xFF93C5FD),
      maxWidth: maxW,
    );
  } else {
    c.drawRect(
      Rect.fromLTWH(0, h - 36, w, 36),
      Paint()..color = const Color.fromRGBO(0, 0, 0, 0.65),
    );
    _fillText(
      c,
      'MAATRAM COMMUNITY CAMERA',
      14,
      h - 14,
      size: 12,
      color: MqColors.yellow,
      bold: true,
    );
    _fillText(c, liveTime, w - 210, h - 14, size: 12, color: Colors.white);
  }
  final img = await rec.endRecording().toImage(w.round(), h.round());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Opens the full-screen live camera. Resolves with the saved photo + caption
/// when the user taps "Send Photo".
Future<CapturedPhoto?> showLiveCameraModal(
  BuildContext context, {
  String title = 'Device Camera',
  bool withGeotag = false,
  GeotagEventDetails? eventDetails,
}) {
  return Navigator.of(context).push<CapturedPhoto>(
    PageRouteBuilder(
      opaque: true,
      pageBuilder: (_, _, _) => LiveDeviceCamera(
        title: title,
        withGeotag: withGeotag,
        eventDetails: eventDetails,
      ),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
}

class LiveDeviceCamera extends StatefulWidget {
  const LiveDeviceCamera({
    super.key,
    required this.title,
    required this.withGeotag,
    this.eventDetails,
  });
  final String title;
  final bool withGeotag;
  final GeotagEventDetails? eventDetails;

  @override
  State<LiveDeviceCamera> createState() => _LiveDeviceCameraState();
}

class _LiveDeviceCameraState extends State<LiveDeviceCamera>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _front = false;
  bool _active = false;
  String? _error;
  bool _flash = false;
  bool _busy = false;
  String? _captured;
  final _caption = TextEditingController();
  late String _liveTime = formatLiveTime(DateTime.now());
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _liveTime = formatLiveTime(DateTime.now())),
    );
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _stop();
    } else if (state == AppLifecycleState.resumed && _captured == null) {
      _start();
    }
  }

  Future<void> _stop() async {
    final c = _controller;
    _controller = null;
    if (mounted) setState(() => _active = false);
    await c?.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    await _stop();
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _error = 'No camera found on this device');
        return;
      }
      final want = _front
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      final desc = cams.firstWhere(
        (c) => c.lensDirection == want,
        orElse: () => cams.first,
      );
      final ctrl = CameraController(
        desc,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _active = true;
      });
    } on CameraException catch (e) {
      debugPrint('Live camera unavailable: ${e.code} ${e.description}');
      if (mounted) {
        setState(
          () => _error = e.description ?? 'Camera access denied or unavailable',
        );
      }
    }
  }

  Future<void> _snap() async {
    if (_busy) return;
    setState(() {
      _flash = true;
      _busy = true;
    });
    Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _flash = false);
    });
    try {
      ui.Image? frame;
      final ctrl = _controller;
      if (_active && ctrl != null && ctrl.value.isInitialized) {
        final shot = await ctrl.takePicture();
        final codec = await ui.instantiateImageCodec(await shot.readAsBytes());
        frame = (await codec.getNextFrame()).image;
      }
      final png = await composeWatermark(
        frame: frame,
        mirror: _front,
        withGeotag: widget.withGeotag,
        event: widget.eventDetails,
        liveTime: _liveTime,
      );
      final path = await savePngBytes(png);
      if (mounted) setState(() => _captured = path);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _error = e.description ?? 'Could not capture the photo');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _controller?.dispose();
    _caption.dispose();
    super.dispose();
  }

  Widget _round(String icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color.fromRGBO(255, 255, 255, 0.2),
          shape: BoxShape.circle,
        ),
        child: Center(child: Lucide(icon, size: 20, color: Colors.white)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: _captured != null
                ? Image(
                    image: localImageProvider(_captured!),
                    fit: BoxFit.contain,
                  )
                : _active && ctrl != null && ctrl.value.isInitialized
                ? FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: ctrl.value.previewSize?.height ?? 1,
                      height: ctrl.value.previewSize?.width ?? 1,
                      child: CameraPreview(ctrl),
                    ),
                  )
                : Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      constraints: const BoxConstraints(maxWidth: 320),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromRGBO(17, 24, 39, 0.85),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Lucide(
                            'Camera',
                            size: 40,
                            color: MqColors.yellow,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Connecting Camera…',
                            style: mqText(
                              size: 14,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 12),
                            child: Text(
                              _error ??
                                  'Please allow camera access when prompted.',
                              textAlign: TextAlign.center,
                              style: mqText(
                                size: 12,
                                color: const Color(0xFF9CA3AF),
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: MqColors.yellow,
                              foregroundColor: const Color(0xFF111827),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _start,
                            child: Text(
                              'Retry Camera Connection',
                              style: mqText(
                                size: 12,
                                weight: FontWeight.w700,
                                color: const Color(0xFF111827),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          if (_captured == null && _active)
            Center(
              child: Text(
                '+',
                style: mqText(
                  size: 24,
                  color: const Color.fromRGBO(254, 200, 2, 0.6),
                ),
              ),
            ),
          // top bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(20, 16 + pad.top, 20, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.fromRGBO(0, 0, 0, 0.8), Colors.transparent],
                ),
              ),
              child: Row(
                children: [
                  _round(
                    'X',
                    'Close camera',
                    () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: mqText(
                            size: 13,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          _active ? '● LIVE STREAM' : 'CAMERA READY',
                          style: mqText(
                            size: 10,
                            weight: FontWeight.w600,
                            color: MqColors.yellow,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _round('SwitchCamera', 'Switch camera', () {
                    _front = !_front;
                    _start();
                  }),
                ],
              ),
            ),
          ),
          // bottom controls
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(24, 20, 24, 32 + pad.bottom),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color.fromRGBO(0, 0, 0, 0.9)],
                ),
              ),
              child: _captured != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller: _caption,
                          style: mqText(size: 13, color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Add a caption to this photo…',
                            hintStyle: mqText(
                              size: 13,
                              color: const Color.fromRGBO(255, 255, 255, 0.6),
                            ),
                            filled: true,
                            fillColor: const Color.fromRGBO(
                              255,
                              255,
                              255,
                              0.15,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color.fromRGBO(255, 255, 255, 0.3),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color.fromRGBO(255, 255, 255, 0.5),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _ctrlBtn(
                                'RotateCcw',
                                'Retake',
                                const Color.fromRGBO(255, 255, 255, 0.2),
                                Colors.white,
                                () {
                                  setState(() => _captured = null);
                                  if (!_active) _start();
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: _ctrlBtn(
                                'Send',
                                'Send Photo',
                                MqColors.yellow,
                                const Color(0xFF111827),
                                () => Navigator.of(
                                  context,
                                ).pop(CapturedPhoto(_captured!, _caption.text)),
                                bold: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Center(
                      child: Semantics(
                        button: true,
                        label: 'Capture photo',
                        child: PressScale(
                          scale: 0.92,
                          child: GestureDetector(
                            onTap: _snap,
                            child: Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: MqColors.yellow,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 5,
                                ),
                                boxShadow: [
                                  cssShadow(0, 0, 20, rgba(254, 200, 2, 0.6)),
                                ],
                              ),
                              child: Center(
                                child: Container(
                                  width: 52,
                                  height: 52,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          if (_flash) const Positioned.fill(child: CameraFlash()),
        ],
      ),
    );
  }

  Widget _ctrlBtn(
    String icon,
    String label,
    Color bg,
    Color fg,
    VoidCallback onTap, {
    bool bold = false,
  }) => Material(
    color: bg,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Lucide(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: mqText(
                size: 13,
                weight: bold ? FontWeight.w800 : FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Voice recorder (`useRealtimeVoiceRecorder`)
// ---------------------------------------------------------------------------

class VoiceResult {
  const VoiceResult({
    this.audioPath,
    required this.durationStr,
    required this.totalSeconds,
  });
  final String? audioPath;
  final String durationStr;
  final int totalSeconds;
}

class VoiceRecorder extends ChangeNotifier {
  final AudioRecorder _rec = AudioRecorder();
  bool isRecording = false;
  int seconds = 0;
  bool? hasPermission;
  bool _real = false;
  Timer? _timer;

  Future<void> startRecording() async {
    seconds = 0;
    try {
      if (await _rec.hasPermission()) {
        hasPermission = true;
        // Phones record AAC; browsers without AAC fall back to Opus.
        final aac = await _rec.isEncoderSupported(AudioEncoder.aacLc);
        await _rec.start(
          RecordConfig(encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus),
          path: await tempMediaPath('m4a'),
        );
        _real = true;
      } else {
        // Same behaviour as the React hook: microphone denied → simulated recorder.
        debugPrint('Microphone access denied, using simulated recorder');
        hasPermission = false;
        _real = false;
      }
    } catch (e) {
      debugPrint('Microphone unavailable, using simulated recorder: $e');
      hasPermission = false;
      _real = false;
    }
    isRecording = true;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      seconds++;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<VoiceResult> stopRecording() async {
    _timer?.cancel();
    final total = seconds;
    final durationStr =
        '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
    String? path;
    if (_real) path = await _rec.stop();
    isRecording = false;
    seconds = 0;
    notifyListeners();
    if (_real && path != null) {
      return VoiceResult(
        audioPath: path,
        durationStr: durationStr == '0:00' ? '0:03' : durationStr,
        totalSeconds: total,
      );
    }
    return VoiceResult(
      durationStr: durationStr == '0:00' ? '0:04' : durationStr,
      totalSeconds: total == 0 ? 4 : total,
    );
  }

  Future<void> cancelRecording() async {
    _timer?.cancel();
    if (_real) await _rec.cancel();
    isRecording = false;
    seconds = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    super.dispose();
  }
}

/// Voice-note bubble (`PlayableVoiceMessage`).
class PlayableVoiceMessage extends StatefulWidget {
  const PlayableVoiceMessage({
    super.key,
    this.audioPath,
    this.duration = '0:08',
    this.remote = false,
  });

  /// A recording on this device, or a link when [remote].
  final String? audioPath;
  final bool remote;
  final String duration;

  @override
  State<PlayableVoiceMessage> createState() => _PlayableVoiceMessageState();
}

class _PlayableVoiceMessageState extends State<PlayableVoiceMessage> {
  AudioPlayer? _player;
  bool _playing = false;
  Timer? _mock;
  StreamSubscription<void>? _done;

  Future<void> _toggle() async {
    if (widget.remote && widget.audioPath == null) return; // still loading
    if (widget.audioPath == null) {
      // No recording available (simulated recorder) → visual playback only, as in React.
      setState(() => _playing = !_playing);
      _mock?.cancel();
      _mock = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _playing = false);
      });
      return;
    }
    final p = _player ??= AudioPlayer();
    _done ??= p.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    if (_playing) {
      await p.pause();
      setState(() => _playing = false);
    } else {
      setState(() => _playing = true);
      try {
        await p.play(
          widget.remote
              ? UrlSource(widget.audioPath!)
              : localAudioSource(widget.audioPath!),
        );
      } catch (e) {
        debugPrint('Voice note playback failed: $e');
        if (mounted) setState(() => _playing = false);
      }
    }
  }

  @override
  void dispose() {
    _mock?.cancel();
    _done?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const bars = [14, 22, 10, 18, 24, 12, 20, 16, 8, 22, 14, 18];
    return Container(
      constraints: const BoxConstraints(minWidth: 190),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: _playing ? 'Pause voice message' : 'Play voice message',
            child: GestureDetector(
              onTap: _toggle,
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: MqColors.yellow,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.only(left: _playing ? 0 : 2),
                    child: Lucide(
                      _playing ? 'Pause' : 'Play',
                      size: 18,
                      color: const Color(0xFF111827),
                      fill: const Color(0xFF111827),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 24,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < bars.length; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 3,
                    height: _playing
                        ? math.max(6, (bars[i] * ((i % 3) + 1)) % 24).toDouble()
                        : bars[i].toDouble(),
                    decoration: BoxDecoration(
                      color: _playing
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF9CA3AF),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            widget.duration,
            style: mqText(
              size: 11,
              weight: FontWeight.w700,
              color: const Color(0xFF4B5563),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart';
import '../../core/platform/qr_reader.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/maatram_id.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';
import '../registration/reg_widgets.dart';
import 'welcome_screen.dart';

/// Student login, step 1: scan the QR code on the Maatram ID card with the
/// camera, from a photo, or type the ID. The camera keeps looking until a code
/// belongs to a student.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  MobileScannerController? _camera;
  bool _flash = false, _typing = false, _busy = false;
  String? _detected, _error;
  final _id = TextEditingController();
  final _picture = GlobalKey();

  /// What the camera is being asked about, and what came of the last code.
  String? _checking, _note;
  DateTime _noteUntil = DateTime(0), _retryAt = DateTime(0);

  /// Codes that belong to nobody, with the reason, so they are looked up once.
  final _refused = <String, String>{};
  final _looking = Stopwatch();
  Timer? _tick;

  late final AnimationController _line = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void initState() {
    super.initState();
    prepareQrReader();
  }

  void _startCamera() {
    if (_camera != null || _busy) return;
    _refused.clear();
    _looking
      ..reset()
      ..start();
    // Keeps the hints over the picture up to date.
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      setState(() {
        if (DateTime.now().isAfter(_noteUntil)) _note = null;
      });
    });
    setState(() {
      _error = _note = null;
      _camera = MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
        // The same code is reported again and again while it is in view, so a
        // look-up that failed (no connection, say) is simply tried again.
        detectionTimeoutMs: 150,
      );
    });
    // On a small window the button is far below the picture.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final picture = _picture.currentContext;
      if (picture != null && picture.mounted) {
        Scrollable.ensureVisible(
          picture,
          alignment: 0.5,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _stopCamera() {
    final camera = _camera;
    if (camera == null) return;
    _camera = null;
    _checking = null;
    _flash = false;
    _tick?.cancel();
    // Dispose after the preview has left the tree.
    WidgetsBinding.instance.addPostFrameCallback((_) => camera.dispose());
  }

  /// After the camera could not be started.
  Future<void> _retryCamera() async {
    setState(_stopCamera);
    await WidgetsBinding.instance.endOfFrame; // the old one is closed by then
    if (mounted) _startCamera();
  }

  /// Called many times a second while a QR code is in view.
  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy || _camera == null) return;
    final now = DateTime.now();
    final texts = [
      for (final code in capture.barcodes)
        if (code.rawValue?.trim() case final t? when t.isNotEmpty) t,
    ];
    final text = texts.where((t) => !_refused.containsKey(t)).firstOrNull;
    if (text == null) {
      if (texts.isNotEmpty) _say(_refused[texts.first]!);
      return;
    }
    if (now.isBefore(_retryAt)) return;
    setState(() {
      _busy = true;
      _note = null;
      _checking = _short(text);
    });
    final problem = await _open(text, live: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _checking = null;
    });
    if (problem != null) {
      _say(problem);
      _looking.reset();
    }
  }

  void _say(String note) => setState(() {
    _note = note;
    _noteUntil = DateTime.now().add(const Duration(seconds: 4));
  });

  static String _short(String text) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ');
    return line.length > 48 ? '${line.substring(0, 48)}…' : line;
  }

  /// Finds the student [text] belongs to and opens the next step. Returns the
  /// reason if that isn't possible.
  Future<String?> _open(String text, {bool live = false}) async {
    final StudentLogin s;
    try {
      s = await AuthStore.I.findByCode(text);
    } catch (e) {
      _retryAt = DateTime.now().add(const Duration(seconds: 3));
      return accountError(e);
    }
    // The camera was stopped, or the page closed, in the meantime.
    if (!mounted || (live && _camera == null)) return null;
    if (!s.found) {
      return _refused[text] = s.status == 'not_found'
          ? '“${_short(text)}” is not in the Maatram records.'
          : s.message;
    }
    AuthStore.I.scanned = s;
    setState(() {
      _detected = s.maatramId;
      _stopCamera();
    });
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return null;
    navTo(context, loginStep('/verification', s.maatramId!));
    setState(() => _detected = null);
    return null;
  }

  /// For a photo or a typed ID: checks it and shows any problem below.
  Future<void> _submit(Future<String?> Function() read, String missing) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? problem;
    try {
      final text = await read();
      problem = text == null ? missing : await _open(text);
    } on FormatException catch (e) {
      problem = e.message;
    } catch (e) {
      debugPrint('Photo not read: $e');
      problem = 'That photo could not be opened. Try a JPG or PNG.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    final XFile? photo;
    try {
      photo = await ImagePicker().pickImage(source: ImageSource.gallery);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open your photos: $e');
      return;
    }
    if (photo == null || !mounted) return;
    await _submit(
      () => readQrFromPhoto(photo!),
      'No QR code could be read in that photo. Try a closer, sharper one.',
    );
  }

  Future<void> _toggleFlash() async {
    final camera = _camera;
    if (camera == null) {
      setState(
        () => _error = 'Start the camera first, then turn on the flash.',
      );
      return;
    }
    try {
      await camera.toggleTorch();
      if (mounted) {
        setState(() => _flash = camera.value.torchState == TorchState.on);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = "This camera doesn't have a flash.");
      }
    }
  }

  void _submitId() => _submit(
    () async => maatramIdsIn(_id.text).likely.isEmpty ? null : _id.text,
    'Enter the ID as printed on your card, for example MQ-2026-00001.',
  );

  @override
  void dispose() {
    _tick?.cancel();
    _camera?.dispose();
    _line.dispose();
    _id.dispose();
    super.dispose();
  }

  /// What the camera is doing, or what to change when nothing is found.
  String get _status {
    if (_checking != null) return 'Found “$_checking”. Checking…';
    if (_note != null) return _note!;
    if (qrReaderFailed) {
      return "The QR reader couldn't be loaded. Check your internet connection, or type your ID below.";
    }
    if (qrTooBlurry) {
      return "A QR code is in view, but it's blurry. Hold it still, a little closer or further away.";
    }
    const tips = [
      'Hold the QR code about 20 cm from the camera.',
      'Keep it flat and still, in good light.',
      'Still looking. You can also scan a photo of the card, or type your ID.',
    ];
    final s = _looking.elapsed.inSeconds;
    return s < 8 ? 'Looking for a QR code…' : tips[(s - 8) ~/ 5 % tips.length];
  }

  /// Sits on the camera picture, so it is seen however small the window is.
  Widget _statusBar(MobileScannerController camera) => ValueListenableBuilder(
    valueListenable: camera,
    builder: (context, value, _) {
      // Starting up, or stopped by an error that the picture itself explains.
      if (!value.isRunning) return const SizedBox.shrink();
      final warn = _checking == null && _note != null;
      return Center(
        child: Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: warn ? const Color(0xFFFFF4C4) : const Color(0xE6111827),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (warn)
                  const Lucide('AlertCircle', size: 16, color: MqColors.error)
                else
                  const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: MqColors.yellow,
                    ),
                  ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    _status,
                    style: mqText(
                      size: 12,
                      height: 1.35,
                      weight: FontWeight.w600,
                      color: warn ? MqColors.text : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _cameraView(MobileScannerController camera) => AspectRatio(
    aspectRatio: 1,
    child: MobileScanner(
      controller: camera,
      onDetect: _onDetect,
      placeholderBuilder: (_) => const ColoredBox(
        color: Color(0xFF111827),
        child: Center(child: CircularProgressIndicator(color: MqColors.yellow)),
      ),
      errorBuilder: (_, e) => ColoredBox(
        color: const Color(0xFF111827),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              e.errorCode != MobileScannerErrorCode.permissionDenied
                  ? 'The camera could not be started. Close other apps that use it, such as a video call, then try again. You can also scan a photo or type your ID.'
                  : kIsWeb
                  ? 'Camera access is off. Allow it with the camera icon in the address bar, then try again. You can also scan a photo or type your ID.'
                  : 'Camera access is off. Allow it in your phone settings, then try again. You can also scan a photo or type your ID.',
              textAlign: TextAlign.center,
              style: mqText(size: 13, height: 1.5, color: Colors.white),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Refreshed by the timer that runs with the camera.
    final failed = _camera?.value.error != null;
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.waves,
      overlay: [directDashboardOverlay(context, 14)],
      children: [
        const TopNav(back: '/welcome'),
        const WithStrokes(
          marginTop: 18,
          rightPct: 0.02,
          top: -36,
          child: MqTitle(['Scan Your ', HlText('Maatram ID')]),
        ),
        const MqSub(
          'Scan the QR code on your Maatram ID card to login and fetch your details instantly.',
        ),
        const SizedBox(height: 12),
        Semantics(
          key: _picture,
          button: _camera == null,
          label: _camera == null ? 'Tap to scan the Maatram ID' : null,
          child: GestureDetector(
            onTap: _startCamera,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                children: [
                  if (_camera case final camera?)
                    _cameraView(camera)
                  else
                    Image.asset(
                      a('photos/maatram-id-qr-card-reference.jpg'),
                      width: double.infinity,
                      fit: BoxFit.fitWidth,
                      semanticLabel: 'Maatram ID card held up to the camera',
                    ),
                  if (_camera != null && !failed)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _FramePainter()),
                      ),
                    ),
                  if (!failed)
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (context, c) {
                          return AnimatedBuilder(
                            animation: _line,
                            builder: (context, _) {
                              // keyframes: 0%,100% top 46% · 50% top 66% (ease-in-out)
                              final t = _line.value;
                              final phase = t < 0.5 ? t * 2 : (1 - t) * 2;
                              final eased = Curves.easeInOut.transform(phase);
                              final top =
                                  c.maxHeight *
                                  (_camera == null
                                      ? 0.46 + 0.20 * eased
                                      : 0.18 + 0.64 * eased);
                              return Stack(
                                children: [
                                  Positioned(
                                    left:
                                        c.maxWidth *
                                        (_camera == null ? 0.3 : 0.17),
                                    right:
                                        c.maxWidth *
                                        (_camera == null ? 0.3 : 0.17),
                                    top: top,
                                    height: 3,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF6A8),
                                        borderRadius: BorderRadius.circular(3),
                                        boxShadow: [
                                          cssShadow(
                                            0,
                                            0,
                                            12,
                                            rgba(255, 214, 0, 0.85),
                                            4,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                  if (_camera case final camera?)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: _statusBar(camera),
                    ),
                  if (_detected != null)
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color.fromRGBO(255, 255, 255, 0.55),
                        child: Center(
                          child: Text(
                            'QR detected · $_detected',
                            style: mqText(
                              size: 18,
                              weight: FontWeight.w800,
                              color: MqColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _ScanAction(
                icon: 'Flashlight',
                label: 'Flash',
                pressed: _flash,
                onTap: _toggleFlash,
              ),
              _ScanAction(
                icon: 'Image',
                label: 'Scan from Gallery',
                onTap: _pickFromGallery,
              ),
            ],
          ),
        ),
        if (_error != null) FormError(_error!),
        const SizedBox(height: 14),
        if (_typing) ...[
          TextField(
            controller: _id,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitId(),
            style: regInputStyle(context),
            cursorColor: MqColors.ink,
            decoration: regInputDecoration(
              context,
              hint: 'Maatram ID, e.g. MQ-2026-00001',
            ),
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            label: _busy ? 'Checking…' : 'Continue',
            onPressed: _busy ? null : _submitId,
          ),
        ] else ...[
          PrimaryButton(
            label: failed
                ? 'Try Again'
                : _camera != null
                ? 'Stop Camera'
                : _busy
                ? 'Checking…'
                : 'Scan QR Code',
            showArrow: _camera == null && !_busy,
            onPressed: failed
                ? _retryCamera
                : _camera != null
                ? () => setState(_stopCamera)
                : _busy
                ? null
                : _startCamera,
          ),
          TextLink(
            "Can't scan? Enter your Maatram ID",
            onTap: () => setState(() {
              _typing = true;
              _error = null;
              _stopCamera();
            }),
          ),
        ],
        const SavedLogin(),
        TextLink(
          'Have an account? Sign in with email',
          onTap: () => navTo(context, '/sign-in'),
        ),
      ],
    );
  }
}

/// Corner brackets around the scanning area.
class _FramePainter extends CustomPainter {
  const _FramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        size.width * 0.15,
        size.height * 0.15,
        size.width * 0.85,
        size.height * 0.85,
      ),
      const Radius.circular(22),
    );
    canvas.drawPath(
      Path()
        ..addRect(Offset.zero & size)
        ..addRRect(r)
        ..fillType = PathFillType.evenOdd,
      Paint()..color = const Color.fromRGBO(0, 0, 0, 0.45),
    );
    final arm = size.width * 0.11;
    final pen = Paint()
      ..color = MqColors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.save();
    // Keep only the four corners of the outline.
    canvas.clipPath(
      Path()
        ..addRect((Offset.zero & size))
        ..addRect(Rect.fromLTRB(r.left + arm, 0, r.right - arm, size.height))
        ..addRect(Rect.fromLTRB(0, r.top + arm, size.width, r.bottom - arm))
        ..fillType = PathFillType.evenOdd,
    );
    canvas.drawRRect(r, pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FramePainter old) => false;
}

class _ScanAction extends StatelessWidget {
  const _ScanAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.pressed = false,
  });
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: pressed,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: pressed ? MqColors.yellow : Colors.white,
                border: Border.all(
                  color: pressed ? MqColors.yellow : MqColors.border,
                ),
                boxShadow: [cssShadow(0, 4, 10, rgba(0, 0, 0, 0.08))],
              ),
              child: Center(child: Lucide(icon, size: 20, color: MqColors.ink)),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: mqText(
                size: 11,
                weight: FontWeight.w600,
                color: MqColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

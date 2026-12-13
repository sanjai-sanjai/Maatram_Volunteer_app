import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import 'welcome_screen.dart';

/// Port of `routes/login.tsx` — Maatram ID QR scanner.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  bool _flash = false;
  bool _scanning = false;
  Timer? _timer;
  late final AnimationController _line = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  void _scan() {
    if (_scanning) return;
    setState(() => _scanning = true);
    _timer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) navTo(context, '/verification');
    });
  }

  Future<void> _pickFromGallery() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file != null) _scan();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not open gallery: $e')));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
          button: true,
          label: 'Tap to scan the Maatram ID',
          child: GestureDetector(
            onTap: _scan,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                children: [
                  Image.asset(
                    a('photos/maatram-id-qr-card-reference.jpg'),
                    width: double.infinity,
                    fit: BoxFit.fitWidth,
                    semanticLabel: 'Maatram ID card held up to the camera',
                  ),
                  if (_flash)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(0, -0.1),
                              radius: 0.6,
                              colors: [
                                Color.fromRGBO(255, 255, 230, 0.55),
                                Color.fromRGBO(255, 255, 230, 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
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
                            final top = c.maxHeight * (0.46 + 0.20 * eased);
                            return Stack(
                              children: [
                                Positioned(
                                  left: c.maxWidth * 0.3,
                                  right: c.maxWidth * 0.3,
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
                  if (_scanning)
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color.fromRGBO(255, 255, 255, 0.55),
                        child: Center(
                          child: Text(
                            'QR detected · MT4507',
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
                onTap: () => setState(() => _flash = !_flash),
              ),
              _ScanAction(
                icon: 'Image',
                label: 'Scan from Gallery',
                onTap: _pickFromGallery,
              ),
            ],
          ),
        ),
      ],
    );
  }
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

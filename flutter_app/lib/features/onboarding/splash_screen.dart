import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/assets.dart';
import '../../core/routing/nav.dart';

/// Port of `routes/index.tsx`: full-screen splash video. Tap, video end or a
/// 10.5 s fallback proceeds to /welcome with a 280 ms fade/scale exit.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  /// What the app still loads while the video plays (see main.dart).
  static Future<void> ready = Future.value();

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final VideoPlayerController _video;
  Timer? _fallback;
  bool _leaving = false, _exiting = false;

  @override
  void initState() {
    super.initState();
    _video = VideoPlayerController.asset(a('splash/splash-animation.mp4'))
      ..setVolume(0)
      ..initialize()
          .then((_) {
            if (!mounted) return;
            setState(() {});
            _video.play();
          })
          .catchError((Object e) {
            debugPrint('Splash video could not play: $e');
          });
    _video.addListener(_onTick);
    _fallback = Timer(const Duration(milliseconds: 10500), _proceed);
  }

  void _onTick() {
    final v = _video.value;
    if (v.isInitialized &&
        !v.isPlaying &&
        v.position >= v.duration &&
        v.duration > Duration.zero) {
      _proceed();
    }
  }

  Future<void> _proceed() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    await SplashScreen.ready;
    if (!mounted) return;
    setState(() => _exiting = true);
    Timer(const Duration(milliseconds: 280), () {
      if (mounted) navReplace(context, '/welcome');
    });
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _video.removeListener(_onTick);
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The video's own background, also used by the native launch screens.
    const bg = Color(0xFFF8FAFA);
    return Scaffold(
      backgroundColor: bg,
      body: Semantics(
        button: true,
        label: 'Maatram Foundation Splash Animation',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _proceed,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 280),
                opacity: _exiting ? 0 : 1,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 280),
                  scale: _exiting ? 0.985 : 1,
                  child: SizedBox.expand(
                    child: ColoredBox(
                      color: bg,
                      child: _video.value.isInitialized
                          ? FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: SizedBox(
                                width: _video.value.size.width,
                                height: _video.value.size.height,
                                child: VideoPlayer(_video),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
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

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/assets.dart';
import '../../core/services/sound_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';

/// Port of `DashboardEntrance.tsx`: intro video (skip / mute / progress) →
/// typewriter quote with key-click sounds → "Enter Dashboard".
class DashboardEntrance extends StatefulWidget {
  const DashboardEntrance({
    super.key,
    required this.onEnter,
    this.initialStage = 'video',
  });
  final VoidCallback onEnter;
  final String initialStage;

  @override
  State<DashboardEntrance> createState() => _DashboardEntranceState();
}

class _DashboardEntranceState extends State<DashboardEntrance>
    with TickerProviderStateMixin {
  static const line1 = 'Be the hands that help.';
  static const line2 = 'Be the change that lasts.';

  late String _stage = widget.initialStage;
  bool _exiting = false;
  bool _muted = false;
  String _l1 = '';
  String _l2 = '';
  Object _active = 1; // 1 | 2 | 'done'
  Timer? _typeTimer;
  VideoPlayerController? _video;
  late final AnimationController _cursor = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat();
  late final AnimationController _btnPop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void initState() {
    super.initState();
    if (_stage == 'video') {
      _startVideo();
    } else {
      _startTyping();
    }
  }

  void _startVideo() {
    final v = VideoPlayerController.asset(a('dashboard/intro-animation.mp4'));
    _video = v;
    v.addListener(_onVideoTick);
    v
        .initialize()
        .then((_) {
          if (!mounted) return;
          v.setVolume(_muted ? 0 : 1);
          setState(() {});
          v.play().catchError((Object e) => debugPrint('Autoplay: $e'));
          // Browsers block autoplay with sound: retry muted, like React.
          Timer(const Duration(milliseconds: 700), () {
            if (!mounted || _stage != 'video' || v.value.isPlaying) return;
            setState(() => _muted = true);
            v.setVolume(0);
            v.play();
          });
        })
        .catchError((Object e) {
          debugPrint('Intro video could not play: $e');
          if (mounted) _goQuote();
        });
  }

  void _onVideoTick() {
    final v = _video!.value;
    if (mounted) setState(() {});
    if (v.isInitialized &&
        (v.isCompleted ||
            (v.duration > Duration.zero &&
                v.position >= v.duration &&
                !v.isPlaying))) {
      _goQuote();
    }
  }

  void _goQuote() {
    if (_stage == 'quote') return;
    _video?.pause();
    setState(() => _stage = 'quote');
    _startTyping();
  }

  void _startTyping() {
    _typeTimer?.cancel();
    var i1 = 0;
    void typeLine2(int i2) {
      if (!mounted) return;
      if (i2 < line2.length) {
        setState(() => _l2 = line2.substring(0, i2 + 1));
        SoundService.I.typeClick(line2[i2]);
        _typeTimer = Timer(
          const Duration(milliseconds: 56),
          () => typeLine2(i2 + 1),
        );
      } else {
        setState(() => _active = 'done');
        _btnPop.forward(from: 0);
      }
    }

    void typeLine1() {
      if (!mounted) return;
      if (i1 < line1.length) {
        final ch = line1[i1];
        i1++;
        setState(() => _l1 = line1.substring(0, i1));
        SoundService.I.typeClick(ch);
        _typeTimer = Timer(const Duration(milliseconds: 56), typeLine1);
      } else {
        setState(() => _active = 2);
        SoundService.I.carriageReturn();
        _typeTimer = Timer(
          const Duration(milliseconds: 320),
          () => typeLine2(0),
        );
      }
    }

    _typeTimer = Timer(const Duration(milliseconds: 40), typeLine1);
  }

  void _skipTyping() {
    if (_active != 'done') {
      _typeTimer?.cancel();
      setState(() {
        _l1 = line1;
        _l2 = line2;
        _active = 'done';
      });
      _btnPop.forward(from: 0);
    }
  }

  void _enter() {
    setState(() => _exiting = true);
    Timer(const Duration(milliseconds: 280), widget.onEnter);
  }

  @override
  void dispose() {
    _typeTimer?.cancel();
    _video?.removeListener(_onVideoTick);
    _video?.dispose();
    _cursor.dispose();
    _btnPop.dispose();
    super.dispose();
  }

  Widget _glassButton({
    required Widget child,
    required VoidCallback onTap,
    required String label,
    double? width,
    EdgeInsets? padding,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
            child: Container(
              width: width,
              height: 38,
              padding: padding,
              decoration: BoxDecoration(
                color: const Color.fromRGBO(255, 255, 255, 0.88),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color.fromRGBO(0, 0, 0, 0.08)),
              ),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _video;
    final progress =
        (v != null &&
            v.value.isInitialized &&
            v.value.duration.inMilliseconds > 0)
        ? (v.value.position.inMilliseconds / v.value.duration.inMilliseconds)
              .clamp(0.0, 1.0)
        : 0.0;
    final lineStyle = TextStyle(
      fontFamily: 'CourierPrime',
      fontFamilyFallback: const ['monospace'],
      fontSize: vw(context, 4.4, 17, 21),
      fontWeight: FontWeight.w700,
      height: 1.52,
      color: const Color(0xFF2B1B17),
      letterSpacing: 0.015 * vw(context, 4.4, 17, 21),
    );
    Widget cursor() => AnimatedBuilder(
      animation: _cursor,
      builder: (context, _) => Opacity(
        opacity: _cursor.value < 0.5 ? 1 : 0,
        child: Text('|', style: lineStyle),
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0D0B09),
      body: Semantics(
        label: 'Welcome to Maatram Dashboard',
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 280),
            opacity: _exiting ? 0 : 1,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 280),
              scale: _exiting ? 0.97 : 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDFAF3),
                    boxShadow: [cssShadow(0, 10, 40, rgba(0, 0, 0, 0.45))],
                  ),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final imgHeight = math.max(
                        c.maxHeight,
                        c.maxWidth * 16 / 9,
                      );
                      final quoteTop = (imgHeight * 0.592)
                          .clamp(0.0, math.max(0.0, c.maxHeight - 170.0))
                          .toDouble();
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          // Stage 2 — quote layer (always mounted, hidden while video plays)
                          Offstage(
                            offstage: _stage != 'quote',
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.asset(
                                  asset(
                                    '/src/assets/dashboard/dashboard-entrance-bg.jpg',
                                  ),
                                  fit: BoxFit.cover,
                                  alignment: Alignment.topCenter,
                                ),
                                Positioned(
                                  top: quoteTop,
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _skipTyping,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                      ),
                                      child: Column(
                                        children: [
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 64,
                                            ),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        _l1,
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: lineStyle,
                                                      ),
                                                    ),
                                                    if (_active == 1) cursor(),
                                                  ],
                                                ),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        _l2,
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: lineStyle,
                                                      ),
                                                    ),
                                                    if (_active == 2) cursor(),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(
                                            height:
                                                (MediaQuery.sizeOf(
                                                          context,
                                                        ).height *
                                                        0.044)
                                                    .clamp(22, 42),
                                          ),
                                          if (_active == 'done')
                                            AnimatedBuilder(
                                              animation: _btnPop,
                                              builder: (context, child) {
                                                final t = const Cubic(
                                                  0.18,
                                                  1.25,
                                                  0.36,
                                                  1.12,
                                                ).transform(_btnPop.value);
                                                return Opacity(
                                                  opacity: _btnPop.value,
                                                  child: Transform.translate(
                                                    offset: Offset(
                                                      0,
                                                      14 * (1 - t),
                                                    ),
                                                    child: Transform.scale(
                                                      scale: 0.92 + 0.08 * t,
                                                      child: child,
                                                    ),
                                                  ),
                                                );
                                              },
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxWidth: 360,
                                                    ),
                                                child: _EnterButton(
                                                  onTap: _enter,
                                                ),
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
                          // Stage 1 — video layer
                          if (_stage == 'video')
                            GestureDetector(
                              onTap: _goQuote,
                              child: ColoredBox(
                                color: Colors.black,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (v != null && v.value.isInitialized)
                                      FittedBox(
                                        fit: BoxFit.cover,
                                        clipBehavior: Clip.hardEdge,
                                        child: SizedBox(
                                          width: v.value.size.width,
                                          height: v.value.size.height,
                                          child: VideoPlayer(v),
                                        ),
                                      ),
                                    Positioned(
                                      top:
                                          18 +
                                          MediaQuery.paddingOf(context).top,
                                      right: 18,
                                      child: Row(
                                        children: [
                                          _glassButton(
                                            label: _muted
                                                ? 'Unmute video sound'
                                                : 'Mute video sound',
                                            width: 38,
                                            onTap: () {
                                              setState(() => _muted = !_muted);
                                              _video?.setVolume(_muted ? 0 : 1);
                                            },
                                            child: Lucide(
                                              _muted ? 'VolumeX' : 'Volume2',
                                              size: 18,
                                              color: const Color(0xFF4A382C),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          _glassButton(
                                            label: 'Skip to quote',
                                            padding: const EdgeInsets.fromLTRB(
                                              16,
                                              0,
                                              14,
                                              0,
                                            ),
                                            onTap: _goQuote,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  'Skip',
                                                  style: mqText(
                                                    size: 13.5,
                                                    weight: FontWeight.w700,
                                                    color: const Color(
                                                      0xFF2B1B17,
                                                    ),
                                                    letterSpacingEm: 0.02,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                const Lucide(
                                                  'ChevronRight',
                                                  size: 15,
                                                  color: Color(0xFF2B1B17),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      height: 4,
                                      child: ColoredBox(
                                        color: const Color.fromRGBO(
                                          255,
                                          255,
                                          255,
                                          0.22,
                                        ),
                                        child: FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: progress,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                colors: [
                                                  Color(0xFFFEC802),
                                                  Color(0xFFF59E0B),
                                                  Color(0xFFD97706),
                                                ],
                                              ),
                                              boxShadow: [
                                                cssShadow(
                                                  0,
                                                  0,
                                                  8,
                                                  rgba(254, 200, 2, 0.8),
                                                ),
                                              ],
                                            ),
                                          ),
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
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EnterButton extends StatelessWidget {
  const _EnterButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: mqButtonGradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          cssShadow(0, 8, 22, rgba(254, 196, 0, 0.42)),
          cssShadow(0, 4, 10, rgba(14, 18, 28, 0.12)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Center(
              child: Text(
                'Enter Dashboard',
                style: mqText(
                  size: vw(context, 4.4, 17, 20),
                  weight: FontWeight.w800,
                  color: MqColors.ink,
                  letterSpacingEm: 0.01,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/services/sound_service.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';

/// Port of `DashboardBlastPopup.tsx` — first-entry celebration dialog.
class DashboardBlastPopup extends StatefulWidget {
  const DashboardBlastPopup({
    super.key,
    required this.role,
    required this.onClose,
  });
  final String role;
  final VoidCallback onClose;

  @override
  State<DashboardBlastPopup> createState() => _DashboardBlastPopupState();
}

class _Piece {
  _Piece(this.i, math.Random r)
    : angle = (i / 48) * math.pi * 2 + (r.nextDouble() * 0.2 - 0.1),
      dist = 110 + (i % 6) * 32 + r.nextDouble() * 20,
      rot = ((i * 67 + r.nextDouble() * 45) % 720) - 360;
  final int i;
  final double angle, dist, rot;
  double get tx => math.cos(angle) * dist;
  double get ty => math.sin(angle) * dist - 30;
  double get delay => (i % 8) * 0.025;
  Color get color => _colors[i % _colors.length];
  double get w => 7 + (i % 4) * 3.0;
  double get h => 12 + (i % 5) * 3.0;
  bool get circle => i % 5 == 0;

  static const _colors = [
    Color(0xFFFEC802),
    Color(0xFFFFD000),
    Color(0xFF20B83A),
    Color(0xFFFF8A00),
    Color(0xFF2B4EBC),
    Color(0xFFE53935),
    Color(0xFF00C49F),
    Color(0xFFA855F7),
  ];
}

class _DashboardBlastPopupState extends State<DashboardBlastPopup>
    with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..forward();
  final _pieces = List.generate(48, (i) => _Piece(i, math.Random()));

  @override
  void initState() {
    super.initState();
    SoundService.I.celebratoryChime();
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  double _seg(double startS, double durS) {
    final t = _in.value * 1.6;
    return ((t - startS) / durS).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final alumni = widget.role == 'alumni';
    return AnimatedBuilder(
      animation: _in,
      builder: (context, _) {
        final fade = Curves.ease.transform(_seg(0, 0.28));
        final pop = const Cubic(
          0.18,
          1.25,
          0.36,
          1.12,
        ).transform(_seg(0, 0.48));
        final badge = const Cubic(0.2, 1.6, 0.4, 1).transform(_seg(0.12, 0.65));
        return Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          label: 'Welcome Celebration',
          child: GestureDetector(
            onTap: widget.onClose,
            child: Container(
              color: Color.fromRGBO(10, 14, 26, 0.62 * fade),
              padding: const EdgeInsets.all(20),
              alignment: Alignment.center,
              child: GestureDetector(
                onTap: () {},
                child: Opacity(
                  opacity: pop.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 28 * (1 - pop)),
                    child: Transform.scale(
                      scale: 0.72 + 0.28 * pop,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 370),
                        child: Material(
                          color: Colors.transparent,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(22, 30, 22, 28),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                cssShadow(0, 24, 64, rgba(0, 0, 0, 0.32)),
                                cssShadow(0, 4, 16, rgba(254, 200, 2, 0.18)),
                              ],
                            ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 160,
                                      height: 140,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.center,
                                        children: [
                                          for (final p in _pieces) _confetti(p),
                                          Opacity(
                                            opacity: badge.clamp(0.0, 1.0),
                                            child: Transform.rotate(
                                              angle:
                                                  -14 *
                                                  math.pi /
                                                  180 *
                                                  (1 - badge),
                                              child: Transform.scale(
                                                scale: 0.35 + 0.65 * badge,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    boxShadow: [
                                                      cssShadow(
                                                        0,
                                                        14,
                                                        28,
                                                        rgba(254, 200, 2, 0.35),
                                                      ),
                                                    ],
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Image.asset(
                                                    asset(
                                                      '/src/assets/profile/golden-checkmark-badge.png',
                                                    ),
                                                    width: 140,
                                                    semanticLabel:
                                                        'Verified Celebration Badge',
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Lucide(
                                            'Sparkles',
                                            size: 14,
                                            color: Color(0xFFB45309),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'WELCOME TO MAATRAM QUEST',
                                            style: mqText(
                                              size: 11,
                                              weight: FontWeight.w700,
                                              color: const Color(0xFFB45309),
                                              letterSpacingEm: 0.04,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 4,
                                        bottom: 6,
                                      ),
                                      child: Text(
                                        alumni
                                            ? 'Welcome Back, Changemaker!'
                                            : 'Welcome to Your Journey!',
                                        textAlign: TextAlign.center,
                                        style: mqText(
                                          size: 21,
                                          weight: FontWeight.w800,
                                          color: const Color(0xFF0E121C),
                                          height: 1.25,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      width: 90,
                                      height: 6,
                                      margin: const EdgeInsets.only(
                                        top: 4,
                                        bottom: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFFFEC802),
                                            Color(0xFFF59E0B),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 18,
                                      ),
                                      child: Text(
                                        alumni
                                            ? 'Your alumni profile is verified and ready. Inspire the next generation, lead community drives, and continue the Maatram legacy.'
                                            : 'Your Maatram ID has been successfully verified. Discover exciting volunteering opportunities, collaborate, and make real impact today.',
                                        textAlign: TextAlign.center,
                                        style: mqText(
                                          size: 12.5,
                                          height: 1.5,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 20),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFFBEB),
                                        border: Border.all(
                                          color: const Color(0xFFFEF3C7),
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: IntrinsicHeight(
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            _stat(
                                              const Lucide(
                                                'CheckCircle2',
                                                size: 28,
                                                strokeWidth: 2.6,
                                                color: Color(0xFF16A34A),
                                              ),
                                              'Verified',
                                              alumni
                                                  ? 'Alumni Lead'
                                                  : 'Active Volunteer',
                                            ),
                                            const VerticalDivider(
                                              width: 8 + 1,
                                              thickness: 1,
                                              color: Color.fromRGBO(
                                                217,
                                                119,
                                                6,
                                                0.15,
                                              ),
                                            ),
                                            _stat(
                                              const Lucide(
                                                'Zap',
                                                size: 24,
                                                color: Color(0xFFD97706),
                                              ),
                                              Live.on
                                                  ? '${MockData.I.dashboard['opportunities']}'
                                                  : '12',
                                              'Opportunity Available',
                                            ),
                                            const VerticalDivider(
                                              width: 8 + 1,
                                              thickness: 1,
                                              color: Color.fromRGBO(
                                                217,
                                                119,
                                                6,
                                                0.15,
                                              ),
                                            ),
                                            _stat(
                                              const Lucide(
                                                'Clock3',
                                                size: 24,
                                                color: Color(0xFFD97706),
                                              ),
                                              Live.on
                                                  ? '${MockData.I.dashboard['volunteerHours']} hrs'
                                                  : '48 hrs',
                                              'Hours Contributed',
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    _BlastButton(onTap: widget.onClose),
                                  ],
                                ),
                                Positioned(
                                  top: -16,
                                  right: -8,
                                  child: Semantics(
                                    button: true,
                                    label: 'Close celebration',
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: widget.onClose,
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color(0xFFF1F5F9),
                                        ),
                                        child: const Center(
                                          child: Lucide(
                                            'X',
                                            size: 18,
                                            color: Color(0xFF475569),
                                          ),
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
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _confetti(_Piece p) {
    // mq-blast-confetti-burst: 1.35s cubic-bezier(.12,.85,.32,1) after --delay
    final raw = _seg(p.delay, 1.35);
    if (raw <= 0) return const SizedBox.shrink();
    final t = const Cubic(0.12, 0.85, 0.32, 1).transform(raw);
    final opacity = raw < 0.15
        ? raw / 0.15
        : raw > 0.8
        ? (1 - raw) / 0.2
        : 1.0;
    return Transform.translate(
      offset: Offset(p.tx * t, p.ty * t),
      child: Transform.rotate(
        angle: p.rot * math.pi / 180 * t,
        child: Transform.scale(
          scale: 0.2 + 0.65 * t,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Container(
              width: p.w,
              height: p.h,
              decoration: BoxDecoration(
                color: p.color,
                borderRadius: p.circle
                    ? BorderRadius.all(Radius.elliptical(p.w / 2, p.h / 2))
                    : BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(Widget icon, String value, String label) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          icon,
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            style: mqText(
              size: 14,
              weight: FontWeight.w800,
              color: const Color(0xFF0E121C),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: mqText(
              size: 9.5,
              weight: FontWeight.w600,
              color: const Color(0xFF78716C),
            ),
          ),
        ],
      ),
    ),
  );
}

class _BlastButton extends StatelessWidget {
  const _BlastButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: mqButtonGradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [cssShadow(0, 8, 24, rgba(254, 196, 0, 0.42))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Center(
              child: Text(
                "Let's Make an Impact!",
                style: mqText(
                  size: 16,
                  weight: FontWeight.w800,
                  color: const Color(0xFF0E121C),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import 'reg_widgets.dart';

/// Port of `routes/register.submitted.tsx`.
class RegisterSubmittedScreen extends StatelessWidget {
  const RegisterSubmittedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final stageFs = vw(context, 2.9, 10.5, 14);
    Widget stage(
      String icon,
      String label,
      BoxDecoration deco, {
      bool ok = false,
    }) => Expanded(
      child: Column(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: deco.copyWith(shape: BoxShape.circle),
                  child: Center(
                    child: Lucide(icon, size: 24, color: MqColors.text),
                  ),
                ),
                if (ok)
                  Positioned(
                    right: -4,
                    bottom: -2,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: MqColors.success,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Center(
                        child: Lucide(
                          'Check',
                          size: 10,
                          strokeWidth: 3.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: mqText(
              size: stageFs,
              weight: FontWeight.w800,
              height: 1.2,
              color: MqColors.text,
            ),
          ),
        ],
      ),
    );
    const arrow = SizedBox(
      width: 20,
      child: Padding(
        padding: EdgeInsets.only(top: 16),
        child: Lucide('ArrowRight', size: 18, color: MqColors.text),
      ),
    );

    return MqScreen(
      deco: Deco.tl,
      footer: Footer.building,
      children: [
        const SizedBox(height: 26),
        const Logo(),
        LayoutBuilder(
          builder: (context, c) {
            final w = math.min(c.maxWidth * 0.56, 250.0);
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: SizedBox(
                  width: w,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Image.asset(
                        a('illustrations/registration-envelope-success.png'),
                        width: w,
                        semanticLabel: 'Details sent',
                      ),
                      Positioned(
                        right: -w * 0.12,
                        top: -w * 0.04,
                        width: w * 0.22,
                        child: Image.asset(
                          a('decorations/yellow-emphasis-strokes.png'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const WithStrokes(
          marginTop: 14,
          rightPct: 0,
          top: -48,
          child: MqTitle(
            ['Your Details Have ', HlText('Been Sent!')],
            size: TitleSize.md,
            italic: true,
          ),
        ),
        const MqSub(
          'Thank you for your interest in joining the Maatram volunteer community. Our Maatram team will review and verify your profile.',
          maxWidthCh: 38,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              stage(
                'Send',
                'Details\nSent',
                const BoxDecoration(color: Color(0xFFFFEFB3)),
                ok: true,
              ),
              arrow,
              stage(
                'FileSearch',
                'Profile\nVerification',
                BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: MqColors.yellow, width: 3),
                ),
              ),
              arrow,
              stage(
                'Bell',
                'Get\nNotified',
                BoxDecoration(
                  color: const Color(0xFFF5F5F6),
                  border: Border.all(color: const Color(0xFFDCDDE1), width: 3),
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: cssGradient(135, const [
              Color(0xFFFFFCF4),
              Color(0xFFFFF5DD),
            ]),
            boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.06))],
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 48,
                child: Center(
                  child: Lucide(
                    'Bell',
                    size: 28,
                    fill: MqColors.yellow,
                    color: MqColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(width: 1, height: 30, color: const Color(0xFF333333)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  RegDraft.confirmEmail
                      ? 'Next: open the link we emailed to ${RegDraft.email}, then sign in here so your ID proof can be sent.'
                      : 'Sign in any time to see whether your account is approved.',
                  style: mqText(
                    size: vw(context, 3, 11, 14),
                    weight: FontWeight.w600,
                    color: MqColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, c) {
            final m = c.maxWidth * 0.12;
            // Until the email is confirmed, a saved login is another account.
            final signedIn = AuthStore.I.signedIn && !RegDraft.confirmEmail;
            return Padding(
              padding: EdgeInsets.fromLTRB(m, 22, m, 6),
              child: PrimaryButton(
                label: signedIn ? 'View My Account' : 'Go to Sign In',
                onPressed: () =>
                    navReplace(context, signedIn ? '/account' : '/sign-in'),
              ),
            );
          },
        ),
      ],
    );
  }
}

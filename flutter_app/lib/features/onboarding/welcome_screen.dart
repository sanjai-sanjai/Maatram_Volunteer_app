import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';

/// "☰" shortcut button straight to the dashboard (welcome + login).
class DirectDashboardButton extends StatelessWidget {
  const DirectDashboardButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Direct to Student Dashboard',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          context.read<SessionStore>().directToDashboard();
          final auth = AuthStore.I;
          navTo(context, auth.signedIn ? auth.home : '/dashboard');
        },
        child: const SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: Lucide(
              'Menu',
              size: 20,
              strokeWidth: 2.4,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
      ),
    );
  }
}

/// Positions the shortcut like `top:N; right:16px` inside `.mq-screen__body`.
Widget directDashboardOverlay(BuildContext context, double top) {
  final padTop = math.max(20.0, MediaQuery.paddingOf(context).top);
  return Positioned(
    top: padTop + top,
    right: gutter(context) + 16,
    child: const DirectDashboardButton(),
  );
}

class _Role {
  const _Role(
    this.key,
    this.title,
    this.sub,
    this.icon,
    this.to, {
    this.fill,
    this.active = false,
  });
  final String key, title, sub, icon, to;
  final Color? fill;
  final bool active;
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const _roles = [
    _Role(
      'student',
      'Maatram Student',
      'Login with your Maatram ID (QR Scan)',
      'GraduationCap',
      '/login',
      fill: MqColors.yellow,
      active: true,
    ),
    _Role(
      'alumni',
      'Alumni',
      'Login with your Maatram ID (QR Scan)',
      'Users',
      '/login',
    ),
    _Role(
      'admin',
      'Admin',
      'Access to event & volunteer management',
      'ShieldCheck',
      '/sign-in?as=admin',
      fill: MqColors.yellow,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final sw = screenWidth(context);
    final g = gutter(context);
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.waves,
      overlay: [directDashboardOverlay(context, 16)],
      children: [
        const SizedBox(height: 26),
        const Logo(),
        const WithStrokes(
          marginTop: 20,
          rightPct: 0.02,
          top: 0,
          child: MqTitle(['Welcome to\nMaatram ', HlText('Volunteer Quest')]),
        ),
        const MqSub(
          'A unified platform to discover opportunities, collaborate, and create real impact.',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: OverflowBox(
            maxWidth: sw,
            minWidth: sw,
            fit: OverflowBoxFit.deferToChild,
            child: Image.asset(
              a('illustrations/welcome-volunteers.jpg'),
              width: sw,
              fit: BoxFit.fitWidth,
              semanticLabel: 'Maatram volunteers walking to school',
            ),
          ),
        ),
        _DividerTitle(gutterOffset: g),
        for (final r in _roles) _RoleButton(role: r),
        const _Or(),
        Center(
          child: InkWell(
            onTap: () => navTo(context, '/register/basic'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Lucide('UserPlus', size: 26, color: Color(0xFF2A1B8F)),
                const SizedBox(width: 10),
                Text(
                  'Other Volunteer',
                  style: mqText(
                    size: 14,
                    weight: FontWeight.w800,
                    color: const Color(0xFF2A1B8F),
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Create a new account and join the Maatram community',
            textAlign: TextAlign.center,
            style: mqText(size: 9.5, color: const Color(0xFF2A3045)),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _DividerTitle extends StatelessWidget {
  const _DividerTitle({required this.gutterOffset});
  final double gutterOffset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final m = c.maxWidth * 0.06;
        return Padding(
          padding: EdgeInsets.fromLTRB(m, 4, m, 10),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 2,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0x00FEC802), MqColors.yellow],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                'Continue as',
                style: mqText(
                  size: vw(context, 4.2, 15, 20),
                  weight: FontWeight.w800,
                  color: MqColors.text,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  height: 2,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [MqColors.yellow, Color(0x00FEC802)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RoleButton extends StatelessWidget {
  const _RoleButton({required this.role});
  final _Role role;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(10);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: r,
          border: Border.all(
            color: role.active ? const Color(0xFFF8DC6A) : MqColors.border,
          ),
          color: role.active ? null : Colors.white,
          gradient: role.active
              ? cssGradient(100, const [Color(0xFFFFF8DA), Color(0xFFFFF0B8)])
              : null,
          boxShadow: [cssShadow(0, 4, 10, rgba(0, 0, 0, 0.06))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: () {
              context.read<SessionStore>().set('maatram-role', role.key);
              navTo(context, role.to);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: Lucide(
                      role.icon,
                      size: 32,
                      fill: role.fill,
                      color: MqColors.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          role.title,
                          style: mqText(
                            size: vw(context, 3.6, 13, 17),
                            weight: FontWeight.w800,
                            color: MqColors.ink,
                          ),
                        ),
                        Text(
                          role.sub,
                          style: mqText(
                            size: vw(context, 2.5, 9, 12),
                            color: const Color(0xFF2A3045),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const SizedBox(
                    width: 16,
                    height: 24,
                    child: OverflowBox(
                      maxWidth: 24,
                      maxHeight: 24,
                      alignment: Alignment.centerLeft,
                      child: Lucide(
                        'ChevronRight',
                        size: 24,
                        color: MqColors.ink,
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
}

class _Or extends StatelessWidget {
  const _Or();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final m = c.maxWidth * 0.14;
        return Padding(
          padding: EdgeInsets.fromLTRB(m, 4, m, 2),
          child: Row(
            children: [
              const Expanded(
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFB9BCC4),
                ),
              ),
              const SizedBox(width: 14),
              Text(
                'or',
                style: mqText(size: 13, color: const Color(0xFF4A4F5C)),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFB9BCC4),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import '../registration/reg_widgets.dart';
import 'account_ui.dart';

/// Email + password sign-in for real accounts.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.admin = false});

  /// Opened from the Admin role on Welcome.
  final bool admin;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController(text: RegDraft.email ?? '');
  final _password = TextEditingController();
  bool _show = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthStore.I.signIn(email, _password.text);
      if (!mounted) return;
      if (widget.admin && !AuthStore.I.isAdmin) {
        showMessage(context, "This account doesn't have admin access.");
        navReplace(context, '/account');
      } else {
        navReplace(context, AuthStore.I.home);
      }
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String label,
    String icon,
    TextEditingController c, {
    bool password = false,
  }) => FieldRow(
    icon: icon,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(label, style: regLabelStyle(context)),
        ),
        TextField(
          controller: c,
          obscureText: password && !_show,
          autocorrect: false,
          autofillHints: [
            password ? AutofillHints.password : AutofillHints.email,
          ],
          keyboardType: password ? null : TextInputType.emailAddress,
          textInputAction: password
              ? TextInputAction.done
              : TextInputAction.next,
          onSubmitted: password && !_busy ? (_) => _submit() : null,
          style: regInputStyle(context),
          cursorColor: MqColors.ink,
          decoration: regInputDecoration(
            context,
            hint: password ? 'Enter your password' : 'Enter your email address',
            suffix: password
                ? Semantics(
                    button: true,
                    label: 'Toggle password visibility',
                    child: GestureDetector(
                      onTap: () => setState(() => _show = !_show),
                      child: Lucide(
                        _show ? 'EyeOff' : 'Eye',
                        size: 15,
                        color: const Color(0xFF3A3F4B),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final admin = widget.admin;
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const TopNav(back: '/welcome'),
        const SizedBox(height: 18),
        MqTitle([
          admin ? 'Admin ' : 'Welcome ',
          HlText(admin ? 'Sign In' : 'Back'),
        ]),
        MqSub(
          admin
              ? 'Sign in with your Maatram admin account.'
              : 'Sign in with the email and password you registered with.',
        ),
        RegCard(
          children: [
            AutofillGroup(
              child: Column(
                children: [
                  _field('Email ID', 'Mail', _email),
                  _field('Password', 'Lock', _password, password: true),
                ],
              ),
            ),
            if (_error != null) FormError(_error!),
            const SizedBox(height: 16),
            PrimaryButton(
              label: _busy ? 'Signing in…' : 'Sign In',
              showArrow: !_busy,
              onPressed: _busy ? null : _submit,
            ),
          ],
        ),
        const SizedBox(height: 10),
        SavedLogin(admin: admin),
        if (admin)
          TextLink(
            'Explore the admin demo (sample data)',
            onTap: _busy ? null : () => navTo(context, '/admin'),
          )
        else ...[
          TextLink(
            'New here? Create an account',
            onTap: _busy ? null : () => navTo(context, '/register/basic'),
          ),
          TextLink(
            'Explore the demo (sample data)',
            onTap: _busy ? null : () => navTo(context, '/login'),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import '../registration/reg_widgets.dart';
import 'account_ui.dart';

enum _AdminAuthMode { signIn, register, reset }

/// Email + password sign-in for real accounts (plus admin register & reset).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.admin = false});

  /// Opened from the Admin role on Welcome.
  final bool admin;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController(text: RegDraft.email ?? '');
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  _AdminAuthMode _mode = _AdminAuthMode.signIn;
  bool _show = false, _busy = false, _resetCodeSent = false;
  bool _registered = false, _confirmEmail = false;
  String? _error, _info;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _code.dispose();
    super.dispose();
  }

  void _switchMode(_AdminAuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
      _resetCodeSent = false;
      _registered = false;
      _confirmEmail = false;
      _password.clear();
      _confirm.clear();
      _code.clear();
    });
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
      _info = null;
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

  Future<void> _registerAdmin() async {
    final name = _name.text.trim();
    final email = _email.text.trim().toLowerCase();
    final password = _password.text;
    final error = name.isEmpty
        ? 'Enter your full name.'
        : !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? 'Enter a valid email address.'
        : password.length < 8
        ? 'Your password needs at least 8 characters.'
        : password != _confirm.text
        ? 'The two passwords do not match.'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final res = await AuthStore.I.signUp(
        email: email,
        password: password,
        details: {'full_name': name},
        files: const {},
      );
      if (!mounted) return;
      setState(() {
        _registered = true;
        _confirmEmail = res == SignUpResult.confirmEmail;
        _info = _confirmEmail
            ? 'Account created. Confirm your email, then promote it to admin in Supabase SQL Editor.'
            : 'Account created. Promote this email to admin in Supabase SQL Editor, then continue.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkAdminAccess() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthStore.I.refresh();
      if (!mounted) return;
      if (AuthStore.I.isAdmin) {
        navReplace(context, '/admin');
      } else {
        setState(
          () => _error =
              'Admin role is not active yet. Run the SQL update in Supabase first.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendReset() async {
    final email = _email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await AuthStore.I.sendPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _resetCodeSent = true;
        _info =
            'Recovery code sent to $email. Enter the code and your new password.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReset() async {
    final email = _email.text.trim().toLowerCase();
    final code = _code.text.trim();
    final password = _password.text;
    final error = code.length < 6
        ? 'Enter the recovery code from your email.'
        : password.length < 8
        ? 'Your new password needs at least 8 characters.'
        : password != _confirm.text
        ? 'The two passwords do not match.'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await AuthStore.I.confirmPasswordReset(
        email: email,
        code: code,
        newPassword: password,
      );
      if (!mounted) return;
      showMessage(context, 'Password updated.');
      if (AuthStore.I.isAdmin) {
        navReplace(context, '/admin');
      } else {
        showMessage(context, "This account doesn't have admin access.");
        navReplace(context, '/account');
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
    String? hint,
    TextInputType? type,
    VoidCallback? onDone,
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
            if (password)
              AutofillHints.password
            else if (type == TextInputType.emailAddress)
              AutofillHints.email,
          ],
          keyboardType: password ? null : type,
          textInputAction: onDone != null
              ? TextInputAction.done
              : TextInputAction.next,
          onSubmitted: onDone != null && !_busy ? (_) => onDone() : null,
          style: regInputStyle(context),
          cursorColor: MqColors.ink,
          decoration: regInputDecoration(
            context,
            hint: hint ?? (password ? 'Enter your password' : 'Enter value'),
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
    final mode = admin ? _mode : _AdminAuthMode.signIn;
    final title = switch (mode) {
      _AdminAuthMode.signIn => [
        admin ? 'Admin ' : 'Welcome ',
        HlText(admin ? 'Sign In' : 'Back'),
      ],
      _AdminAuthMode.register => const ['Admin ', HlText('Register')],
      _AdminAuthMode.reset => const ['Reset ', HlText('Password')],
    };
    final sub = switch (mode) {
      _AdminAuthMode.signIn =>
        admin
            ? 'Sign in with your Maatram admin account.'
            : 'Sign in with the email and password you registered with.',
      _AdminAuthMode.register =>
        'Create an account with email and password, then grant admin role in Supabase.',
      _AdminAuthMode.reset =>
        'Reset your admin password using a recovery code sent to your email.',
    };

    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const TopNav(back: '/welcome'),
        const SizedBox(height: 18),
        MqTitle(title),
        MqSub(sub),
        RegCard(
          children: [
            if (mode == _AdminAuthMode.signIn) ...[
              AutofillGroup(
                child: Column(
                  children: [
                    _field(
                      'Email ID',
                      'Mail',
                      _email,
                      hint: 'Enter your email address',
                      type: TextInputType.emailAddress,
                    ),
                    _field(
                      'Password',
                      'Lock',
                      _password,
                      password: true,
                      onDone: _submit,
                    ),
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
            ] else if (mode == _AdminAuthMode.register) ...[
              if (!_registered) ...[
                _field(
                  'Full Name',
                  'User',
                  _name,
                  hint: 'Enter your full name',
                ),
                _field(
                  'Email ID',
                  'Mail',
                  _email,
                  hint: 'Enter your email address',
                  type: TextInputType.emailAddress,
                ),
                _field(
                  'Create Password',
                  'Lock',
                  _password,
                  password: true,
                  hint: 'At least 8 characters',
                ),
                _field(
                  'Confirm Password',
                  'Lock',
                  _confirm,
                  password: true,
                  hint: 'Re-enter your password',
                  onDone: _registerAdmin,
                ),
                if (_error != null) FormError(_error!),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: _busy ? 'Creating account…' : 'Create Admin Account',
                  showArrow: !_busy,
                  onPressed: _busy ? null : _registerAdmin,
                ),
              ] else ...[
                if (_info != null)
                  Text(
                    _info!,
                    style: mqText(size: 12, color: MqColors.navy, height: 1.5),
                  ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: MqColors.borderSoft),
                  ),
                  child: SelectableText(
                    "update public.profiles set role = 'admin' where email = '${_email.text.trim().toLowerCase()}';",
                    style: mqText(size: 11, color: MqColors.ink),
                  ),
                ),
                if (_error != null) FormError(_error!),
                const SizedBox(height: 14),
                if (!_confirmEmail)
                  PrimaryButton(
                    label: _busy ? 'Checking…' : 'Check Admin Access',
                    showArrow: !_busy,
                    onPressed: _busy ? null : _checkAdminAccess,
                  )
                else
                  PrimaryButton(
                    label: 'Go to Sign In',
                    showArrow: false,
                    onPressed: () => _switchMode(_AdminAuthMode.signIn),
                  ),
              ],
            ] else ...[
              _field(
                'Email ID',
                'Mail',
                _email,
                hint: 'Enter your admin email address',
                type: TextInputType.emailAddress,
                onDone: _resetCodeSent ? null : _sendReset,
              ),
              if (_resetCodeSent) ...[
                _field(
                  'Recovery Code',
                  'ShieldCheck',
                  _code,
                  hint: 'Enter 6-digit code from email',
                  type: TextInputType.number,
                ),
                _field(
                  'New Password',
                  'Lock',
                  _password,
                  password: true,
                  hint: 'At least 8 characters',
                ),
                _field(
                  'Confirm Password',
                  'Lock',
                  _confirm,
                  password: true,
                  hint: 'Re-enter new password',
                  onDone: _confirmReset,
                ),
              ],
              if (_info != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _info!,
                    style: mqText(size: 12, color: MqColors.navy, height: 1.4),
                  ),
                ),
              if (_error != null) FormError(_error!),
              const SizedBox(height: 16),
              PrimaryButton(
                label: _busy
                    ? 'Please wait…'
                    : _resetCodeSent
                    ? 'Reset Password & Sign In'
                    : 'Send Reset Code',
                showArrow: !_busy,
                onPressed: _busy
                    ? null
                    : (_resetCodeSent ? _confirmReset : _sendReset),
              ),
              if (_resetCodeSent)
                TextLink(
                  'Send a new code',
                  onTap: _busy ? null : _sendReset,
                ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (admin) ...[
          if (mode == _AdminAuthMode.signIn) ...[
            TextLink(
              'Forgot password? Reset with email code',
              onTap: _busy ? null : () => _switchMode(_AdminAuthMode.reset),
            ),
            TextLink(
              'New admin? Register with email & password',
              onTap: _busy ? null : () => _switchMode(_AdminAuthMode.register),
            ),
          ] else
            TextLink(
              'Back to Admin Sign In',
              onTap: _busy ? null : () => _switchMode(_AdminAuthMode.signIn),
            ),
        ],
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

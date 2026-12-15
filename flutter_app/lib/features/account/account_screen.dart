import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import '../registration/reg_widgets.dart';
import 'account_ui.dart';

/// The signed-in account: verification status, ID proof and sign-out.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _finish(AuthStore.I.refresh);
  }

  Future<void> _run(Future<void> Function() action) {
    setState(() {
      _busy = true;
      _error = null;
    });
    return _finish(action);
  }

  Future<void> _finish(Future<void> Function() action) async {
    String? error;
    try {
      await action();
    } on FormatException catch (e) {
      error = e.message;
    } catch (e) {
      error = accountError(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _uploadId() => _run(() async {
    final f = await pickIdProof();
    if (f == null) return;
    await AuthStore.I.upload({'id_doc_path': f});
    await AuthStore.I.refresh();
  });

  @override
  Widget build(BuildContext context) {
    final p = AuthStore.I.profile;
    final needsId =
        p != null &&
        (p.idDocPath == null || p.verification == Verification.rejected);
    final (icon, color, title, text) = switch (p) {
      null => (
        'UserRound',
        MqColors.yellowPale,
        'Your account',
        _busy ? 'Loading…' : 'Not loaded',
      ),
      Profile(isAdmin: true) => (
        'ShieldCheck',
        MqColors.successSoft,
        'Admin account',
        'You can review new volunteers and manage the portal.',
      ),
      Profile(verification: Verification.approved) => (
        'ShieldCheck',
        MqColors.successSoft,
        'You are verified',
        'Welcome to the Maatram volunteer community!',
      ),
      Profile(verification: Verification.rejected) => (
        'Info',
        const Color(0xFFFFE9E8),
        'Verification unsuccessful',
        p.reviewNote.isEmpty
            ? 'Please upload a clear, valid ID proof to be reviewed again.'
            : p.reviewNote,
      ),
      Profile(idDocPath: null) => (
        'IdCard',
        MqColors.yellowPale,
        'ID proof needed',
        'Upload your ID proof so the Maatram team can verify you.',
      ),
      _ => (
        'Clock',
        MqColors.yellowPale,
        'Verification in progress',
        'The Maatram team is reviewing your profile. Check back here for the result.',
      ),
    };

    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const SizedBox(height: 26),
        const Logo(),
        const SizedBox(height: 18),
        const MqTitle(['My ', HlText('Account')]),
        RegCard(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                  ),
                  child: Center(
                    child: Lucide(icon, size: 24, color: MqColors.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: mqText(
                          size: 16,
                          weight: FontWeight.w800,
                          color: MqColors.text,
                        ),
                      ),
                      Text(
                        text,
                        style: mqText(
                          size: 12,
                          color: MqColors.navy,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (p != null) ...[
              const SizedBox(height: 14),
              for (final (label, value) in [
                ('Name', p.name),
                ('Email', p.email),
                ('Mobile', p.phone),
                ('Location', p.location),
                ('Availability', p.availability),
              ])
                if (value.isNotEmpty) _row(label, value),
            ],
            if (_error != null) FormError(_error!),
            const SizedBox(height: 16),
            if (p?.isAdmin ?? false)
              PrimaryButton(
                label: 'Review New Sign-ups',
                onPressed: () => navTo(context, '/admin/signups'),
              )
            else if (needsId)
              PrimaryButton(
                label: _busy ? 'Please wait…' : 'Upload ID Proof',
                showArrow: !_busy,
                onPressed: _busy ? null : _uploadId,
              )
            else if (p?.verification == Verification.approved)
              PrimaryButton(
                label: 'Go to Dashboard',
                onPressed: () => navTo(context, '/dashboard'),
              )
            else
              PrimaryButton(
                label: _busy ? 'Checking…' : 'Check Again',
                showArrow: false,
                onPressed: _busy ? null : () => _run(AuthStore.I.refresh),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (p?.isAdmin ?? false)
          TextLink(
            'Open admin dashboard',
            onTap: () => navTo(context, '/admin'),
          )
        else if (p != null && p.verification != Verification.approved)
          TextLink(
            'Look around while you wait (sample data)',
            onTap: () => navTo(context, '/dashboard'),
          ),
        TextLink('Log out', onTap: () => logOut(context)),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: mqText(size: 12, color: MqColors.muted)),
        ),
        Expanded(
          child: Text(
            value,
            style: mqText(
              size: 12.5,
              weight: FontWeight.w600,
              color: MqColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}

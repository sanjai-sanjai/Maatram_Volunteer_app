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
  final _idCtrl = TextEditingController();
  UploadFile? _linkProof;
  String? _linkError;
  bool _linkBusy = false;

  @override
  void initState() {
    super.initState();
    _finish(AuthStore.I.refresh);
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    super.dispose();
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
    final p = AuthStore.I.profile;
    final link = AuthStore.I.volunteerLink;
    if (_idCtrl.text.isEmpty) {
      final suggested = link?.maatramId ?? p?.studentId ?? '';
      if (suggested.isNotEmpty) _idCtrl.text = suggested;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _pickLinkProof() async {
    final f = await pickIdProof();
    if (!mounted || f == null) return;
    setState(() {
      _linkProof = f;
      _linkError = null;
    });
  }

  Future<void> _submitVolunteerLink() async {
    final mid = _idCtrl.text.trim().toUpperCase();
    if (mid.isEmpty) {
      setState(() => _linkError = 'Enter your Maatram ID.');
      return;
    }
    final proof = _linkProof;
    if (proof == null) {
      setState(() => _linkError = 'Upload an official ID proof first.');
      return;
    }
    setState(() {
      _linkBusy = true;
      _linkError = null;
    });
    String? error;
    try {
      await AuthStore.I.requestVolunteerLink(maatramId: mid, idProof: proof);
    } on FormatException catch (e) {
      error = e.message;
    } catch (e) {
      error = accountError(e);
    }
    if (!mounted) return;
    setState(() {
      _linkBusy = false;
      _linkError = error;
      if (error == null) _linkProof = null;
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
        if (p != null && !p.isAdmin) ...[
          const SizedBox(height: 6),
          _volunteerLinkCard(p, AuthStore.I.volunteerLink),
          const SizedBox(height: 10),
        ],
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

  Widget _volunteerLinkCard(Profile p, VolunteerLink? link) {
    final status = link?.status;
    final (badge, badgeColor, badgeBg, summary) = switch (status) {
      null => (
        'Unlinked',
        MqColors.muted,
        MqColors.surfaceWarm,
        'Submit your Maatram ID and an official ID proof for one-time admin verification.',
      ),
      VolunteerLinkStatus.pending => (
        'Pending Review',
        MqColors.gold,
        MqColors.yellowPale,
        'Your request for ${link!.maatramId} is awaiting administrator approval.',
      ),
      VolunteerLinkStatus.approved => (
        'Verified',
        MqColors.successDark,
        MqColors.successSoft,
        'Verified for ${link!.maatramId}'
            '${link.volunteerName.isNotEmpty ? ' (${link.volunteerName})' : ''}.',
      ),
      VolunteerLinkStatus.rejected => (
        'Rejected',
        MqColors.error,
        const Color(0xFFFFEBEB),
        link!.note.isNotEmpty
            ? 'Rejected: ${link.note}'
            : 'Your verification request was rejected. You may submit again.',
      ),
      VolunteerLinkStatus.conflicting => (
        'Conflict',
        MqColors.error,
        const Color(0xFFFFEBEB),
        link!.note.isNotEmpty
            ? link.note
            : 'This Maatram ID conflicts with another claim and requires admin resolution.',
      ),
      VolunteerLinkStatus.revoked => (
        'Revoked',
        MqColors.error,
        const Color(0xFFFFEBEB),
        link!.note.isNotEmpty
            ? 'Revoked: ${link.note}'
            : 'Your verified link was revoked by an administrator.',
      ),
    };

    final canSubmit =
        status == null ||
        status == VolunteerLinkStatus.rejected ||
        status == VolunteerLinkStatus.revoked ||
        status == VolunteerLinkStatus.conflicting;

    return RegCard(
      children: [
        Row(
          children: [
            const Lucide('Check', size: 18, color: MqColors.ink),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Maatram Identity Verification',
                style: mqText(
                  size: 14,
                  weight: FontWeight.w800,
                  color: MqColors.ink,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge,
                style: mqText(
                  size: 11,
                  weight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          summary,
          style: mqText(size: 12.5, color: MqColors.muted, height: 1.45),
        ),
        if (link != null) ...[
          const SizedBox(height: 10),
          _row('Maatram ID', link.maatramId),
          if (link.volunteerName.isNotEmpty)
            _row('Roster Name', link.volunteerName),
          if (link.volunteerType.isNotEmpty)
            _row('Member Type', link.volunteerType),
          if (link.volunteerLocation.isNotEmpty)
            _row('Roster City', link.volunteerLocation),
          if (link.requestedAt.isNotEmpty) _row('Requested', link.requestedAt),
        ],
        if (canSubmit) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _idCtrl,
            enabled: !_linkBusy,
            textCapitalization: TextCapitalization.characters,
            decoration: regInputDecoration(
              context,
              hint: 'Maatram ID (e.g. MAA0012)',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _linkBusy ? null : _pickLinkProof,
            icon: const Lucide('Upload', size: 15, color: MqColors.ink),
            label: Text(
              _linkProof == null
                  ? 'Choose ID Proof (PDF / Image)'
                  : 'Selected: ${_linkProof!.name}',
              style: mqText(
                size: 12.5,
                weight: FontWeight.w700,
                color: MqColors.ink,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: MqColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          if (_linkError != null) ...[
            const SizedBox(height: 8),
            FormError(_linkError!),
          ],
          const SizedBox(height: 12),
          PrimaryButton(
            label: _linkBusy ? 'Submitting…' : 'Submit Verification Request',
            showArrow: !_linkBusy,
            onPressed: _linkBusy ? null : _submitVolunteerLink,
          ),
        ],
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

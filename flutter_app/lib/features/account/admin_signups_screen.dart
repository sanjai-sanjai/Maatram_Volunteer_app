import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend/auth_store.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/mq.dart';
import '../registration/reg_widgets.dart';
import 'account_ui.dart';

/// Admin review of real sign-ups waiting for ID verification.
class AdminSignupsScreen extends StatefulWidget {
  const AdminSignupsScreen({super.key});

  @override
  State<AdminSignupsScreen> createState() => _AdminSignupsScreenState();
}

class _AdminSignupsScreenState extends State<AdminSignupsScreen> {
  List<Profile>? _list;
  List<VolunteerLink>? _links;
  String? _error;
  String? _busyId;
  int? _busyLinkId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Profile>? list;
    List<VolunteerLink>? links;
    String? error;
    try {
      list = await AuthStore.I.pendingVolunteers();
      links = await AuthStore.I.volunteerLinkRequests();
    } catch (e) {
      error = accountError(e);
    }
    if (!mounted) return;
    setState(() {
      _list = list ?? _list;
      _links = links ?? _links;
      _error = error;
    });
  }

  Future<void> _openFile(String path) async {
    try {
      final url = Uri.parse(await AuthStore.I.fileUrl(path));
      final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showMessage(context, 'No app on this device can open the file.');
      }
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    }
  }

  Future<void> _review(Profile p, bool approve) async {
    var note = '';
    if (!approve) {
      final r = await showDialog<String>(
        context: context,
        builder: (_) => _RejectDialog(name: p.name),
      );
      if (r == null || !mounted) return;
      note = r;
    }
    setState(() => _busyId = p.id);
    try {
      await AuthStore.I.review(p.id, approve: approve, note: note);
      if (!mounted) return;
      showMessage(context, '${p.name} ${approve ? 'approved' : 'rejected'}.');
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reviewLink(VolunteerLink l, bool approve) async {
    var note = '';
    var confirmed = false;
    if (approve) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => _ConfirmIdentityDialog(link: l),
      );
      if (ok != true || !mounted) return;
      confirmed = true;
    } else {
      final r = await showDialog<String>(
        context: context,
        builder: (_) => _RejectDialog(
          name: l.maatramId,
          title: 'Reject ${l.maatramId}?',
          actionLabel: 'Reject',
        ),
      );
      if (r == null || !mounted) return;
      note = r;
    }
    setState(() => _busyLinkId = l.id);
    try {
      await AuthStore.I.reviewVolunteerLink(
        l.id,
        approve: approve,
        expectedRevision: l.revision,
        confirmedIdentity: confirmed,
        note: note,
      );
      if (!mounted) return;
      showMessage(
        context,
        '${l.maatramId} ${approve ? 'approved' : 'rejected'}.',
      );
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _busyLinkId = null);
    }
  }

  Future<void> _revokeLink(VolunteerLink l) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(
        name: l.maatramId,
        title: 'Revoke ${l.maatramId}?',
        actionLabel: 'Revoke',
        requireReason: true,
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;
    setState(() => _busyLinkId = l.id);
    try {
      await AuthStore.I.revokeVolunteerLink(
        l.id,
        reason: reason,
        expectedRevision: l.revision,
      );
      if (!mounted) return;
      showMessage(context, '${l.maatramId} revoked.');
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _busyLinkId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const TopNav(back: '/account'),
        const SizedBox(height: 18),
        const MqTitle(['New ', HlText('Sign-ups')]),
        MqSub(
          list == null
              ? (_error == null ? 'Loading…' : 'Could not load sign-ups.')
              : list.isEmpty
              ? 'No volunteers are waiting for verification.'
              : '${list.length} waiting for verification',
        ),
        if (_error != null) FormError(_error!),
        for (final p in list ?? const <Profile>[]) _card(p),
        const SizedBox(height: 22),
        const MqTitle(['Maatram ', HlText('Identity Links')]),
        MqSub(
          _links == null
              ? (_error == null
                    ? 'Loading…'
                    : 'Could not load identity link requests.')
              : _links!.isEmpty
              ? 'No Maatram ID verification requests yet.'
              : '${_links!.length} identity link request(s)',
        ),
        for (final l in _links ?? const <VolunteerLink>[]) _linkCard(l),
        const SizedBox(height: 16),
        PrimaryButton(label: 'Refresh', showArrow: false, onPressed: _load),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _linkCard(VolunteerLink l) {
    final busy = _busyId != null || _busyLinkId != null;
    final (badge, badgeColor, badgeBg) = switch (l.status) {
      VolunteerLinkStatus.pending => (
        'Pending',
        MqColors.gold,
        MqColors.yellowPale,
      ),
      VolunteerLinkStatus.conflicting => (
        'Conflicting',
        MqColors.error,
        const Color(0xFFFFEBEB),
      ),
      VolunteerLinkStatus.approved => (
        'Approved',
        MqColors.successDark,
        MqColors.successSoft,
      ),
      VolunteerLinkStatus.rejected => (
        'Rejected',
        MqColors.error,
        const Color(0xFFFFEBEB),
      ),
      VolunteerLinkStatus.revoked => (
        'Revoked',
        MqColors.error,
        const Color(0xFFFFEBEB),
      ),
    };
    final canReview =
        l.status == VolunteerLinkStatus.pending ||
        l.status == VolunteerLinkStatus.conflicting;

    return RegCard(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${l.maatramId} · ${l.profileName.isEmpty ? l.profileEmail : l.profileName}',
                style: mqText(size: 14.5, weight: FontWeight.w800),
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
        const SizedBox(height: 2),
        Text(
          '${l.profileEmail} · Profile ${l.profileVerification}',
          style: mqText(size: 12, color: MqColors.muted),
        ),
        if (l.volunteerName.isNotEmpty || l.volunteerType.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                if (l.volunteerName.isNotEmpty) l.volunteerName,
                if (l.volunteerType.isNotEmpty) l.volunteerType,
                if (l.volunteerLocation.isNotEmpty) l.volunteerLocation,
              ].join(' · '),
              style: mqText(size: 12.5, color: MqColors.text),
            ),
          ),
        if (l.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.note,
              style: mqText(size: 12, color: MqColors.muted),
            ),
          ),
        const SizedBox(height: 8),
        if (l.idDocPath != null && l.idDocPath!.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextLink(
              'View ID proof',
              onTap: () => _openFile(l.idDocPath!),
            ),
          )
        else
          Text(
            'No ID proof uploaded yet.',
            style: mqText(size: 12, color: MqColors.error),
          ),
        if (canReview) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => _reviewLink(l, false),
                  child: Text(
                    'Reject',
                    style: mqText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: MqColors.error,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  label: _busyLinkId == l.id ? 'Saving…' : 'Approve',
                  showArrow: false,
                  onPressed:
                      busy || l.idDocPath == null || l.idDocPath!.isEmpty
                      ? null
                      : () => _reviewLink(l, true),
                ),
              ),
            ],
          ),
        ] else if (l.status == VolunteerLinkStatus.approved) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: busy ? null : () => _revokeLink(l),
            child: Text(
              _busyLinkId == l.id ? 'Revoking…' : 'Revoke Verified Link',
              style: mqText(
                size: 13.5,
                weight: FontWeight.w700,
                color: MqColors.error,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(Profile p) {
    final busy = _busyId != null || _busyLinkId != null;
    return RegCard(
      children: [
        Text(
          p.name.isEmpty ? p.email : p.name,
          style: mqText(
            size: 16,
            weight: FontWeight.w800,
            color: MqColors.text,
          ),
        ),
        Text(
          [
            p.email,
            p.phone,
            p.status,
            p.location,
            p.availability,
          ].where((s) => s.isNotEmpty).join(' · '),
          style: mqText(size: 12, color: MqColors.navy, height: 1.5),
        ),
        if (p.motivation.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              p.motivation,
              style: mqText(size: 12, color: MqColors.text, height: 1.4),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, path) in [
              ('View ID proof', p.idDocPath),
              ('View photo', p.photoPath),
              ('Play voice note', p.voicePath),
            ])
              if (path != null) TextLink(label, onTap: () => _openFile(path)),
          ],
        ),
        if (p.idDocPath == null)
          Text(
            'No ID proof uploaded yet, so this profile cannot be approved.',
            style: mqText(size: 12, color: MqColors.error, height: 1.4),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : () => _review(p, false),
                child: Text(
                  'Reject',
                  style: mqText(
                    size: 14,
                    weight: FontWeight.w700,
                    color: MqColors.error,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PrimaryButton(
                label: _busyId == p.id ? 'Saving…' : 'Approve',
                showArrow: false,
                onPressed: busy || p.idDocPath == null
                    ? null
                    : () => _review(p, true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ConfirmIdentityDialog extends StatefulWidget {
  const _ConfirmIdentityDialog({required this.link});
  final VolunteerLink link;

  @override
  State<_ConfirmIdentityDialog> createState() => _ConfirmIdentityDialogState();
}

class _ConfirmIdentityDialogState extends State<_ConfirmIdentityDialog> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Confirm ${widget.link.maatramId} Verification?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Uploaded ID proof alone is not sufficient. Confirm that you independently verified this volunteer matches ${widget.link.maatramId}.',
          style: mqText(size: 13, color: MqColors.text),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _confirmed,
          onChanged: (v) => setState(() => _confirmed = v ?? false),
          title: Text(
            'I confirm independent identity verification is complete.',
            style: mqText(size: 12.5, weight: FontWeight.w600),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _confirmed ? () => Navigator.pop(context, true) : null,
        child: const Text('Confirm & Approve'),
      ),
    ],
  );
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({
    required this.name,
    this.title,
    this.actionLabel = 'Reject',
    this.requireReason = false,
  });
  final String name;
  final String? title;
  final String actionLabel;
  final bool requireReason;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title ?? 'Reject ${widget.name}?'),
    content: TextField(
      controller: _note,
      maxLength: 300,
      maxLines: 3,
      decoration: InputDecoration(
        hintText: widget.requireReason
            ? 'Reason (required)'
            : 'Reason (the volunteer will see this)',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () {
          final text = _note.text.trim();
          if (widget.requireReason && text.isEmpty) return;
          Navigator.pop(context, text);
        },
        child: Text(widget.actionLabel),
      ),
    ],
  );
}

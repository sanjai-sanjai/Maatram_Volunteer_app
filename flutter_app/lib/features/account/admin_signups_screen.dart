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
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Profile>? list;
    String? error;
    try {
      list = await AuthStore.I.pendingVolunteers();
    } catch (e) {
      error = accountError(e);
    }
    if (!mounted) return;
    setState(() {
      _list = list ?? _list;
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
        const SizedBox(height: 16),
        PrimaryButton(label: 'Refresh', showArrow: false, onPressed: _load),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _card(Profile p) {
    final busy = _busyId != null;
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

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.name});
  final String name;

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
    title: Text('Reject ${widget.name}?'),
    content: TextField(
      controller: _note,
      maxLength: 300,
      maxLines: 3,
      decoration: const InputDecoration(
        hintText: 'Reason (the volunteer will see this)',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _note.text.trim()),
        child: const Text('Reject'),
      ),
    ],
  );
}

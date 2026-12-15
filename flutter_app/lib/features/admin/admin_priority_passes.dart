import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart' show Json;
import '../account/account_ui.dart';
import 'admin_ui.dart';

/// Volunteers who finished a 3D adventure and want to do it for real.
class AdminPriorityPassesScreen extends StatefulWidget {
  const AdminPriorityPassesScreen({super.key});

  @override
  State<AdminPriorityPassesScreen> createState() =>
      _AdminPriorityPassesScreenState();
}

class _AdminPriorityPassesScreenState extends State<AdminPriorityPassesScreen> {
  static const _tabs = [
    ('registered', 'New'),
    ('contacted', 'Contacted'),
    ('closed', 'Closed'),
  ];

  List<Json>? _list;
  String? _error;
  String _tab = 'registered';
  int? _busy;

  @override
  void initState() {
    super.initState();
    if (Live.on) _load();
  }

  Future<void> _load() async {
    List<Json>? list;
    String? error;
    try {
      list = (await Live.I.call('admin_priority_passes') as List).cast<Json>();
    } catch (e) {
      error = accountError(e);
    }
    if (!mounted) return;
    setState(() {
      _list = list ?? _list;
      _error = error;
    });
  }

  Future<void> _set(Json p, String status) async {
    setState(() => _busy = p['id'] as int);
    final ok = await attempt(
      context,
      () => Live.I.call('admin_update_priority_pass', {
        'pass_id': p['id'],
        'status': status,
        'note': p['note'] ?? '',
      }),
    );
    if (ok) await _load();
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri) || !mounted) return;
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) showMessage(context, 'No app on this device can open this.');
  }

  @override
  Widget build(BuildContext context) {
    final all = _list ?? const <Json>[];
    final shown = [
      for (final p in all)
        if (p['status'] == _tab) p,
    ];
    return AdminFrame(
      children: [
        const PageHeader(
          title: 'Priority Pass',
          sub: 'Volunteers who want to do it in real life',
          back: '/admin',
        ),
        if (!Live.on)
          Text(
            'Sign in as an admin to see the requests.',
            style: adText(14, color: Ad.navy),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, label) in _tabs)
                Semantics(
                  button: true,
                  selected: _tab == id,
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = id),
                    child: AdChip(
                      '$label (${all.where((p) => p['status'] == id).length})',
                      tone: _tab == id ? ChipTone.yellow : ChipTone.gray,
                      fontSize: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_error != null)
            Text(_error!, style: adText(14, color: Ad.danger, height: 1.4)),
          if (_list == null && _error == null)
            Text('Loading…', style: adText(14, color: Ad.navy)),
          if (_list != null && shown.isEmpty)
            Text('Nothing here yet.', style: adText(14, color: Ad.navy)),
          for (final p in shown) _card(p),
          AdButton(label: 'Refresh', primary: false, onTap: _load),
        ],
      ],
    );
  }

  Widget _card(Json p) {
    final phone = '${p['phone'] ?? ''}', email = '${p['email'] ?? ''}';
    final busy = _busy != null;
    return AdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${p['name']}',
                  style: adText(17, weight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              AdChip('${p['activity']}'),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              '${p['ref']}',
              if (p['maatramId'] != null) '${p['maatramId']}',
              '${p['date']}',
              if ('${p['location']}'.isNotEmpty) '${p['location']}',
            ].join(' · '),
            style: adText(13, color: Ad.navy, height: 1.5),
          ),
          Text(
            'Learning score ${p['score']} of 100 (from the game, not checked)',
            style: adText(13, color: Ad.muted, height: 1.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (phone.isNotEmpty)
                AdButton(
                  label: 'Call',
                  icon: 'Phone',
                  expand: false,
                  minHeight: 44,
                  fontSize: 14,
                  primary: false,
                  onTap: () => _open(Uri(scheme: 'tel', path: phone)),
                ),
              if (email.isNotEmpty)
                AdButton(
                  label: 'Email',
                  icon: 'Mail',
                  expand: false,
                  minHeight: 44,
                  fontSize: 14,
                  primary: false,
                  onTap: () => _open(Uri(scheme: 'mailto', path: email)),
                ),
              if (p['status'] == 'registered')
                AdButton(
                  label: 'Mark contacted',
                  expand: false,
                  minHeight: 44,
                  fontSize: 14,
                  onTap: busy ? null : () => _set(p, 'contacted'),
                ),
              if (p['status'] != 'closed')
                AdButton(
                  label: 'Close',
                  expand: false,
                  minHeight: 44,
                  fontSize: 14,
                  primary: false,
                  onTap: busy ? null : () => _set(p, 'closed'),
                )
              else
                AdButton(
                  label: 'Open again',
                  expand: false,
                  minHeight: 44,
                  fontSize: 14,
                  primary: false,
                  onTap: busy ? null : () => _set(p, 'registered'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

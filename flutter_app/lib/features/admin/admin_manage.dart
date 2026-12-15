import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/admin_state.dart';
import '../../shared/icons/lucide.dart';
import '../account/account_ui.dart';
import 'admin_ui.dart';

/// Port of `src/routes/admin.manage.$section.tsx`.
///
/// `reports`, `volunteers` and `communities` redirect in the router like the
/// React `beforeLoad`; unknown sections fall through to the not-found page.
const adminManageSections = {
  'events': (
    'Events & Registrations',
    'Track registrations for every opportunity.',
    'Events',
  ),
  'pending': ('Pending Actions', 'Items waiting for your review.', 'Home'),
};

class AdminManageScreen extends StatefulWidget {
  const AdminManageScreen({super.key, required this.section, this.item});
  final String section;

  /// React used `#id` anchors on the pending list; passed as `?item=`.
  final String? item;

  @override
  State<AdminManageScreen> createState() => _AdminManageScreenState();
}

class _AdminManageScreenState extends State<AdminManageScreen> {
  final Set<String> _done = {};
  final Map<String, GlobalKey> _keys = {};

  @override
  void initState() {
    super.initState();
    if (widget.item != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[widget.item]?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 300),
            alignment: 0.2,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = adminManageSections[widget.section]!;
    final events = context.watch<AdminState>().events;
    return AdminFrame(
      nav: s.$3,
      children: [
        PageHeader(back: '/admin', title: s.$1, sub: s.$2),
        if (widget.section == 'events')
          for (final e in events) _eventRow(e),
        if (widget.section == 'events' && events.isEmpty)
          AdCard(
            padding: const EdgeInsets.all(18),
            child: Text(
              'No events yet. Create an opportunity to get started.',
              style: adText(14, color: Ad.navy),
            ),
          ),
        if (widget.section == 'pending')
          AdCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                for (final (i, p) in jsonList(
                  MockData.I.admin['pendingActions'],
                ).indexed)
                  Container(
                    key: _keys.putIfAbsent(p['id'] as String, GlobalKey.new),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: widget.item == p['id'] ? Ad.cream : null,
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: Ad.border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p['title']}',
                                style: adText(15, weight: FontWeight.w700),
                              ),
                              Text(
                                '${p['sub']}',
                                style: adText(13, color: Ad.navy),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (_done.contains(p['id']))
                          const AdChip(
                            'Reviewed',
                            tone: ChipTone.green,
                            icon: 'Check',
                          )
                        else ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Ad.yellowSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${p['count']}',
                              style: adText(14, weight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 12),
                          AdButton(
                            label: Live.on ? 'Review' : 'Mark reviewed',
                            minHeight: 40,
                            fontSize: 13,
                            expand: false,
                            onTap: () => Live.on
                                ? _review(p['id'] as String)
                                : setState(() => _done.add(p['id'] as String)),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Opens the community with the most items of this kind waiting.
  void _review(String kind) {
    if (kind == 'profiles') return navTo(context, '/admin/signups');
    int waiting(Json c) => switch (kind) {
      'proofs' => (c['pendingProofs'] as num).toInt(),
      'funds' => (c['pendingFunds'] as num).toInt(),
      _ => c['eventStatus'] == 'Live' ? 1 : 0,
    };
    final all = [...jsonList(MockData.I.community['mockAdminCommunities'])]
      ..sort((a, b) => waiting(b).compareTo(waiting(a)));
    if (all.isEmpty || waiting(all.first) == 0) {
      showMessage(context, 'Nothing is waiting here right now.');
      return;
    }
    navTo(context, '/admin/community/${all.first['id']}?view=$kind');
  }

  Future<void> _cancel(AdminEvent e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this event?'),
        content: Text(
          '${e.name} will be removed and everyone registered or waiting will be told.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep event'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Cancel event',
              style: TextStyle(color: Ad.danger),
            ),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await attempt(
      context,
      () => Live.I.change('admin_cancel_event', {'event_id': e.id}),
    );
    if (ok && mounted) showMessage(context, '${e.name} was cancelled.');
  }

  Widget _eventRow(AdminEvent e) {
    final p = fillPercent(e.registered, e.needed);
    final statusTone = e.status == 'Completed'
        ? ChipTone.gray
        : e.status == 'Upcoming'
        ? ChipTone.blue
        : ChipTone.green;
    return AdCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: adImage(e.image, width: 76, height: 76),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    AdChip(e.category, tone: categoryTone(e.category)),
                    AdChip(e.status, tone: statusTone),
                  ],
                ),
                const SizedBox(height: 4),
                Text(e.name, style: adText(16, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Lucide('UsersRound', size: 15, color: Ad.navy),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${e.registered} / ${e.needed} registered · ${e.needed - e.registered} slots open',
                        style: adText(13, color: Ad.navy),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: AdProgress(value: p)),
                    const SizedBox(width: 8),
                    Text('$p%', style: adText(13, weight: FontWeight.w600)),
                  ],
                ),
                if (e.status != 'Completed') ...[
                  const SizedBox(height: 4),
                  if (Live.on && e.status == 'Upcoming')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: InkWell(
                        onTap: () => _cancel(e),
                        child: Text(
                          'Cancel event',
                          style: adText(
                            14,
                            weight: FontWeight.w600,
                            color: Ad.danger,
                          ),
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: () => navTo(
                      context,
                      '/admin/pulse/targeting?event=${Uri.encodeQueryComponent(e.id)}',
                    ),
                    child: Text(
                      'Fill remaining slots →',
                      style: adText(
                        14,
                        weight: FontWeight.w600,
                        color: Ad.gold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

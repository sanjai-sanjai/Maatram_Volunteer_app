import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/admin_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../impact/impact_screen.dart' show formatEnIn;
import '../account/account_ui.dart';
import 'admin_ui.dart';
import '../../shared/widgets/floating_panel.dart';

/// Ports of `admin.pulse.index.tsx`, `admin.pulse.targeting.tsx` and
/// `admin.pulse.success.tsx`.

const _tabs = ['All Events', 'Ongoing', 'Upcoming', 'Completed'];

ChipTone _statusTone(String s) => switch (s) {
  'Upcoming' => ChipTone.blue,
  'Completed' => ChipTone.gray,
  _ => ChipTone.green,
};

/// `.ad-banner`
class AdBanner extends StatelessWidget {
  const AdBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.art,
  });
  final String icon, title, text, art;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Ad.cream,
      border: Border.all(color: const Color(0xFFF2E6C4)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 100, 16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Ad.yellow,
                  shape: BoxShape.circle,
                ),
                child: Center(child: Lucide(icon, size: 21, color: Ad.ink)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: adText(17, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(text, style: adText(13, color: Ad.navy)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 6,
          top: 0,
          bottom: 0,
          child: Center(
            child: ExcludeSemantics(
              child: Image.asset(
                art,
                width: 92,
                height: 92,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

// ===================================================================== index

class PulseScreen extends StatefulWidget {
  const PulseScreen({super.key});

  @override
  State<PulseScreen> createState() => _PulseScreenState();
}

class _PulseScreenState extends State<PulseScreen> {
  String _tab = 'All Events';
  String _q = '';
  bool _filterOpen = false;
  final List<String> _cats = [];
  String? _menu;

  void _go(String id) => navTo(
    context,
    '/admin/pulse/targeting?event=${Uri.encodeQueryComponent(id)}',
  );

  @override
  Widget build(BuildContext context) {
    final events = context.watch<AdminState>().events;
    final live = events.where((e) => e.status == 'Live').length;
    int withStatus(String s) => events.where((e) => e.status == s).length;
    final counts = Live.on
        ? {
            'All Events': events.length,
            for (final t in _tabs.skip(1)) t: withStatus(t),
          }
        : {
            'All Events': 12 + live,
            'Ongoing': 5 + live,
            'Upcoming': 4,
            'Completed': 3,
          };
    final s = _q.trim().toLowerCase();
    final list = events.where((e) {
      final st = e.status == 'Live' ? 'Ongoing' : e.status;
      if (_tab != 'All Events' && st != _tab) return false;
      if (_cats.isNotEmpty && !_cats.contains(e.category)) return false;
      return s.isEmpty ||
          [
            e.name,
            e.location,
            e.category,
            ...e.tags,
          ].any((v) => v.toLowerCase().contains(s));
    }).toList();
    final narrow = MediaQuery.sizeOf(context).width <= 460;

    return AdminFrame(
      nav: 'Events',
      children: [
        const PageHeader(
          back: '/admin',
          icon: Lucide('Radio', size: 26, color: Ad.ink),
          title: 'Pulse – Event Broadcasting',
          sub:
              'Select an event and start sending announcements to the right volunteers.',
        ),
        const AdBanner(
          icon: 'Radio',
          title: 'Smart Event Broadcasting',
          text:
              'Choose an event below to send targeted announcements and invite volunteers to join.',
          art: 'assets/src/admin/megaphone-success.png',
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final t in _tabs) ...[
                if (t != _tabs.first) const SizedBox(width: 8),
                Semantics(
                  selected: _tab == t,
                  button: true,
                  child: Material(
                    color: _tab == t ? Ad.yellow : Colors.white,
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: _tab == t ? Ad.yellow : Ad.border,
                      ),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => setState(() => _tab = t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Text(
                          '$t (${counts[t]})',
                          style: adText(
                            13,
                            weight: FontWeight.w600,
                            color: _tab == t ? Ad.ink : Ad.navy,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 50,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: Ad.border),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Lucide('Search', size: 20, color: Ad.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            label: 'Search events',
                            child: TextField(
                              onChanged: (v) => setState(() => _q = v),
                              style: adText(14),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                hintText:
                                    'Search events by name, location or tag...',
                                hintStyle: adText(14, color: Ad.muted),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: 'Filter events',
                  expanded: _filterOpen,
                  child: GestureDetector(
                    onTap: () => setState(() => _filterOpen = !_filterOpen),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: _cats.isNotEmpty
                                ? Ad.yellowSoft
                                : Colors.white,
                            border: Border.all(
                              color: _cats.isNotEmpty ? Ad.yellow : Ad.border,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Center(
                            child: Lucide(
                              'SlidersHorizontal',
                              size: 22,
                              color: Ad.ink,
                            ),
                          ),
                        ),
                        if (_cats.isNotEmpty)
                          Positioned(
                            top: -6,
                            right: -6,
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Ad.ink,
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  '${_cats.length}',
                                  style: adText(
                                    11,
                                    weight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_filterOpen)
              FloatingPanel(
                child: Semantics(
                  label: 'Filter by category',
                  container: true,
                  child: Container(
                    width: 240,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Ad.border),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Category',
                                style: adText(14, weight: FontWeight.w700),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(_cats.clear),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Text(
                                  'Clear',
                                  style: adText(
                                    14,
                                    weight: FontWeight.w600,
                                    color: Ad.gold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        for (final c
                            in (MockData.I.admin['eventTypes'] as List)
                                .cast<String>())
                          InkWell(
                            onTap: () => setState(
                              () => _cats.contains(c)
                                  ? _cats.remove(c)
                                  : _cats.add(c),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: Checkbox(
                                      value: _cats.contains(c),
                                      activeColor: Ad.yellowDeep,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      onChanged: (_) => setState(
                                        () => _cats.contains(c)
                                            ? _cats.remove(c)
                                            : _cats.add(c),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(c, style: adText(14))),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        AdButton(
                          label: 'Apply',
                          minHeight: 40,
                          fontSize: 13,
                          onTap: () => setState(() => _filterOpen = false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (final e in list) _eventCard(e, narrow),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No events match your search or filters.',
              textAlign: TextAlign.center,
              style: adText(14, color: Ad.muted),
            ),
          ),
      ],
    );
  }

  Widget _eventCard(AdminEvent e, bool narrow) {
    final pct = fillPercent(e.registered, e.needed);
    Widget meta(String icon, Widget text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Lucide(icon, size: 15, color: Ad.navy),
          const SizedBox(width: 6),
          Expanded(child: text),
        ],
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            AdChip(e.category, tone: categoryTone(e.category)),
            AdChip(e.status, tone: _statusTone(e.status)),
          ],
        ),
        const SizedBox(height: 4),
        Text(e.name, style: adText(16, weight: FontWeight.w700)),
        meta('CalendarDays', Text(e.date, style: adText(13, color: Ad.navy))),
        meta('MapPin', Text(e.location, style: adText(13, color: Ad.navy))),
        meta(
          'UsersRound',
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${e.registered}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Ad.ink,
                  ),
                ),
                TextSpan(text: ' / ${e.needed} Volunteers'),
              ],
            ),
            style: adText(13, color: Ad.navy),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: AdProgress(value: pct)),
            const SizedBox(width: 8),
            Text('$pct% Filled', style: adText(13, weight: FontWeight.w600)),
          ],
        ),
      ],
    );
    final kebab = IconButton(
      tooltip: 'More options for ${e.name}',
      visualDensity: VisualDensity.compact,
      onPressed: () => setState(() => _menu = _menu == e.id ? null : e.id),
      icon: const Lucide('EllipsisVertical', size: 22, color: Ad.muted),
    );
    final start = AdButton(
      label: 'Start Broadcasting',
      icon: 'Megaphone',
      minHeight: 40,
      fontSize: 13,
      expand: narrow,
      onTap: e.status == 'Completed' ? null : () => _go(e.id),
    );
    final menu = _menu == e.id
        ? Container(
            width: 190,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Ad.border),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (label, action) in [
                  ('Start broadcasting', () => _go(e.id)),
                  (
                    'Track registrations',
                    () => navTo(context, '/admin/manage/events'),
                  ),
                  ('Close', () => setState(() => _menu = null)),
                ])
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: action,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        label,
                        style: adText(14, weight: FontWeight.w500),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : null;

    return AdCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 120),
                    child: adImage(e.image, width: narrow ? 84 : 96),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: body),
                if (!narrow) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [kebab, start],
                  ),
                ],
              ],
            ),
          ),
          if (narrow) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: start),
                kebab,
              ],
            ),
          ],
          if (menu != null)
            FloatingPanel(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: menu,
              ),
            ),
        ],
      ),
    );
  }
}

// ===================================================================== targeting

class PulseTargetingScreen extends StatefulWidget {
  const PulseTargetingScreen({super.key, required this.eventId});
  final String eventId;

  @override
  State<PulseTargetingScreen> createState() => _PulseTargetingScreenState();
}

class _PulseTargetingScreenState extends State<PulseTargetingScreen> {
  int _tier = 1;
  bool _sending = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_error.isNotEmpty) setState(() => _error = '');
    try {
      await context.read<AdminState>().loadAudience(widget.eventId);
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    }
  }

  Future<void> _send(AdminEvent ev) async {
    if (Live.on) {
      if (_sending) return;
      setState(() => _sending = true);
      final ok = await attempt(
        context,
        () => context.read<AdminState>().broadcast(ev.id, _tier),
      );
      if (!mounted) return;
      setState(() => _sending = false);
      if (!ok) return;
    }
    navReplace(
      context,
      '/admin/pulse/success?event=${Uri.encodeQueryComponent(ev.id)}&tier=$_tier',
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final ev = admin.eventById(widget.eventId);
    final audience = admin.audienceOf(ev.id);
    if (audience == null) {
      return AdminFrame(
        children: [
          const PageHeader(
            back: '/admin/pulse',
            icon: Lucide('Megaphone', size: 26, color: Ad.ink),
            title: 'Smart Volunteering Announcement',
            sub: 'Reach the right volunteers, faster and smarter.',
          ),
          if (_error.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                child: CircularProgressIndicator(color: Ad.yellowDeep),
              ),
            )
          else ...[
            Text(
              _error,
              textAlign: TextAlign.center,
              style: adText(14, color: Ad.danger),
            ),
            AdButton(label: 'Try again', onTap: _load),
          ],
        ],
      );
    }
    final count = recipientsFor(audience, _tier);
    final m = audience['matchingInsights'] as Json;
    final reachable = [
      for (final t in jsonList(audience['audienceTiers']))
        if (t['tier'] == _tier) t['reachable'],
    ].first;
    final insights = [
      (
        'Location Match',
        'Volunteers in or near ${Live.on ? ev.location : 'Chennai'}',
        m['location'],
        'MapPin',
        false,
      ),
      (
        'Similar Event Experience',
        'Attended similar events',
        m['experience'],
        'UsersRound',
        false,
      ),
      (
        'Availability Match',
        'Available on ${Live.on ? ev.date : 'Nov 02, 2026'}',
        m['availability'],
        'CalendarCheck',
        false,
      ),
      (
        'Overall Relevance',
        (m['relevance'] as num) >= 70
            ? 'High chance of interest'
            : 'Share of people in Tier 1 or 2',
        m['relevance'],
        'Target',
        true,
      ),
    ];
    final two = MediaQuery.sizeOf(context).width <= 460;

    Widget insight((String, String, Object?, String, bool) i) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: i.$5 ? Ad.greenSoft : Colors.white,
        border: Border.all(color: i.$5 ? const Color(0xFFBFE9C4) : Ad.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: i.$5 ? Colors.white : Ad.yellowSoft,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Lucide(
                i.$4,
                size: 21,
                color: i.$5 ? Ad.greenDark : Ad.ink,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            i.$1,
            textAlign: TextAlign.center,
            style: adText(12, weight: FontWeight.w700, height: 1.25),
          ),
          const SizedBox(height: 4),
          Text(
            i.$2,
            textAlign: TextAlign.center,
            style: adText(11, color: Ad.muted, height: 1.25),
          ),
          const SizedBox(height: 4),
          Text(
            '${i.$3}%',
            style: adText(
              20,
              weight: FontWeight.w700,
              color: i.$5 ? Ad.greenDark : Ad.ink,
            ),
          ),
        ],
      ),
    );

    return AdminFrame(
      children: [
        const PageHeader(
          back: '/admin/pulse',
          icon: Lucide('Megaphone', size: 26, color: Ad.ink),
          title: 'Smart Volunteering Announcement',
          sub: 'Reach the right volunteers, faster and smarter.',
        ),
        const AdBanner(
          icon: 'Sparkles',
          title: 'AI-Powered Volunteer Targeting',
          text:
              'Volunteers are grouped by location, past participation and availability.',
          art: 'assets/src/admin/target.png',
        ),
        EventSummaryCard(
          name: ev.name,
          category: ev.category,
          fullLocation: ev.fullLocation,
          date: ev.date,
          time: ev.time,
          needed: ev.needed,
          image: ev.image,
        ),
        AdCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Ad.yellow,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Lucide('Sparkles', size: 20, color: Ad.yellowDeep),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Matching Insights',
                      style: adText(18, weight: FontWeight.w700),
                    ),
                  ),
                  const Lucide('Info', size: 18, color: Ad.muted),
                ],
              ),
              const SizedBox(height: 14),
              if (two)
                Column(
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: insight(insights[0])),
                          const SizedBox(width: 8),
                          Expanded(child: insight(insights[1])),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: insight(insights[2])),
                          const SizedBox(width: 8),
                          Expanded(child: insight(insights[3])),
                        ],
                      ),
                    ),
                  ],
                )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (n, i) in insights.indexed) ...[
                        if (n > 0) const SizedBox(width: 8),
                        Expanded(child: insight(i)),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        AdCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Ad.yellow,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Lucide('UserRoundCheck', size: 20, color: Ad.ink),
                      const SizedBox(width: 6),
                      Text(
                        'Select Audience Tier',
                        style: adText(18, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                  AdChip(
                    'Total Matches: ${formatEnIn(totalMatches(audience))}',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Semantics(
                label: 'Audience tier',
                container: true,
                child: Column(
                  children: [
                    for (final t in jsonList(audience['audienceTiers'])) ...[
                      if (t['tier'] != 1) const SizedBox(height: 10),
                      _tierTile(
                        (t['tier'] as num).toInt(),
                        t['label'] as String,
                        (t['count'] as num).toInt(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Ad.cream,
              border: Border.all(color: const Color(0xFFF2E6C4)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Ad.yellow,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Lucide('CircleCheck', size: 21, color: Ad.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'You are about to send an announcement to ',
                        ),
                        TextSpan(
                          text: '${formatEnIn(count)} volunteers (Tier $_tier)',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Ad.ink,
                          ),
                        ),
                        const TextSpan(text: ' for '),
                        TextSpan(
                          text: ev.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Ad.ink,
                          ),
                        ),
                        const TextSpan(text: '.'),
                        if (reachable != null)
                          TextSpan(
                            text:
                                ' $reachable of them have signed in to the app and will receive it.',
                          ),
                      ],
                    ),
                    style: adText(14, color: Ad.navy),
                  ),
                ),
              ],
            ),
          ),
        ),
        AdButton(
          label: _sending ? 'Sending…' : 'Send Announcement',
          icon: 'Send',
          minHeight: 54,
          fontSize: 15,
          onTap: _sending ? null : () => _send(ev),
        ),
      ],
    );
  }

  Widget _tierTile(int tier, String label, int count) {
    final on = _tier == tier;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      child: Material(
        color: on ? const Color(0xFFF5FDF6) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: on ? Ad.green : Ad.border, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _tier = tier),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: on ? Ad.green : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: on ? Ad.green : Ad.border,
                      width: 2,
                    ),
                  ),
                  child: on
                      ? const Center(
                          child: Lucide('Check', size: 16, color: Colors.white),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tier $tier',
                        style: adText(15, weight: FontWeight.w700),
                      ),
                      Text(label, style: adText(12, color: Ad.navy)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatEnIn(count),
                      style: adText(
                        20,
                        weight: FontWeight.w700,
                        color: on ? Ad.greenDark : Ad.ink,
                      ),
                    ),
                    Text('Volunteers', style: adText(12, color: Ad.muted)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ===================================================================== success

class PulseSuccessScreen extends StatefulWidget {
  const PulseSuccessScreen({
    super.key,
    required this.eventId,
    required this.tier,
  });
  final String eventId;
  final int tier;

  @override
  State<PulseSuccessScreen> createState() => _PulseSuccessScreenState();
}

class _PulseSuccessScreenState extends State<PulseSuccessScreen>
    with SingleTickerProviderStateMixin {
  int _pct = 0;
  Timer? _timer;
  bool _recorded = false;
  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 70), (t) {
      setState(() => _pct = (_pct + 4).clamp(0, 100));
      if (_pct >= 100) {
        t.cancel();
        _fly.stop();
        if (!_recorded) {
          _recorded = true;
          // A real announcement was already sent before this screen opened.
          if (!Live.on) {
            final admin = context.read<AdminState>();
            admin.broadcast(admin.eventById(widget.eventId).id, widget.tier);
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final ev = admin.eventById(widget.eventId);
    final sent = Live.on
        ? admin.sent
              .where((s) => s.eventId == ev.id && s.tier == widget.tier)
              .firstOrNull
        : null;
    final count = Live.on
        ? (sent?.delivered ?? 0)
        : recipientsFor(admin.audienceOf(ev.id), widget.tier);
    final done = _pct >= 100;
    Widget portrait(int i) => Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: Ad.shadow,
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/src/admin/volunteer-portrait-0$i.jpg',
              fit: BoxFit.cover,
            ),
          ),
        ),
        Positioned(
          right: -4,
          bottom: -2,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: done ? Ad.green : Ad.border,
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Lucide('Check', size: 12, color: Colors.white),
            ),
          ),
        ),
      ],
    );

    return AdminFrame(
      gradient: const RadialGradient(
        center: Alignment(0, -0.64),
        radius: 1.1,
        colors: [Ad.cream, Colors.white],
        stops: [0, 0.55],
      ),
      children: [
        const Row(children: [AdminBack(to: '/admin/pulse')]),
        SizedBox(
          height: 260,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(left: w * 0.08, top: 18, child: portrait(1)),
                  Positioned(right: w * 0.08, top: 18, child: portrait(2)),
                  Positioned(left: w * 0.04, bottom: 30, child: portrait(3)),
                  Positioned(right: w * 0.04, bottom: 30, child: portrait(4)),
                  Container(
                    width: 140,
                    height: 230,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: const Color(0xFF1B1D26),
                        width: 6,
                      ),
                      boxShadow: [cssShadow(0, 16, 34, rgba(16, 17, 22, 0.18))],
                    ),
                    child: Stack(
                      children: [
                        Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            width: 46,
                            height: 8,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B1D26),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedBuilder(
                                animation: _fly,
                                builder: (context, child) =>
                                    Transform.translate(
                                      offset: done
                                          ? Offset.zero
                                          : Offset(
                                              6 *
                                                  Curves.easeInOut.transform(
                                                    _fly.value,
                                                  ),
                                              -6 *
                                                  Curves.easeInOut.transform(
                                                    _fly.value,
                                                  ),
                                            ),
                                      child: Transform.rotate(
                                        angle: done
                                            ? 0
                                            : -0.1047 *
                                                  Curves.easeInOut.transform(
                                                    _fly.value,
                                                  ),
                                        child: child,
                                      ),
                                    ),
                                child: const Lucide(
                                  'Send',
                                  size: 54,
                                  color: Ad.yellowDeep,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                done
                                    ? 'Announcement Sent'
                                    : 'Sending Announcement...',
                                textAlign: TextAlign.center,
                                style: adText(13, weight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdProgress(value: _pct, height: 10),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Sending to ${formatEnIn(count)} volunteers...',
                    style: adText(14, color: Ad.navy),
                  ),
                ),
                Text(
                  '$_pct%',
                  style: adText(
                    14,
                    weight: FontWeight.w700,
                    color: Ad.greenDark,
                  ),
                ),
              ],
            ),
          ],
        ),
        if (done) ...[
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Ad.green,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Lucide('CircleCheck', size: 34, color: Colors.white),
              ),
            ),
          ),
          Text(
            'Announcement Sent Successfully! 🎉',
            textAlign: TextAlign.center,
            style: adText(26, weight: FontWeight.w700, letterSpacingEm: -0.02),
          ),
          Transform.translate(
            offset: const Offset(0, -6),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Your volunteering opportunity has been shared with ',
                  ),
                  TextSpan(
                    text: formatEnIn(count),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Ad.ink,
                    ),
                  ),
                  TextSpan(
                    text: sent == null
                        ? ' selected volunteers (Tier ${widget.tier}).'
                        : ' of ${formatEnIn(sent.count)} Tier ${widget.tier} volunteers. The others have not signed in to the app yet.',
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: adText(15, color: Ad.navy),
            ),
          ),
          AdCard(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: adImage(ev.image, width: 84, height: 84),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: 140,
                    maxWidth: MediaQuery.sizeOf(context).width - 150,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AdChip(ev.category, tone: categoryTone(ev.category)),
                      const SizedBox(height: 4),
                      Text(ev.name, style: adText(16, weight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Lucide(
                            'CalendarDays',
                            size: 15,
                            color: Ad.navy,
                          ),
                          const SizedBox(width: 6),
                          Text(ev.date, style: adText(13, color: Ad.navy)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Lucide('MapPin', size: 15, color: Ad.navy),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              ev.fullLocation,
                              style: adText(13, color: Ad.navy),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const AdChip(
                        'Announcement Sent',
                        tone: ChipTone.green,
                        icon: 'CircleCheck',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Ad.cream,
              border: Border.all(color: const Color(0xFFF2E6C4)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'What’s Next?',
                  style: adText(17, weight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (n, (icon, text)) in const [
                      ('Bell', 'Volunteers will receive a notification.'),
                      (
                        'ClipboardList',
                        'They can view the event and register.',
                      ),
                      (
                        'UsersRound',
                        'Track registrations and fill remaining slots.',
                      ),
                    ].indexed) ...[
                      if (n > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: Ad.shadow,
                              ),
                              child: Center(
                                child: Lucide(icon, size: 20, color: Ad.ink),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              text,
                              textAlign: TextAlign.center,
                              style: adText(13, color: Ad.navy),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                flex: 10,
                child: AdButton(
                  label: 'View Community',
                  icon: 'UsersRound',
                  primary: false,
                  minHeight: 54,
                  fontSize: 15,
                  onTap: () => navTo(context, '/admin/manage/communities'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 13,
                child: AdButton(
                  label: 'Track Registrations',
                  icon: 'ClipboardList',
                  minHeight: 54,
                  fontSize: 15,
                  onTap: () => navTo(context, '/admin/manage/events'),
                ),
              ),
            ],
          ),
        ] else
          Semantics(
            liveRegion: true,
            child: Text(
              'Delivering your announcement to Tier ${widget.tier} volunteers…',
              textAlign: TextAlign.center,
              style: adText(15, color: Ad.navy),
            ),
          ),
      ],
    );
  }
}

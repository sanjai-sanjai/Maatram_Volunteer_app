import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/services/guide_pdf.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../../core/backend/auth_store.dart' show accountError;
import '../dashboard/sangamam_card.dart';
import '../opportunities/opportunity_screens.dart';

/// Port of `community-screens.tsx`.

Json getCommunity(String id) {
  final all = MockData.I.additionalCommunities;
  for (final c in all) {
    if (c['id'] == id) return c;
  }
  if (Live.on) {
    return {
      'id': id,
      'name': 'Community not available',
      'category': '',
      'members': 0,
      'active': '',
      'photo': 'planting',
      'eventId': id,
    };
  }
  final low = id.toLowerCase();
  if (low == 'physical-verification' ||
      low == 'bgv' ||
      low.contains('physical') ||
      low.contains('verification') ||
      low.startsWith('pv-')) {
    for (final c in all) {
      if (c['id'] == 'physical-verification') return c;
    }
  }
  return all.first;
}

/// The older sample events share one text; real events and Sangamam bring
/// their own.
bool _ownText(Json op) => Live.on || op['guide'] != null;

/// Runs `state.resetAttendance()` once after the first frame (React `useEffect([], …)`).
mixin _ResetAttendanceOnMount<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MaatramState>().resetAttendance();
    });
  }
}

// ---------------------------------------------------------------------------
// My Communities
// ---------------------------------------------------------------------------

class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key});

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen>
    with _ResetAttendanceOnMount {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final joined = context.watch<MaatramState>().joined;
    final narrow = MediaQuery.sizeOf(context).width <= 370;
    final me = MockData.I.student;
    final name = Live.on ? me['name'] as String : 'Sanjai R';
    final list = MockData.I.additionalCommunities
        .where(
          (c) => (c['name'] as String).toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();

    Widget stat(String icon, String value, String label, bool last) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: last
            ? null
            : const BoxDecoration(
                border: Border(right: BorderSide(color: MqColors.divider)),
              ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Lucide(icon, size: 18, color: MqColors.ink),
                const SizedBox(width: 4),
                Text(
                  value,
                  softWrap: false,
                  style: mqText(
                    size: 15,
                    weight: FontWeight.w700,
                    color: MqColors.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: mqText(size: 9, height: 1.15, color: MqColors.ink),
            ),
          ],
        ),
      ),
    );

    return MaPage(
      active: 'Community',
      children: [
        const MaHeader(),
        const MaHeading(
          title: 'My Communities',
          subtitle: 'All communities you’ve joined as a volunteer',
        ),
        Container(
          margin: const EdgeInsets.only(top: 5, bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MqColors.cream,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: MqColors.yellowPale),
            boxShadow: MqShadows.sm,
          ),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  a(
                    Live.on
                        ? 'dashboard/avatar-generic.png'
                        : 'dashboard/student-avatar.jpg',
                  ),
                  width: 84,
                  height: 84,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.6),
                  semanticLabel: name,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: mqText(
                        size: 18,
                        weight: FontWeight.w800,
                        height: 1.2,
                        color: MqColors.ink,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3, bottom: 10),
                      child: Text(
                        Live.on
                            ? '${me['category']} · ${me['college']}'
                            : 'Maatram Student · 3rd Year, Mechatronics',
                        style: mqText(size: 10, color: MqColors.ink),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        stat(
                          'Users',
                          '${(Live.on ? 0 : 4) + joined.length}',
                          'Communities\nJoined',
                          false,
                        ),
                        stat(
                          'CalendarDays',
                          Live.on
                              ? '${MockData.I.dashboard['contributed']}'
                              : '7',
                          'Events\nContributed',
                          false,
                        ),
                        stat(
                          'Sprout',
                          Live.on
                              ? '${MockData.I.dashboard['volunteerHours']} hrs'
                              : '16 hrs',
                          'Total\nService',
                          true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          height: 36,
          margin: const EdgeInsets.only(top: 1, bottom: 20),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: MqColors.border),
            borderRadius: BorderRadius.circular(30),
            boxShadow: MqShadows.xs,
          ),
          child: Row(
            children: [
              const Lucide('Search', size: 18, color: MqColors.ink),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: mqText(size: 11, color: MqColors.ink),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Search your communities…',
                    hintStyle: mqText(size: 11, color: MqColors.subtle),
                  ),
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const SizedBox(height: 11),
          _CommunityCard(c: list[i], narrow: narrow),
        ],
      ],
    );
  }
}

class _CommunityCard extends StatelessWidget {
  const _CommunityCard({required this.c, required this.narrow});
  final Json c;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final activeToday = c['active'] == 'Active Today';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => navTo(context, '/community/${c['id']}/chat'),
        child: Ink(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: MqColors.borderSoft),
            borderRadius: BorderRadius.circular(16),
            boxShadow: MqShadows.xs,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              return Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: EventPhoto(
                      c['photo'] as String,
                      width: (box.maxWidth - 20 - 26) * 0.26,
                      height: 69,
                      fit: BoxFit.cover,
                      semanticLabel: c['name'] as String,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c['name'] as String,
                          style: mqText(
                            size: narrow ? 12 : 14,
                            weight: FontWeight.w800,
                            height: 1.2,
                            color: MqColors.ink,
                          ),
                        ),
                        MaCategory(c['category'] as String),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Lucide(
                              'Users',
                              size: 15,
                              color: MqColors.ink,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${c['members']} Members ',
                              style: mqText(
                                size: narrow ? 8 : 9,
                                color: MqColors.ink,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.only(left: 5),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    left: BorderSide(color: MqColors.divider),
                                  ),
                                ),
                                child: Text(
                                  '● ${c['active']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mqText(
                                    size: narrow ? 7 : 8,
                                    color: activeToday
                                        ? MqColors.successDark
                                        : MqColors.muted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 26,
                    height: 26,
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: MqColors.yellowPale,
                      shape: BoxShape.circle,
                    ),
                    child: const Lucide(
                      'ArrowRight',
                      size: 18,
                      color: MqColors.ink,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Community overview
// ---------------------------------------------------------------------------

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.id});
  final String id;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with _ResetAttendanceOnMount {
  String _tab = 'Overview';
  bool _menu = false;
  String _notice = '';
  List<(String, String, String)> _members = const [];

  @override
  void initState() {
    super.initState();
    if (Live.on) _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final rows = await Live.I.call('community_members', {
        'community_id': widget.id,
      });
      if (!mounted) return;
      setState(
        () => _members = [
          for (final m in jsonList(rows))
            ('${m['name']}${m['me'] == true ? ' (You)' : ''}', m['role'], ''),
        ],
      );
    } catch (e) {
      if (mounted) setState(() => _notice = accountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = getCommunity(widget.id);
    final state = context.watch<MaatramState>();
    final members = (c['members'] as num).toInt();
    final eventId = c['eventId'] as String;
    final op = getOpportunity(eventId);
    final starts = DateTime.tryParse('${op['startsAt']}')?.toLocal();
    final (month, day, weekday) = starts == null
        ? _ownText(op) && !Live.on
              ? ('COMING', '${op['date']}', 'SOON')
              : ('NOV', '02', 'SAT')
        : (
            const [
              'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', //
              'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
            ][starts.month - 1],
            '${starts.day}'.padLeft(2, '0'),
            const [
              'MON',
              'TUE',
              'WED',
              'THU',
              'FRI',
              'SAT',
              'SUN',
            ][starts.weekday - 1],
          );
    final mq = MediaQuery.of(context);
    final narrow = mq.size.width <= 370;
    final tight = mq.size.width <= 360;

    Widget pad(Widget w) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w);

    final cover = Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 165,
          child: EventPhoto(
            c['id'] == 'palm-plantation' ? 'cover' : c['photo'] as String,
            fit: BoxFit.cover,
            semanticLabel: c['name'] as String,
          ),
        ),
        Positioned(
          top: 15 + mq.padding.top,
          left: 16,
          child: MaIconAction(
            icon: 'ArrowLeft',
            label: 'Back to chat',
            onTap: () => navTo(context, '/community/${c['id']}/chat'),
          ),
        ),
        Positioned(
          top: 15 + mq.padding.top,
          right: 16,
          child: MaIconAction(
            icon: 'MoreVertical',
            label: 'Community options',
            onTap: () => setState(() => _menu = !_menu),
          ),
        ),
        // `.ma-community-identity` overlaps the cover by 22px.
        Container(
          margin: const EdgeInsets.only(top: 165 - 22),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 55,
                    height: 55,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: MqColors.yellow,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Image.asset(
                      a('brand/maatram-foundation-logo.png'),
                      fit: BoxFit.contain,
                      semanticLabel: 'Maatram Foundation',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Text(
                            c['name'] as String,
                            style: mqText(
                              size: narrow ? 16 : 17,
                              weight: FontWeight.w800,
                              height: 1.2,
                              color: MqColors.ink,
                            ),
                          ),
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            MaCategory(c['category'] as String),
                            Text(
                              ' · Maatram Community',
                              style: mqText(size: 8, color: MqColors.ink),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Lucide('Users', size: 22, color: MqColors.ink),
                  const SizedBox(width: 8),
                  Text(
                    '${members + (!Live.on && state.joined.contains(eventId) ? 1 : 0)} Members ',
                    style: mqText(size: 10, color: MqColors.ink),
                  ),
                  const SizedBox(width: 8 + 15),
                  Container(
                    padding: const EdgeInsets.only(left: 12),
                    decoration: const BoxDecoration(
                      border: Border(left: BorderSide(color: MqColors.divider)),
                    ),
                    child: Text(
                      Live.on ? '● ${c['active']}' : '● Active Today',
                      style: mqText(size: 9, color: MqColors.successDark),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final children = <Widget>[
      cover,
      if (_menu)
        pad(
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: MqColors.cream,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                MaAction(
                  onTap: () => setState(() {
                    _notice = 'Community notifications muted.';
                    _menu = false;
                  }),
                  child: const Text('Mute notifications'),
                ),
                MaAction(
                  onTap: () {
                    setState(() {
                      _notice = 'Community link copied.';
                      _menu = false;
                    });
                    copyCurrentLink(context);
                  },
                  child: const Text('Share community'),
                ),
              ],
            ),
          ),
        ),
      pad(
        Semantics(
          label: 'Community views',
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 14),
            child: Row(
              children: [
                for (final t in const [
                  'Overview',
                  'Events',
                  'Members',
                  'Info',
                ]) ...[
                  if (t != 'Overview') const SizedBox(width: 6),
                  Expanded(
                    child: MaAction(
                      onTap: () => setState(() => _tab = t),
                      background: t == _tab ? MqColors.yellow : null,
                      border: Border.all(
                        color: t == _tab
                            ? MqColors.yellow
                            : MqColors.borderSoft,
                      ),
                      fontSize: 10,
                      child: Text(t),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (_tab == 'Overview' || _tab == 'Events') ...[
        pad(
          Material(
            color: MqColors.cream,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: () => navTo(context, '/opportunities/$eventId'),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: MqColors.yellowPale,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          Text(
                            month,
                            style: mqText(
                              size: 8,
                              height: 1,
                              color: MqColors.ink,
                            ),
                          ),
                          Text(
                            day,
                            style: mqText(
                              size: 24,
                              weight: FontWeight.w700,
                              height: 1,
                              color: MqColors.ink,
                            ),
                          ),
                          Text(
                            weekday,
                            style: mqText(
                              size: 8,
                              height: 1,
                              color: MqColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _ownText(op)
                                ? op['name'] as String
                                : c['id'] == 'palm-plantation'
                                ? 'Palm Seeds Plantation'
                                : (c['name'] as String).replaceFirst(
                                    ' Team',
                                    '',
                                  ),
                            style: mqText(
                              size: 13,
                              weight: FontWeight.w800,
                              height: 1.2,
                              color: MqColors.ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          _iconLine(
                            'MapPin',
                            _ownText(op) ? op['location'] as String : 'Chennai',
                          ),
                          const SizedBox(height: 5),
                          _iconLine(
                            'CalendarDays',
                            _ownText(op)
                                ? op['time'] as String
                                : '9:00 AM – 12:00 PM',
                          ),
                        ],
                      ),
                    ),
                    Lucide(
                      isSangamamPoster(c['photo']) ? 'GraduationCap' : 'Sprout',
                      size: 50,
                      color: MqColors.gold,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        pad(
          LayoutBuilder(
            builder: (context, box) {
              return _infoSection(
                icon: 'Target',
                title: 'Event Overview',
                text: _ownText(op)
                    ? op['description'] as String
                    : 'A plantation drive to increase green cover by planting native palm seeds, with student volunteers, awareness activities, and care planning.',
                trailing: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: EventPhoto(
                    _ownText(op) ? c['photo'] as String : 'planting',
                    width: box.maxWidth * 0.28,
                    height: 58,
                    fit: BoxFit.cover,
                    semanticLabel: c['name'] as String,
                  ),
                ),
              );
            },
          ),
        ),
        if (_tab == 'Events')
          pad(
            MaForward(
              to: '/opportunities/$eventId',
              children: const [Text('View Event Details')],
            ),
          ),
      ],
      if (_tab == 'Overview') ...[
        pad(
          _card(
            iconBg: const Color(0xFFFEF3C7),
            iconColor: const Color(0xFFD97706),
            insetColor: rgba(217, 119, 6, 0.15),
            icon: 'BookOpen',
            title: 'Event Guide',
            sub:
                'Step-by-step plan, volunteer roles, requirements & Do’s/Don’ts.',
            body: _grid(tight, [
              _pillButton(
                bg: MqColors.yellow,
                fg: const Color(0xFF0F172A),
                size: 12.5,
                weight: FontWeight.w800,
                shadow: [cssShadow(0, 3, 10, rgba(254, 200, 2, 0.38))],
                onTap: () => navTo(context, '/opportunities/$eventId/guide'),
                children: const [
                  Lucide('BookOpen', size: 16, color: Color(0xFF0F172A)),
                  Flexible(child: Text('Read Guide')),
                  Lucide('ChevronRight', size: 16, color: Color(0xFF0F172A)),
                ],
              ),
              _pillButton(
                bg: const Color(0xFFF8FAFC),
                fg: const Color(0xFF1E293B),
                size: 12,
                weight: FontWeight.w700,
                border: const Color(0xFFCBD5E1),
                onTap: () => _download(),
                children: const [
                  Lucide('Download', size: 16, color: Color(0xFF1E293B)),
                  Flexible(child: Text('Download Guide PDF')),
                ],
              ),
            ]),
          ),
        ),
        pad(
          _card(
            iconBg: const Color(0xFFECFDF5),
            iconColor: const Color(0xFF059669),
            insetColor: rgba(5, 150, 105, 0.15),
            icon: 'ClipboardList',
            title: 'What to Bring',
            sub: 'Essential checklist for the event day',
            body: _grid(tight, [
              for (final t
                  in _ownText(op)
                      ? (guideOf(op)[2]['text'] as String).split('\n')
                      : const [
                          'Water bottle (Reusable)',
                          'Cap / Hat',
                          'Comfortable shoes',
                          'Gloves (If available)',
                        ])
                _bringItem(t),
            ]),
          ),
        ),
        pad(_aboutCommunity(op)),
        pad(_additionalInfo(members, op)),
      ],
      if (_tab == 'Members')
        pad(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MaHeading(
                title: 'Community Members',
                subtitle: '$members volunteers working together',
              ),
              if (Live.on && !state.joined.contains(eventId))
                Text(
                  'Register for this event to see who else is coming.',
                  style: mqText(size: 12, color: MqColors.muted),
                ),
              for (final (name, role, photo)
                  in Live.on
                      ? _members
                      : const [
                          ('Aravind K', 'Coordinator', 'coordinator'),
                          ('Kaviya S', 'Volunteer', 'kaviya'),
                          ('Sanjai R', 'Student', ''),
                        ])
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: MqColors.borderSoft),
                    ),
                  ),
                  child: Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          Live.on
                              ? a('dashboard/avatar-generic.png')
                              : photo.isEmpty
                              ? a('dashboard/student-avatar.jpg')
                              : maPhoto(photo),
                          width: 38,
                          height: 38,
                          fit: BoxFit.cover,
                          semanticLabel: name,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: mqText(
                              size: 12,
                              weight: FontWeight.w700,
                              color: MqColors.ink,
                            ),
                          ),
                          Text(
                            role,
                            style: mqText(size: 12, color: MqColors.muted),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        Live.on ? '' : '● Active',
                        style: mqText(size: 9, color: MqColors.successDark),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (_tab == 'Info') ...[
        pad(_aboutCommunity(op)),
        pad(_additionalInfo(members, op)),
        pad(
          Container(
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: MqColors.borderSoft),
              borderRadius: BorderRadius.circular(12),
              boxShadow: MqShadows.xs,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 54,
                    decoration: BoxDecoration(
                      color: MqColors.yellowPale,
                      borderRadius: BorderRadius.circular(9),
                      border: const Border(
                        right: BorderSide(color: MqColors.divider),
                      ),
                    ),
                    child: const Center(
                      child: Lucide('Info', size: 31, color: MqColors.ink),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Community Coordinator',
                            style: mqText(
                              size: 13,
                              weight: FontWeight.w800,
                              color: MqColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          guideOf(op)[4]['text'] as String,
                          style: mqText(
                            size: 10,
                            height: 1.35,
                            color: MqColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      if (_notice.isNotEmpty) pad(MaFeedback(_notice)),
      pad(
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: MaForward(
            large: true,
            to: '/community/${c['id']}/chat',
            onTap: () => context.read<MaatramState>().resetAttendance(),
            children: const [
              Lucide('MessageCircle', size: 21, color: MqColors.ink),
              Text('Open Community Chat'),
            ],
          ),
        ),
      ),
    ];

    return MaPage(
      padding: EdgeInsets.only(bottom: 38 + mq.padding.bottom),
      children: children,
    );
  }

  Future<void> _download() async {
    try {
      await downloadGuide(
        getOpportunity(
          Live.on ? getCommunity(widget.id)['eventId'] as String : 'palm-seeds',
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _notice = 'Could not create the guide PDF: $e');
      }
    }
  }

  Widget _iconLine(String icon, String text) => Row(
    children: [
      Lucide(icon, size: 12, color: MqColors.ink),
      const SizedBox(width: 4),
      Flexible(
        child: Text(text, style: mqText(size: 9, color: MqColors.ink)),
      ),
    ],
  );

  Widget _grid(bool single, List<Widget> items) {
    if (single) {
      return Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            items[i],
          ],
        ],
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: items[i]),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < items.length
                    ? items[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _pillButton({
    required Color bg,
    required Color fg,
    required double size,
    required FontWeight weight,
    required VoidCallback onTap,
    required List<Widget> children,
    Color? border,
    List<BoxShadow>? shadow,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 42),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: border == null ? null : Border.all(color: border, width: 1.5),
        boxShadow: shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: DefaultTextStyle.merge(
              style: mqText(size: size, weight: weight, color: fg),
              child: Gap(children, gap: 7, mainAxisSize: MainAxisSize.max),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bringItem(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FAFC),
      border: Border.all(color: const Color(0xFFE2E8F0)),
      borderRadius: BorderRadius.circular(10),
      boxShadow: [cssShadow(0, 1, 3, rgba(15, 23, 42, 0.03))],
    ),
    child: Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            color: Color(0xFFDCFCE7),
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Lucide(
              'Check',
              size: 12,
              strokeWidth: 3,
              color: Color(0xFF16A34A),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: mqText(
              size: 11.5,
              weight: FontWeight.w600,
              color: const Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _card({
    required Color iconBg,
    required Color iconColor,
    required Color insetColor,
    required String icon,
    required String title,
    required String sub,
    required Widget body,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 3, bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: MqColors.surface,
        border: Border.all(color: MqColors.borderSoft, width: 1.5),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [cssShadow(0, 2, 8, rgba(15, 23, 42, 0.04))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: insetColor),
                ),
                child: Center(child: Lucide(icon, size: 20, color: iconColor)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        title,
                        style: mqText(
                          size: 15,
                          weight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                          letterSpacingEm: -0.01,
                        ),
                      ),
                    ),
                    Text(
                      sub,
                      style: mqText(
                        size: 11.5,
                        height: 1.4,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          body,
        ],
      ),
    );
  }

  Widget _infoSection({
    required String icon,
    required String title,
    required String text,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      decoration: BoxDecoration(
        color: MqColors.surfaceWarm,
        border: Border.all(color: MqColors.borderSoft),
        borderRadius: BorderRadius.circular(11),
        boxShadow: MqShadows.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: MqColors.yellowPale,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Lucide(icon, size: 16, color: MqColors.ink),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: mqText(
                    size: 12,
                    weight: FontWeight.w800,
                    height: 1.2,
                    color: MqColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: mqText(size: 9, height: 1.35, color: MqColors.ink),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 7), trailing],
        ],
      ),
    );
  }

  Widget _aboutCommunity(Json op) => _infoSection(
    icon: 'Users',
    title: 'About This Community',
    text: _ownText(op)
        ? guideOf(op).first['text'] as String
        : 'A Maatram initiative focused on increasing green cover through palm plantation drives, awareness, and long-term care.',
    trailing: Lucide(
      isSangamamPoster(op['photo']) ? 'GraduationCap' : 'Sprout',
      size: 35,
      color: MqColors.gold,
    ),
  );

  Widget _additionalInfo(int members, Json op) {
    final items = [
      ('MapPin', 'Venue', _ownText(op) ? op['location'] as String : 'Chennai'),
      ('Users', 'Volunteers', '$members Members'),
      if (_ownText(op))
        ('CalendarDays', 'Date', op['date'] as String)
      else
        ('Sprout', 'Impact Goal', '100+ Palm Seeds'),
      ('Bell', 'Updates', 'Event circulars, photos & reports'),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 14),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: MqColors.surfaceWarm,
        border: Border.all(color: MqColors.borderSoft),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Lucide('Info', size: 17, color: MqColors.ink),
              const SizedBox(width: 7),
              Text(
                'Additional Information',
                style: mqText(
                  size: 12,
                  weight: FontWeight.w800,
                  color: MqColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: i == items.length - 1
                          ? null
                          : const BoxDecoration(
                              border: Border(
                                right: BorderSide(color: MqColors.divider),
                              ),
                            ),
                      child: Column(
                        children: [
                          Lucide(items[i].$1, size: 17, color: MqColors.ink),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$2,
                            textAlign: TextAlign.center,
                            style: mqText(
                              size: 8,
                              weight: FontWeight.w700,
                              color: MqColors.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$3,
                            textAlign: TextAlign.center,
                            style: mqText(
                              size: 8,
                              height: 1.2,
                              color: MqColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

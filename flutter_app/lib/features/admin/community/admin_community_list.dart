import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/routing/nav.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../../../shared/widgets/additional_shared.dart';
import '../../../core/backend/auth_store.dart';
import '../../../core/backend/live.dart';
import '../admin_ui.dart';
import '../../../shared/widgets/floating_panel.dart';

/// Port of `src/components/admin/community/AdminCommunityList.tsx`
/// (route `/admin/communities`).

const _notes = [
  'Sangamam Volunteering Event attendance is live (42/50 marked)',
  '28 geotagged proof photos submitted for verification',
  '5 volunteer fund requests pending review',
  'School Visits Taskforce drive scheduled for Nov 08',
];
const _categories = [
  'All',
  'School Visits',
  'Admissions Support',
  'BGV',
  'Mock Interviews',
  'Admission Panel Interviews',
];

class AdminCommunityListScreen extends StatefulWidget {
  const AdminCommunityListScreen({super.key});

  @override
  State<AdminCommunityListScreen> createState() =>
      _AdminCommunityListScreenState();
}

class _AdminCommunityListScreenState extends State<AdminCommunityListScreen> {
  String _search = '', _cat = 'All';
  bool _bell = false, _profile = false;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final q = _search.toLowerCase();
    final list = st.communities.where((c) {
      final catOk = _cat == 'All' || c['category'] == _cat;
      return catOk &&
          [
            'name',
            'description',
            'eventName',
          ].any((k) => (c[k] as String).toLowerCase().contains(q));
    }).toList();
    final w = MediaQuery.sizeOf(context).width;
    final me = Live.I.admin['me'] as Json?;
    final categories = st.live
        ? {'All', for (final c in st.communities) '${c['category']}'}.toList()
        : _categories;
    final notes = st.live
        ? [
            for (final n in jsonList(Live.I.admin['notifications']))
              '${n['text']}',
          ]
        : _notes;
    if (st.live && notes.isEmpty) notes.add('Nothing new right now.');

    return AdminFrame(
      nav: 'Communities',
      gap: 12,
      children: [
        Row(
          children: [
            const AdminBack(to: '/admin'),
            const SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: Ad.border),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/src/admin/maatram-logo-badge.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Maatram Foundation',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Maatram Foundation',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: adText(18, weight: FontWeight.w700, height: 1.2),
                  ),
                  Text('Manage Communities', style: adText(14, color: Ad.navy)),
                ],
              ),
            ),
            AdRoundBtn(
              icon: 'Bell',
              label: 'Notifications',
              onTap: () => setState(() {
                _bell = !_bell;
                _profile = false;
              }),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Lucide('Bell', size: 20, color: Ad.ink),
                  Positioned(
                    top: -2,
                    right: -1,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: Ad.danger,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              onTap: () => setState(() {
                _profile = !_profile;
                _bell = false;
              }),
              button: true,
              label: 'Admin profile menu',
              expanded: _profile,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(() {
                  _profile = !_profile;
                  _bell = false;
                }),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Ad.yellow, width: 2),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/src/admin/admin-profile-avatar.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_bell)
          FloatingPanel(
            offset: const Offset(0, 8),
            child: Container(
              width: w * 0.9 < 320 ? w * 0.9 : 320,
              padding: const EdgeInsets.all(12),
              decoration: _pop(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Operations Alerts',
                          style: adText(14, weight: FontWeight.w700),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Close notifications',
                        child: GestureDetector(
                          onTap: () => setState(() => _bell = false),
                          child: const Lucide('X', size: 18, color: Ad.ink),
                        ),
                      ),
                    ],
                  ),
                  for (final n in notes) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Ad.cream,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Lucide('Bell', size: 16, color: Ad.navy),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(n, style: adText(14, color: Ad.navy)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (_profile)
          FloatingPanel(
            offset: const Offset(0, 8),
            child: Container(
              width: 220,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: _pop(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/src/admin/admin-profile-avatar.png',
                          width: 38,
                          height: 38,
                          fit: BoxFit.cover,
                          semanticLabel: 'Operations Lead',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              st.live ? '${me?['name']}' : 'Sujith Kumar',
                              style: adText(
                                13,
                                weight: FontWeight.w700,
                                color: const Color(0xFF111827),
                                height: 1.2,
                              ),
                            ),
                            Text(
                              'Operations Lead 👑',
                              style: adText(
                                11,
                                weight: FontWeight.w700,
                                color: const Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 8),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Maatram Foundation',
                          style: adText(
                            11,
                            weight: FontWeight.w600,
                            color: const Color(0xFF4B5563),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          st.live
                              ? AuthStore.I.user?.email ?? ''
                              : 'admin@maatramedu.org',
                          style: adText(11, color: const Color(0xFF9CA3AF)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        _statsCard(st.communities.length),
        Container(
          height: 36,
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
                child: Semantics(
                  label: 'Search communities',
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    style: mqText(size: 11, color: MqColors.ink),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Search communities, drives or keywords…',
                      hintStyle: mqText(size: 11, color: MqColors.subtle),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in categories) ...[
                if (c != categories.first) const SizedBox(width: 8),
                Semantics(
                  button: true,
                  selected: _cat == c,
                  child: Material(
                    color: _cat == c
                        ? const Color(0xFF111827)
                        : const Color(0xFFF3F4F6),
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => setState(() => _cat = c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        child: Text(
                          c,
                          style: adText(
                            12,
                            weight: FontWeight.w700,
                            color: _cat == c
                                ? Colors.white
                                : const Color(0xFF4B5563),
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
          children: [
            for (final (i, c) in list.indexed) ...[
              if (i > 0) const SizedBox(height: 11),
              _card(c, w <= 380),
            ],
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No communities match your search.',
                  textAlign: TextAlign.center,
                  style: adText(14, color: Ad.muted),
                ),
              ),
          ],
        ),
      ],
    );
  }

  BoxDecoration _pop() => BoxDecoration(
    color: Colors.white,
    border: Border.all(color: Ad.border),
    borderRadius: BorderRadius.circular(16),
    boxShadow: [cssShadow(0, 14, 34, rgba(16, 17, 22, 0.14))],
  );

  Widget _statsCard(int count) {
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
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 2),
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
              'assets/src/admin/admin-profile-avatar.png',
              width: 84,
              height: 84,
              fit: BoxFit.cover,
              semanticLabel: 'Operations Lead',
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Operations Desk 👑',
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
                    'Maatram Foundation · Community Operations',
                    style: mqText(size: 10, color: MqColors.ink),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    stat('Users', '$count', 'Active\nCommunities', false),
                    stat(
                      'CalendarDays',
                      Live.on ? '$count' : '3',
                      'Managed\nEvents',
                      false,
                    ),
                    stat(
                      'CheckCircle2',
                      Live.on
                          ? '${(MockData.I.admin['adminStats'] as Json)['verified']}'
                          : '520+',
                      'Registered\nScholars',
                      true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Json c, bool narrow) {
    final live = c['eventStatus'] == 'Live';
    return Semantics(
      onTap: () => navTo(context, '/admin/community/${c['id']}'),
      link: true,
      label: '${c['name']}, ${c['category']}, ${c['members']} members',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => navTo(context, '/admin/community/${c['id']}'),
          child: Ink(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: MqColors.borderSoft),
              borderRadius: BorderRadius.circular(16),
              boxShadow: MqShadows.xs,
            ),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: adImage(
                      (c['logo'] as String?) ??
                          '/assets/brand/maatram-foundation-logo.png',
                      width: (box.maxWidth - 46) * 0.26,
                      height: 69,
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
                                  '● ${live ? 'Active Drive' : 'Upcoming Event'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mqText(
                                    size: narrow ? 7 : 8,
                                    color: live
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

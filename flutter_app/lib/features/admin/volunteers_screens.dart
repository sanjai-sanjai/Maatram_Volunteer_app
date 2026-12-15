import 'dart:async';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/services/volunteer_sheet.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../impact/impact_screen.dart' show formatEnIn;
import '../account/account_ui.dart';
import 'admin_ui.dart';
import 'volunteers_ui.dart';
import '../../shared/widgets/motion.dart';

/// Ports of `admin.volunteers.index.tsx`, `admin.volunteers.review.$id.tsx`
/// and `admin.volunteers.$id.tsx`.

const volunteerTabs = ['verification', 'all', 'active', 'tiers'];

// ===================================================================== index

class VolunteersScreen extends StatefulWidget {
  const VolunteersScreen({super.key, this.tab = 'verification'});
  final String tab;

  @override
  State<VolunteersScreen> createState() => _VolunteersScreenState();
}

class _VolunteersScreenState extends State<VolunteersScreen> {
  final _search = TextEditingController();
  String _q = '', _filter = 'All', _seg = 'volunteered', _toast = '';
  bool _exporting = false;

  // Real accounts: one page of the student list at a time.
  List<Json>? _rows;
  int _total = 0, _page = 1, _asked = 0;
  String _error = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant VolunteersScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _reload();
  }

  /// Back to page 1, after the search box has been still for a moment.
  void _reload({bool typing = false}) {
    if (!Live.on) return;
    _debounce?.cancel();
    _page = 1;
    _debounce = Timer(Duration(milliseconds: typing ? 350 : 0), _fetch);
  }

  Future<void> _fetch() async {
    if (!Live.on || (widget.tab != 'all' && widget.tab != 'active')) return;
    final ask = ++_asked;
    try {
      final r =
          await Live.I.call('admin_students', {
                'query': _q,
                'filter': widget.tab == 'active' ? 'active' : _seg,
                'page_size': 10,
                'skip': (_page - 1) * 10,
                'member': _filter == 'All' ? '' : _filter,
              })
              as Json;
      if (!mounted || ask != _asked) return; // a newer search is running
      setState(() {
        _rows = [for (final s in jsonList(r['rows'])) rosterVolunteer(s)];
        _total = (r['total'] as num).toInt();
        _error = '';
      });
    } catch (e) {
      if (mounted && ask == _asked) setState(() => _error = accountError(e));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _toast = 'Preparing sheet download…';
    });
    try {
      final saved = await exportVolunteersSheet();
      if (mounted) {
        setState(
          () => _toast = saved
              ? 'Volunteer sheet downloaded'
              : 'Download cancelled',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _toast = 'Could not export the sheet: ${accountError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VolunteerStore.I,
      builder: (context, _) {
        final tab = widget.tab;
        final approved = VolunteerStore.I.approved;
        final counts = volunteerCounts;
        final base = allVolunteers
            .where(
              (v) =>
                  matchesSearch(v, _q) &&
                  (_filter == 'All' || v['status'] == _filter),
            )
            .toList();
        final pending = base
            .where((v) => v['pending'] == true && !approved.contains(v['id']))
            .toList();
        final pendingCount =
            (counts['verification'] as num).toInt() -
            (Live.on ? 0 : approved.length);
        final dir = base
            .where(
              (v) => _seg == 'non'
                  ? v['volunteered'] != true
                  : (_seg == 'top' ? v['top'] == true : true),
            )
            .toList();
        final crumb = switch (tab) {
          'all' => 'All Volunteers',
          'active' => 'Active',
          'tiers' => 'Tier Management',
          _ => null,
        };
        final live = Live.on;
        final directory = live
            ? _rows ?? const <Json>[]
            : tab == 'active'
            ? base.where((v) => v['volunteered'] == true).toList()
            : dir;
        String n(String key, String demo) =>
            live ? formatEnIn(counts[key] as num) : demo;
        final exportable = tab == 'all' || tab == 'active';

        return VolunteerFrame(
          exportButton: exportable
              ? Semantics(
                  onTap: _exporting ? null : _export,
                  button: true,
                  label: 'Export G-Sheet Data',
                  excludeSemantics: true,
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: Vl.shadow,
                    ),
                    child: Material(
                      color: Colors.white,
                      shape: const StadiumBorder(
                        side: BorderSide(color: Color(0xFF0F9D58), width: 2),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: _exporting ? null : _export,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SheetsIcon(),
                            const SizedBox(width: 14),
                            Text(
                              'Export G-Sheet Data',
                              style: vlText(17, weight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : null,
          overlays: [
            if (_toast.isNotEmpty)
              VlToast(text: _toast, onDone: () => setState(() => _toast = '')),
          ],
          children: [
            VolunteerHeader(crumb: crumb),
            const VolunteerHero(),
            VolunteerCategories(
              tab: tab,
              pending: pendingCount,
              onTab: (t) {
                _search.clear();
                setState(() {
                  _q = '';
                  _rows = null;
                });
                navReplace(
                  context,
                  t == 'verification'
                      ? '/admin/volunteers'
                      : '/admin/volunteers?tab=$t',
                );
              },
            ),
            if (tab == 'verification' && live)
              _panel([
                ListHead(
                  title: 'Volunteer Verification',
                  sub: pendingCount == 0
                      ? 'No one is waiting for verification.'
                      : 'Volunteers who signed up with an ID document.',
                  badge: pendingCount,
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: VlButton(
                    label: 'Review Sign-ups',
                    icon: 'ShieldCheck',
                    onTap: () => navTo(context, '/admin/signups'),
                  ),
                ),
              ]),
            if (tab == 'verification' && !live)
              _panel([
                ListHead(
                  title: 'Volunteer Verification',
                  sub: 'Review and verify volunteer profiles.',
                  badge: pendingCount,
                ),
                _searchBar('Search by name, email or location...'),
                Column(
                  children: [
                    for (final (i, v) in pending.indexed)
                      VolunteerListItem(
                        v: v,
                        pending: true,
                        last: i == pending.length - 1,
                      ),
                    if (pending.isEmpty)
                      _empty('No pending volunteers match your search.'),
                  ],
                ),
              ]),
            if (exportable)
              _panel([
                ListHead(
                  title: tab == 'all' ? 'All Volunteers' : 'Active Volunteers',
                  count:
                      '(${tab == 'all' ? n('all', '4,500') : n('active', '286')})',
                  sub: tab == 'all'
                      ? 'Complete list of students and other volunteers.'
                      : live
                      ? 'Students who have signed in to the app.'
                      : 'Volunteers engaged in the last 30 days.',
                ),
                _searchBar('Search by name, email, ID or location...'),
                if (tab == 'all')
                  Row(
                    children: [
                      for (final (i, (key, icon, label)) in [
                        (
                          'volunteered',
                          'UsersRound',
                          'Volunteered\n(${n('volunteered', '3,240')})',
                        ),
                        (
                          'non',
                          'UserX',
                          'Non-Volunteered\n(${n('nonVolunteered', '980')})',
                        ),
                        (
                          'top',
                          'Trophy',
                          'Top Volunteered\n(${n('top', '120')})',
                        ),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(child: _segBtn(key, icon, label)),
                      ],
                    ],
                  ),
                Column(
                  children: [
                    for (final (i, v) in directory.indexed)
                      VolunteerListItem(
                        v: v,
                        pending: false,
                        last: i == directory.length - 1,
                      ),
                    if (live && _rows == null && _error.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(
                          child: CircularProgressIndicator(color: Vl.y),
                        ),
                      )
                    else if (_error.isNotEmpty) ...[
                      _empty(_error),
                      TextLink('Try again', onTap: _fetch),
                    ] else if (directory.isEmpty)
                      _empty('No volunteers match your search.'),
                  ],
                ),
                VlPagination(
                  page: live ? _page : null,
                  onPage: live
                      ? (p) {
                          setState(() => _page = p);
                          _fetch();
                        }
                      : null,
                  total: live
                      ? _total
                      : (tab == 'all'
                                ? (_seg == 'volunteered'
                                      ? counts['all']
                                      : (_seg == 'non'
                                            ? counts['nonVolunteered']
                                            : counts['top']))
                                : counts['active'])
                            as int,
                ),
              ]),
            if (tab == 'tiers')
              _panel([
                const ListHead(
                  title: 'Tier Management',
                  sub: 'Recognise volunteers by their level of engagement.',
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      for (final (i, (t, d, n)) in [
                        (
                          'Tier 1',
                          '40+ service hours',
                          live ? counts['tier1'] as num : 120,
                        ),
                        (
                          'Tier 2',
                          '15–40 service hours',
                          live ? counts['tier2'] as num : 860,
                        ),
                        (
                          'Tier 3',
                          'Under 15 service hours',
                          live ? counts['tier3'] as num : 2260,
                        ),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Vl.cream2,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFFF1C2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: Lucide(
                                    'Crown',
                                    size: 24,
                                    color: Color(0xFFE07A1F),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$t Volunteers',
                                      style: vlText(
                                        14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(d, style: vlText(13, color: Vl.navy)),
                                  ],
                                ),
                              ),
                              Text(
                                formatEnIn(n),
                                style: vlText(18, weight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ]),
          ],
        );
      },
    );
  }

  Widget _panel(List<Widget> children) => VlCard(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          c,
        ],
      ],
    ),
  );

  Widget _searchBar(String placeholder) => VlSearchBar(
    controller: _search,
    placeholder: placeholder,
    onChanged: (v) {
      setState(() => _q = v);
      _reload(typing: true);
    },
    filter: _filter,
    onFilter: (f) {
      setState(() => _filter = f);
      _reload();
    },
  );

  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: vlText(14, color: const Color(0xFF65708A)),
    ),
  );

  void _pickSeg(String key) {
    setState(() => _seg = key);
    _reload();
  }

  Widget _segBtn(String key, String icon, String label) {
    final on = _seg == key;
    return Semantics(
      onTap: () => _pickSeg(key),
      button: true,
      selected: on,
      label: label.replaceAll('\n', ' '),
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: Vl.shadow,
          color: on ? null : Colors.white,
          border: Border.all(color: on ? Vl.y : Vl.border),
          gradient: on
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFE98A), Color(0xFFFFD84D)],
                )
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _pickSeg(key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide(icon, size: 17, color: Vl.ink),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: vlText(11, weight: FontWeight.w700, height: 1.2),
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

// ===================================================================== shared

class _VlBack extends StatelessWidget {
  const _VlBack({this.to});
  final String? to;

  @override
  Widget build(BuildContext context) => VlRound(
    icon: 'ArrowLeft',
    label: 'Go back',
    square: true,
    onTap: () {
      if (to != null) {
        navReplace(context, to!);
      } else {
        Navigator.of(context).canPop()
            ? navBack(context)
            : navReplace(context, '/admin/volunteers');
      }
    },
  );
}

/// Full-size view of the uploaded ID (React only toasts "Opening …").
Future<void> showIdDocument(BuildContext context, Json v) =>
    showPopDialog<void>(
      context: context,
      dy: 0,
      curve: Curves.ease,
      barrierColor: rgba(40, 36, 28, 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${(v['idDoc'] as Json)['type']}',
                        style: vlText(18, weight: FontWeight.w800),
                      ),
                    ),
                    VlRound(
                      icon: 'X',
                      label: 'Close',
                      size: 40,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'ID Proof • ${(v['idDoc'] as Json)['size']} • ${v['name']}',
                  style: vlText(13, color: Vl.navy),
                ),
                const SizedBox(height: 16),
                const AadhaarVisual(scale: 2),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Lucide('CheckCircle2', size: 18, color: Vl.green),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Uploaded and attached to the registration.',
                        style: vlText(13, color: Vl.navy),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

// ===================================================================== review

class VolunteerReviewScreen extends StatefulWidget {
  const VolunteerReviewScreen({super.key, required this.v});
  final Json v;

  @override
  State<VolunteerReviewScreen> createState() => _VolunteerReviewScreenState();
}

class _VolunteerReviewScreenState extends State<VolunteerReviewScreen> {
  bool _modal = false, _rejected = false;
  String _toast = '';

  Json get v => widget.v;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final small = w <= 380;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBB0),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Lucide('Clock', size: 18, color: Color(0xFF9A4A00)),
          const SizedBox(width: 6),
          Text(
            _rejected ? 'Rejected' : 'Pending Verification',
            style: vlText(
              13,
              weight: FontWeight.w700,
              color: const Color(0xFF9A4A00),
            ),
          ),
        ],
      ),
    );
    final idDoc = v['idDoc'] as Json;

    return VolunteerFrame(
      nav: false,
      overlays: [
        if (_modal)
          _VerificationModal(
            v: v,
            onClose: () => setState(() => _modal = false),
            onNotify: () => setState(
              () => _toast = 'Verification notification sent to ${v['name']}',
            ),
            onView: () => navReplace(context, '/admin/volunteers'),
          ),
        if (_toast.isNotEmpty)
          VlToast(text: _toast, onDone: () => setState(() => _toast = '')),
      ],
      children: [
        Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                children: [
                  Image.asset(
                    'assets/src/admin/maatram-logo-full.png',
                    height: 68,
                    semanticLabel: 'Maatram Foundation',
                  ),
                  const SizedBox(height: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'Volunteer '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: _Mark(
                                  'Profile Review',
                                  size: (w * 0.066).clamp(22, 28),
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          style: vlText(
                            (w * 0.066).clamp(22, 28),
                            weight: FontWeight.w800,
                            letterSpacingEm: -0.02,
                          ),
                        ),
                      ),
                      const Positioned(right: -26, top: -22, child: Sparks()),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Review the submitted details before approving this volunteer.',
                    textAlign: TextAlign.center,
                    style: vlText(14, color: Vl.navy),
                  ),
                ],
              ),
            ),
            const Positioned(
              left: 0,
              top: 10,
              child: _VlBack(to: '/admin/volunteers'),
            ),
          ],
        ),
        // profile card
        VlCard(
          padding: const EdgeInsets.all(12),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -52,
                bottom: -52,
                child: Container(
                  width: 180,
                  height: 140,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF2C2),
                    borderRadius: BorderRadius.all(Radius.elliptical(90, 70)),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 40,
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: adImage(
                          v['photo'] as String,
                          semanticLabel: v['name'] as String,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 60,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(
                          v['name'] as String,
                          style: vlText(22, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        pill,
                        const SizedBox(height: 8),
                        for (final (icon, t) in [
                          ('UserRound', 'Reg. ID: ${v['id']}'),
                          ('CalendarDays', 'Submitted on: ${v['submitted']}'),
                          ('MapPin', v['location'] as String),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Lucide(icon, size: 17, color: Vl.ink),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t,
                                    style: vlText(13.5, color: Vl.navy),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        InfoSection(
          icon: 'UserRound',
          title: 'Basic Details',
          sub: 'Personal information submitted by the volunteer.',
          children: [
            Column(
              children: [
                DetailRow(
                  icon: 'UserRound',
                  label: 'Full Name',
                  value: v['name'] as String,
                ),
                DetailRow(
                  icon: 'Mail',
                  label: 'Email ID',
                  value: v['email'] as String,
                ),
                DetailRow(
                  icon: 'Phone',
                  label: 'Mobile Number',
                  value: v['phone'] as String,
                ),
                DetailRow(
                  icon: 'CalendarDays',
                  label: 'Date of Birth',
                  value: v['dob'] as String,
                  last: true,
                ),
              ],
            ),
          ],
        ),
        InfoSection(
          icon: 'BriefcaseBusiness',
          title: 'Volunteer Details',
          sub:
              'Information about their availability and volunteering interest.',
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (icon, label, value)) in [
                    ('BriefcaseBusiness', 'Working Status', v['status']),
                    ('MapPin', 'Location', v['location']),
                    ('CalendarDays', 'Availability', v['availability']),
                  ].indexed)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          border: i > 0
                              ? const Border(left: BorderSide(color: Vl.border))
                              : null,
                        ),
                        child: Column(
                          children: [
                            VlTile(icon, small: true),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: vlText(13.5, weight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF1B8),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '$value',
                                textAlign: TextAlign.center,
                                style: vlText(12.5, weight: FontWeight.w700),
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
        InfoSection(
          icon: 'IdCard',
          title: 'Personal ID Card',
          sub: 'Identity proof submitted by the volunteer.',
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Vl.cream2,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Flex(
                direction: small ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: small
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  Flexible(
                    flex: small ? 0 : 54,
                    fit: FlexFit.loose,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Lucide(
                              'CheckCircle2',
                              size: 22,
                              color: Vl.green,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                idDoc['type'] as String,
                                style: vlText(16, weight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(30, 4, 0, 12),
                          child: Text(
                            'ID Proof  •  Uploaded (${idDoc['size']})',
                            style: vlText(13, color: Vl.navy),
                          ),
                        ),
                        VlButton(
                          label: 'View Document',
                          icon: 'Eye',
                          kind: 'ghost',
                          height: 40,
                          fontSize: 14,
                          iconSize: 18,
                          padding: 14,
                          onTap: () {
                            setState(
                              () => _toast =
                                  'Opening ${idDoc['type']} for ${v['name']}',
                            );
                            showIdDocument(context, v);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (!small)
                    Container(
                      width: 1,
                      height: 100,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      color: const Color(0xFFD8D2BE),
                    )
                  else
                    const SizedBox(height: 12),
                  Flexible(
                    flex: small ? 0 : 46,
                    fit: FlexFit.loose,
                    child: const AadhaarVisual(),
                  ),
                ],
              ),
            ),
          ],
        ),
        InfoSection(
          icon: 'HandHeart',
          title: 'Why do you want to volunteer with Maatram?',
          why: true,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(40, 14, 14, 14),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFDADCE3)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -28,
                    top: -12,
                    child: ExcludeSemantics(
                      child: Text(
                        '“',
                        style: vlText(
                          44,
                          weight: FontWeight.w900,
                          color: Vl.y,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    v['motivation'] as String,
                    style: vlText(
                      14,
                      color: Vl.navy,
                      height: 1.5,
                      style: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
            VoiceNotePlayer(
              duration: (v['voiceNote'] as Json)['duration'] as num,
            ),
          ],
        ),
        InfoSection(
          icon: 'ShieldCheck',
          title: 'Verification Decision',
          children: [
            Transform.translate(
              offset: const Offset(0, -6),
              child: Padding(
                padding: const EdgeInsets.only(left: 60),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    pill,
                    const SizedBox(height: 8),
                    Text(
                      "Please review the volunteer's profile and identity document before making a decision.",
                      style: vlText(14, color: Vl.navy, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  flex: 100,
                  child: VlButton(
                    label: 'Reject',
                    icon: 'CircleX',
                    kind: 'danger',
                    onTap: () => setState(() {
                      _rejected = true;
                      _toast = "${v['name']}'s registration was rejected";
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 125,
                  child: VlButton(
                    label: 'Approve Volunteer',
                    icon: 'CircleCheck',
                    fontSize: small ? 14 : 16,
                    padding: 10,
                    onTap: () {
                      VolunteerStore.I.approve(v['id'] as String);
                      setState(() {
                        _rejected = false;
                        _modal = true;
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// `<mark>` — yellow highlighter, italic.
class _Mark extends StatelessWidget {
  const _Mark(this.text, {required this.size});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MarkPainter(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        text,
        style: vlText(
          size,
          weight: FontWeight.w800,
          style: FontStyle.italic,
          letterSpacingEm: -0.02,
        ),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) => canvas.drawRRect(
    RRect.fromLTRBR(
      0,
      s.height * 0.12,
      s.width,
      s.height * 0.92,
      const Radius.circular(8),
    ),
    Paint()..color = Vl.y,
  );

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _VerificationModal extends StatefulWidget {
  const _VerificationModal({
    required this.v,
    required this.onClose,
    required this.onNotify,
    required this.onView,
  });
  final Json v;
  final VoidCallback onClose, onNotify, onView;

  @override
  State<_VerificationModal> createState() => _VerificationModalState();
}

class _VerificationModalState extends State<_VerificationModal> {
  bool _sent = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    final mq = MediaQuery.of(context);
    return Positioned.fill(
      child: Enter(
        ms: 200,
        curve: Curves.ease,
        child: GestureDetector(
          onTap: widget.onClose,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
            child: Container(
              color: rgba(40, 36, 28, 0.45),
              padding: const EdgeInsets.all(20),
              alignment: Alignment.center,
              child: Enter(
                scale: 0.94,
                curve: Curves.ease,
                child: GestureDetector(
                  onTap: () {},
                  child: Semantics(
                    scopesRoute: true,
                    explicitChildNodes: true,
                    namesRoute: true,
                    label: 'Volunteer Verified!',
                    child: Container(
                      width: math.min(mq.size.width - 40, 380),
                      constraints: BoxConstraints(
                        maxHeight: mq.size.height - 40,
                      ),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 44,
                            child: ExcludeSemantics(
                              child: CustomPaint(painter: _ModalWavePainter()),
                            ),
                          ),
                          SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 26, 20, 46),
                            child: Column(
                              children: [
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: 150,
                                  height: 150,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFF22C55E),
                                            width: 4,
                                          ),
                                        ),
                                        child: ClipOval(
                                          child: Container(
                                            color: const Color(0xFFF1F1F1),
                                            child: adImage(
                                              v['photo'] as String,
                                              width: 132,
                                              height: 132,
                                              semanticLabel:
                                                  v['name'] as String,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Positioned(
                                        right: -40,
                                        top: -28,
                                        child: Sparks(width: 44),
                                      ),
                                      const Positioned(
                                        left: -54,
                                        top: 40,
                                        child: Sparks(width: 40, flip: true),
                                      ),
                                      Positioned(
                                        right: -50,
                                        top: 56,
                                        child: Transform.rotate(
                                          angle: -0.61,
                                          child: Container(
                                            width: 10,
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: Vl.y,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        right: -2,
                                        bottom: 2,
                                        child: Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF22C55E),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 3,
                                            ),
                                          ),
                                          child: const Center(
                                            child: Lucide(
                                              'CircleCheck',
                                              size: 30,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Text.rich(
                                  const TextSpan(
                                    children: [
                                      TextSpan(text: 'Volunteer '),
                                      WidgetSpan(
                                        alignment:
                                            PlaceholderAlignment.baseline,
                                        baseline: TextBaseline.alphabetic,
                                        child: _MarkBold('Verified!'),
                                      ),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                  style: vlText(
                                    28,
                                    weight: FontWeight.w900,
                                    style: FontStyle.italic,
                                    letterSpacingEm: -0.02,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${v['name']} has been successfully verified and added to the Maatram volunteer community.',
                                  textAlign: TextAlign.center,
                                  style: vlText(
                                    15.5,
                                    color: Vl.navy,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Vl.cream2,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (final (i, (icon, text, smallText))
                                            in [
                                              (
                                                'UserRound',
                                                v['name'] as String,
                                                false,
                                              ),
                                              (
                                                'BriefcaseBusiness',
                                                v['status'] as String,
                                                false,
                                              ),
                                              (
                                                'MapPin',
                                                (v['location'] as String)
                                                    .replaceFirst(', ', ',\n'),
                                                true,
                                              ),
                                            ].indexed)
                                          Expanded(
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                border: i > 0
                                                    ? const Border(
                                                        left: BorderSide(
                                                          color: Color(
                                                            0xFFDDD6C2,
                                                          ),
                                                        ),
                                                      )
                                                    : null,
                                              ),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Container(
                                                    width: 34,
                                                    height: 34,
                                                    decoration:
                                                        const BoxDecoration(
                                                          color: Color(
                                                            0xFFFFE9A8,
                                                          ),
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                    child: Center(
                                                      child: Lucide(
                                                        icon,
                                                        size: 20,
                                                        color: const Color(
                                                          0xFFB45309,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    text,
                                                    textAlign: TextAlign.center,
                                                    style: smallText
                                                        ? vlText(
                                                            12.5,
                                                            height: 1.25,
                                                          )
                                                        : vlText(
                                                            14,
                                                            weight:
                                                                FontWeight.w700,
                                                          ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        VlButton(
                                          label: _sent
                                              ? 'Notification Sent'
                                              : 'Send Verification Notification',
                                          icon: 'Send',
                                          fontSize: 15,
                                          onTap: () {
                                            setState(() => _sent = true);
                                            widget.onNotify();
                                          },
                                        ),
                                        const SizedBox(height: 10),
                                        VlButton(
                                          label: 'Back',
                                          kind: 'ghost',
                                          onTap: widget.onView,
                                        ),
                                      ],
                                    ),
                                    const Positioned(
                                      right: -10,
                                      top: -26,
                                      child: Sparks(width: 32),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 14,
                            right: 14,
                            child: VlRound(
                              icon: 'X',
                              label: 'Close',
                              size: 40,
                              onTap: widget.onClose,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkBold extends StatelessWidget {
  const _MarkBold(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MarkPainter(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        text,
        style: vlText(
          28,
          weight: FontWeight.w900,
          style: FontStyle.italic,
          letterSpacingEm: -0.02,
        ),
      ),
    ),
  );
}

class _ModalWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
      Rect.fromLTRB(0, s.height * 0.4, s.width, s.height),
      Paint()..color = const Color(0xFFFFF3C4),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s.width * 0.85, s.height),
        width: s.width * 0.8 * 2 * 0.55,
        height: s.height * 0.9 * 2 * 0.55,
      ),
      Paint()..color = const Color(0xFFFFE16A),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s.width * 0.3, s.height),
        width: s.width * 0.7 * 2 * 0.5,
        height: s.height * 2 * 0.5,
      ),
      Paint()..color = Vl.y,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ===================================================================== profile

const _profileTabs = [
  'Overview',
  'Activity History',
  'Availability',
  'Documents',
];

/// Loads one real student, then shows the same profile screen.
class LiveVolunteerProfile extends StatefulWidget {
  const LiveVolunteerProfile({super.key, required this.id});
  final String id;

  @override
  State<LiveVolunteerProfile> createState() => _LiveVolunteerProfileState();
}

class _LiveVolunteerProfileState extends State<LiveVolunteerProfile> {
  Json? _v;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Live.I.call('admin_student', {'maatram_id': widget.id});
      if (!mounted) return;
      setState(() {
        _v = r == null ? null : rosterVolunteer(r as Json);
        _error = r == null ? 'This Maatram ID is not registered.' : '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_v != null) return VolunteerProfileScreen(v: _v!, onChanged: _load);
    return VolunteerFrame(
      children: [
        const Row(children: [_VlBack()]),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 80),
          child: Center(
            child: _error.isEmpty
                ? const CircularProgressIndicator(color: Vl.y)
                : Column(
                    children: [
                      Text(
                        _error,
                        textAlign: TextAlign.center,
                        style: vlText(14, color: Vl.navy),
                      ),
                      TextLink('Try again', onTap: _load),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class VolunteerProfileScreen extends StatefulWidget {
  const VolunteerProfileScreen({super.key, required this.v, this.onChanged});
  final Json v;

  /// Reloads the record after a real change.
  final Future<void> Function()? onChanged;

  @override
  State<VolunteerProfileScreen> createState() => _VolunteerProfileScreenState();
}

class _VolunteerProfileScreenState extends State<VolunteerProfileScreen> {
  String _tab = 'Overview', _toast = '';

  String get _id => widget.v['id'] as String;
  String _tierOf(Json v) => VolunteerStore.I.tiers[_id] ?? v['tier'] as String;

  void _changeTier(Json v) {
    final n = _tierOf(v).startsWith('Tier 1')
        ? 'Tier 2 Volunteer'
        : 'Tier 1 Volunteer';
    VolunteerStore.I.setTier(_id, n);
    setState(() => _toast = 'Changed to $n');
  }

  Future<void> _announce(Json v) async {
    if (!Live.on) {
      setState(() => _toast = 'Announcement sent to ${v['name']}');
      return;
    }
    if (v['signedIn'] != true) {
      setState(
        () => _toast =
            '${v['name']} has not signed in to the app yet, so they cannot receive it.',
      );
      return;
    }
    final text = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Message ${v['name']}'),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
            hintText: 'They will see this in their notifications.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (send == true && mounted) {
      final ok = await attempt(
        context,
        () => Live.I.call('admin_message_student', {
          'maatram_id': _id,
          'text': text.text,
        }),
      );
      if (ok && mounted) setState(() => _toast = 'Sent to ${v['name']}');
    }
    // The dialog is still fading out.
    Future.delayed(const Duration(milliseconds: 400), text.dispose);
  }

  Future<void> _more(Json v) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'More options',
                  style: vlText(17, weight: FontWeight.w800),
                ),
              ),
              for (final (key, icon, label) in [
                ('announce', 'Send', 'Send Announcement'),
                // Real tiers follow from service hours.
                if (!Live.on) ('tier', 'BadgeCheck', 'Change Tier'),
                ('edit', 'Pencil', 'Edit Details'),
                if (!Live.on) ('doc', 'Eye', 'View ID Document'),
                ('copy', 'Copy', 'Copy Volunteer ID'),
              ])
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: VlTile(icon, small: true),
                  title: Text(
                    label,
                    style: vlText(15, weight: FontWeight.w600),
                  ),
                  onTap: () => Navigator.of(ctx).pop(key),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'announce':
        _announce(v);
      case 'tier':
        _changeTier(v);
      case 'edit':
        await _edit(v);
      case 'doc':
        await showIdDocument(context, v);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: _id));
        if (mounted) setState(() => _toast = 'Volunteer ID $_id copied');
    }
  }

  /// Session-only edit (React shows "Editing is not available in this preview").
  Future<void> _edit(Json v) async {
    final fields = [
      ('email', 'Email ID', TextInputType.emailAddress),
      ('phone', 'Mobile Number', TextInputType.phone),
      if (!Live.on) ...[
        ('location', 'Location', TextInputType.text),
        ('availability', 'Availability', TextInputType.text),
      ],
    ];
    final ctrls = {
      for (final f in fields)
        f.$1: TextEditingController(text: v[f.$1] as String),
    };
    final formKey = GlobalKey<FormState>();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          20 +
              MediaQuery.viewInsetsOf(ctx).bottom +
              MediaQuery.paddingOf(ctx).bottom,
        ),
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Edit Details',
                        style: vlText(19, weight: FontWeight.w800),
                      ),
                    ),
                    VlRound(
                      icon: 'X',
                      label: 'Close',
                      size: 40,
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final (key, label, type) in fields) ...[
                  TextFormField(
                    controller: ctrls[key],
                    keyboardType: type,
                    style: vlText(14),
                    decoration: InputDecoration(
                      labelText: label,
                      labelStyle: vlText(14, color: Vl.navy),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Vl.y, width: 2),
                      ),
                    ),
                    validator: (s) {
                      final t = (s ?? '').trim();
                      // Either can stay empty until it is known.
                      if (t.isEmpty) {
                        return Live.on ? null : '$label is required';
                      }
                      if (key == 'email' &&
                          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                        return 'Enter a valid email';
                      }
                      if (key == 'phone' &&
                          t.replaceAll(RegExp(r'\D'), '').length < 10) {
                        return 'Enter a valid mobile number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                VlButton(
                  label: 'Save Changes',
                  icon: 'CheckCircle2',
                  onTap: () {
                    if (formKey.currentState!.validate()) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true && Live.on) {
      final args = {
        'maatram_id': _id,
        for (final e in ctrls.entries) e.key: e.value.text.trim(),
      };
      if (mounted) {
        final ok = await attempt(context, () async {
          await Live.I.call('admin_update_contact', args);
          await widget.onChanged?.call();
        });
        if (ok && mounted) setState(() => _toast = 'Contact details saved');
      }
    } else if (saved == true) {
      VolunteerStore.I.saveEdits(_id, {
        for (final e in ctrls.entries) e.key: e.value.text.trim(),
      });
      if (mounted) setState(() => _toast = 'Volunteer details updated');
    }
    for (final c in ctrls.values) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: VolunteerStore.I,
    builder: (context, _) {
      final v = VolunteerStore.I.withEdits(widget.v);
      final verified =
          v['pending'] != true || VolunteerStore.I.approved.contains(_id);
      final recent = jsonList(v['recent']);
      final small = MediaQuery.sizeOf(context).width <= 380;
      Widget fact(String icon, String b, String t) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Vl.cream2,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            VlTile(icon, small: true),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(b, style: vlText(13.5, weight: FontWeight.w700)),
                  Text(t, style: vlText(13.5)),
                ],
              ),
            ),
          ],
        ),
      );
      Widget facts(List<Widget> f) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: f[0]),
            const SizedBox(width: 10),
            Expanded(child: f[1]),
          ],
        ),
      );
      Widget activities() => recent.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'No activities yet.',
                textAlign: TextAlign.center,
                style: vlText(14, color: const Color(0xFF65708A)),
              ),
            )
          : Column(
              children: [
                for (final (i, a) in recent.indexed)
                  ActivityItem(a, first: i == 0),
              ],
            );

      final tabBody = switch (_tab) {
        'Overview' => VlCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const VlTile('Info'),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About',
                          style: vlText(19, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          v['about'] as String,
                          style: vlText(13.5, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              facts([
                fact(
                  'CalendarDays',
                  Live.on ? 'App Joined On' : 'Joined On',
                  v['joined'] as String,
                ),
                fact(
                  'UsersRound',
                  'Volunteer Type',
                  v['status'] == 'Student'
                      ? 'Student Volunteer'
                      : 'Other Volunteer',
                ),
              ]),
              if (Live.on) ...[
                const SizedBox(height: 10),
                facts([
                  fact(
                    'Mail',
                    'Email',
                    v['email'] == '' ? 'Not added yet' : v['email'] as String,
                  ),
                  fact(
                    'Phone',
                    'Phone',
                    v['phone'] == '' ? 'Not added yet' : v['phone'] as String,
                  ),
                ]),
              ],
            ],
          ),
        ),
        'Activity History' => VlCard(child: activities()),
        'Availability' => VlCard(
          child: facts([
            fact(
              'CalendarDays',
              Live.on ? 'Availability' : 'Preferred days',
              v['availability'] as String,
            ),
            fact('MapPin', 'Preferred area', v['location'] as String),
          ]),
        ),
        _ => VlCard(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Vl.cream2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const VlTile('FileText', small: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${(v['idDoc'] as Json)['type']}',
                        style: vlText(13.5, weight: FontWeight.w700),
                      ),
                      Text(
                        'ID Proof • ${(v['idDoc'] as Json)['size']}',
                        style: vlText(13.5),
                      ),
                    ],
                  ),
                ),
                const Lucide('CheckCircle2', size: 20, color: Vl.green),
                const SizedBox(width: 10),
                VlButton(
                  label: 'View',
                  icon: 'Eye',
                  kind: 'ghost',
                  height: 40,
                  fontSize: 14,
                  iconSize: 18,
                  padding: 14,
                  onTap: () {
                    setState(
                      () => _toast = 'Opening ${(v['idDoc'] as Json)['type']}',
                    );
                    showIdDocument(context, v);
                  },
                ),
              ],
            ),
          ),
        ),
      };

      return VolunteerFrame(
        overlays: [
          if (_toast.isNotEmpty)
            VlToast(text: _toast, onDone: () => setState(() => _toast = '')),
        ],
        children: [
          Row(
            children: [
              const _VlBack(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Volunteer Profile',
                        style: vlText(22, weight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Volunteer details and engagement',
                      style: vlText(14, color: Vl.navy),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'More options',
                onPressed: () => _more(v),
                icon: const Lucide('MoreVertical', size: 26, color: Vl.ink),
              ),
            ],
          ),
          VlCard(
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 36,
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: adImage(
                            v['photo'] as String,
                            semanticLabel: v['name'] as String,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 64,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF1C9),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'ID: ${v['id']}',
                                style: vlText(12, weight: FontWeight.w600),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                v['name'] as String,
                                style: vlText(22, weight: FontWeight.w800),
                              ),
                              StatusBadge(verified ? 'verified' : 'pending'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Vl.y2,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Lucide('Crown', size: 17, color: Vl.ink),
                                const SizedBox(width: 6),
                                Text(
                                  _tierOf(v),
                                  style: vlText(13.5, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final (icon, t) in [
                            ('UserRound', v['status'] as String),
                            (
                              workIcon(v['status'] as String),
                              v['org'] as String,
                            ),
                            ('MapPin', v['location'] as String),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Lucide(icon, size: 18, color: Vl.ink),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      t,
                                      style: vlText(13.5, color: Vl.navy),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.only(top: 10),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Vl.border)),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, (icon, color, b, label)) in [
                          (
                            'Sprout',
                            Vl.green,
                            '${v['activities']}',
                            'Volunteering Activities',
                          ),
                          (
                            'CalendarDays',
                            Vl.gold,
                            '${v['events']}',
                            'Events Attended',
                          ),
                          (
                            'Clock',
                            Vl.gold,
                            '${v['hours']} hrs',
                            'Total Service Time',
                          ),
                        ].indexed)
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: i > 0
                                    ? const Border(
                                        left: BorderSide(color: Vl.border),
                                      )
                                    : null,
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Lucide(icon, size: 20, color: color),
                                      const SizedBox(width: 6),
                                      Text(
                                        b,
                                        style: vlText(
                                          18,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    label,
                                    textAlign: TextAlign.center,
                                    style: vlText(
                                      11.5,
                                      color: const Color(0xFF4B5578),
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _profileButtons(v, small),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F3F6),
              borderRadius: BorderRadius.circular(999),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth:
                      math.min(MediaQuery.sizeOf(context).width, 520) - 32,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final t in _profileTabs.take(Live.on ? 3 : 4))
                      Semantics(
                        selected: _tab == t,
                        button: true,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: _tab == t
                                ? [cssShadow(0, 4, 12, rgba(255, 201, 0, 0.35))]
                                : null,
                          ),
                          child: Material(
                            color: _tab == t ? Vl.y : Colors.transparent,
                            shape: const StadiumBorder(),
                            child: InkWell(
                              customBorder: const StadiumBorder(),
                              onTap: () => setState(() => _tab = t),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 9,
                                ),
                                child: Text(
                                  t,
                                  style: vlText(12, weight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          tabBody,
          VlCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const VlTile('Sprout'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Recent Volunteer Activities',
                        style: vlText(17, weight: FontWeight.w800),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _tab = 'Activity History'),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'View All',
                              style: vlText(
                                14,
                                weight: FontWeight.w700,
                                color: Vl.navy,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Lucide(
                              'ArrowRight',
                              size: 18,
                              color: Vl.navy,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                activities(),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _profileButtons(Json v, bool small) {
    Widget b(String label, String icon, String kind, VoidCallback onTap) =>
        VlButton(
          label: label,
          icon: icon,
          kind: kind,
          height: 46,
          fontSize: 12,
          iconSize: 16,
          padding: 6,
          gap: 4,
          onTap: onTap,
        );
    final send = b('Send Announcement', 'Send', 'primary', () => _announce(v));
    final tier = b('Change Tier', 'BadgeCheck', 'ghost', () => _changeTier(v));
    final edit = b('Edit Details', 'Pencil', 'ghost', () => _edit(v));
    if (small) {
      return Column(
        children: [
          send,
          const SizedBox(height: 8),
          Row(
            children: [
              if (!Live.on) ...[
                Expanded(child: tier),
                const SizedBox(width: 8),
              ],
              Expanded(child: edit),
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(flex: 135, child: send),
        const SizedBox(width: 8),
        if (!Live.on) ...[
          Expanded(flex: 100, child: tier),
          const SizedBox(width: 8),
        ],
        Expanded(flex: 100, child: edit),
      ],
    );
  }
}

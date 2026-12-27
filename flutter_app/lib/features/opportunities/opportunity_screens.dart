import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/assets.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/services/guide_pdf.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';
import '../dashboard/sangamam_card.dart';
import 'fair_turn.dart';

/// Port of `opportunity-screens.tsx`.

Json getOpportunity(String id) {
  final all = MockData.I.additionalOpportunities;
  return all.firstWhere(
    (op) => op['id'] == id,
    orElse: () => Live.on || all.isEmpty ? missingOpportunity : all.first,
  );
}

const _guideIcons = [
  'Target',
  'Users',
  'ClipboardList',
  'CalendarDays',
  'Phone',
];

/// Copies the current in-app location (React copies `window.location.href`).
Future<void> copyCurrentLink(BuildContext context) async {
  final loc = GoRouterState.of(context).uri.toString();
  await Clipboard.setData(ClipboardData(text: loc));
}

// ---------------------------------------------------------------------------
// Opportunity card + list
// ---------------------------------------------------------------------------

class OpportunityCard extends StatelessWidget {
  const OpportunityCard({super.key, required this.op, required this.first});
  final Json op;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MaatramState>();
    final id = op['id'] as String;
    final registered = s.joined.contains(id);
    final capacity = (op['capacity'] as num).toInt();
    final count = (op['joined'] as num).toInt() +
        (!Live.on && registered ? 1 : 0);
    final trending = op['trending'] == true;
    final poster = isSangamamPoster(op['photo']);
    void open() => navTo(context, '/opportunities/$id');
    final label = registered
        ? 'Joined'
        : s.waitlisted.contains(id)
        ? 'On Waitlist'
        : count >= capacity
        ? 'Join Waitlist'
        : 'Contribute';

    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: MqColors.borderSoft),
        borderRadius: BorderRadius.circular(17),
        boxShadow: MqShadows.sm,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final photoW = c.maxWidth * 0.35;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      onTap: open,
                      child: SizedBox(
                        width: photoW,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: first ? 110 : 94,
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: poster
                                    ? const SangamamPoster(whole: true)
                                    : EventPhoto(
                                        op['photo'] as String,
                                        fit: BoxFit.cover,
                                        semanticLabel: op['name'] as String,
                                      ),
                              ),
                              if (trending)
                                Positioned(
                                  top: 7,
                                  left: 7,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MqColors.yellowPale,
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                    child: Text(
                                      '🔥 Trending',
                                      style: mqText(
                                        size: 9,
                                        weight: FontWeight.w700,
                                        color: MqColors.error,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 2,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: open,
                              child: Text(
                                op['name'] as String,
                                style: mqText(
                                  size: MediaQuery.sizeOf(context).width <= 370
                                      ? 12
                                      : 14,
                                  weight: FontWeight.w800,
                                  height: 1.3,
                                  color: MqColors.ink,
                                ),
                              ),
                            ),
                            SizedBox(height: first ? 5 : 4),
                            if (!first) const SizedBox(height: 10 - 4),
                            MaMeta(
                              location: op['location'] as String,
                              date: op['date'] as String,
                              time: op['time'] as String,
                            ),
                            SizedBox(height: first ? 5 : 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        const WidgetSpan(
                                          alignment:
                                              PlaceholderAlignment.middle,
                                          child: Lucide(
                                            'Users',
                                            size: 16,
                                            color: MqColors.ink,
                                          ),
                                        ),
                                        const WidgetSpan(
                                          child: SizedBox(width: 3),
                                        ),
                                        TextSpan(
                                          text: '$count / $capacity',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const TextSpan(
                                          text: ' Volunteers Joined',
                                        ),
                                      ],
                                    ),
                                    style: mqText(size: 8, color: MqColors.ink),
                                  ),
                                ),
                                // Beside the count, so it never covers a long place or time.
                                if (!trending)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MqColors.yellowPale,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      count >= capacity
                                          ? 'Full · Waitlist open'
                                          : '${capacity - count} Slots Left',
                                      style: mqText(
                                        size: 8,
                                        weight: FontWeight.w700,
                                        color: MqColors.ink,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            SizedBox(height: first ? 5 : 4),
                            MaProgress(value: count, max: capacity),
                            if (trending) ...[
                              SizedBox(height: first ? 5 : 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: MqColors.yellowPale,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: [
                                    const Lucide(
                                      'Users',
                                      size: 22,
                                      color: MqColors.ink,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${capacity - count} Slots Remaining!',
                                            style: mqText(
                                              size: 10,
                                              weight: FontWeight.w700,
                                              color: MqColors.ink,
                                            ),
                                          ),
                                          Text(
                                            'Click to contribute your volunteering.',
                                            style: mqText(
                                              size: 7,
                                              color: MqColors.navy,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            SizedBox(height: first ? 5 : 4),
                            const Spacer(),
                            MaPrimary(
                              onTap: open,
                              minHeight: 25,
                              padding: const EdgeInsets.all(4),
                              fontSize: 12,
                              child: Gap([
                                Text(label),
                                Lucide(
                                  registered ? 'Check' : 'ArrowRight',
                                  size: 17,
                                  color: MqColors.ink,
                                ),
                              ]),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class OpportunitiesScreen extends StatefulWidget {
  const OpportunitiesScreen({super.key});

  @override
  State<OpportunitiesScreen> createState() => _OpportunitiesScreenState();
}

class _OpportunitiesScreenState extends State<OpportunitiesScreen> {
  String _query = '';
  String _category = 'All';
  bool _search = false;
  bool _filter = false;
  String _city = 'All locations';

  static const _categories = [
    'All',
    'School Visits',
    'Admissions Support',
    'Physical Verification',
    'Mock Interviews',
    'Admission Panel Interviews',
  ];

  @override
  Widget build(BuildContext context) {
    final shown = MockData.I.additionalOpportunities
        .where(
          (op) =>
              op['status'] != 'Completed' &&
              (_category == 'All' || op['category'] == _category) &&
              (_city == 'All locations' || op['location'] == _city) &&
              '${op['name']} ${op['location']}'.toLowerCase().contains(
                _query.toLowerCase(),
              ),
        )
        .toList();
    return MaPage(
      active: 'Explore',
      children: [
        MaHeader(
          tools: [
            MaIconAction(
              icon: 'Search',
              label: 'Search opportunities',
              onTap: () => setState(() => _search = !_search),
            ),
            MaIconAction(
              icon: 'SlidersHorizontal',
              label: 'Filter opportunities',
              onTap: () => setState(() => _filter = !_filter),
            ),
          ],
        ),
        const MaHeading(
          title: 'Upcoming Opportunities',
          subtitle: 'Browse all active opportunities',
        ),
        if (_search)
          Container(
            height: 36,
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: MqColors.border),
              borderRadius: BorderRadius.circular(30),
              boxShadow: MqShadows.xs,
              color: Colors.white,
            ),
            child: Row(
              children: [
                const Lucide('Search', size: 18, color: MqColors.ink),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    style: mqText(size: 11, color: MqColors.ink),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Search opportunities…',
                      hintStyle: mqText(size: 11, color: MqColors.subtle),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_filter)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Location',
                  style: mqText(
                    size: 11,
                    weight: FontWeight.w600,
                    color: MqColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                MaSelect(
                  value: _city,
                  options: [
                    'All locations',
                    ...{
                      for (final op in MockData.I.additionalOpportunities)
                        if (op['status'] != 'Completed')
                          op['location'] as String,
                    },
                  ],
                  onChanged: (v) => setState(() => _city = v),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 17),
          child: Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (var i = 0; i < _categories.length; i++)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 105),
                  child: MaAction(
                    onTap: () => setState(() => _category = _categories[i]),
                    background: _category == _categories[i]
                        ? MqColors.yellow
                        : MqColors.surfaceWarm,
                    border: Border.all(
                      color: _category == _categories[i]
                          ? MqColors.yellow
                          : MqColors.divider,
                    ),
                    fontSize: 9,
                    minHeight: 27,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (i > 0) ...[
                          Lucide(
                            i == 1
                                ? 'GraduationCap'
                                : i == 3
                                ? 'ClipboardList'
                                : i == 4
                                ? 'Laptop'
                                : 'Users',
                            size: 15,
                            color: MqColors.ink,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(child: Text(_categories[i])),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          OpportunityCard(op: shown[i], first: i == 0),
        ],
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(25),
            child: Text(
              'No opportunities match your search.',
              textAlign: TextAlign.center,
              style: mqText(size: 12, color: MqColors.muted),
            ),
          ),
      ],
    );
  }
}

/// `.ma-field select` styled dropdown.
class MaSelect extends StatelessWidget {
  const MaSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
  });
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: MqColors.border),
        borderRadius: BorderRadius.circular(7),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: options.contains(value) ? value : null,
          isExpanded: true,
          isDense: true,
          hint: hint == null
              ? null
              : Text(hint!, style: mqText(size: 11, color: MqColors.subtle)),
          padding: const EdgeInsets.symmetric(vertical: 8),
          style: mqText(size: 11, color: MqColors.ink),
          icon: const Lucide('ChevronDown', size: 14, color: MqColors.ink),
          items: [
            for (final o in options) DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Details
// ---------------------------------------------------------------------------

/// The picture on top of the details. A poster shows all of its words.
class _PhotoBox extends StatelessWidget {
  const _PhotoBox({required this.poster, required this.child});
  final bool poster;
  final Widget child;

  @override
  Widget build(BuildContext context) => poster
      ? AspectRatio(aspectRatio: sangamamPosterRatio, child: child)
      : SizedBox(height: 123, child: child);
}

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, required this.id});
  final String id;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  bool _saved = false;
  String _feedback = '';
  final Set<int> _open = {};

  @override
  Widget build(BuildContext context) {
    final op = getOpportunity(widget.id);
    final id = op['id'] as String;
    final joined = context.watch<MaatramState>().joined.contains(id);
    final capacity = (op['capacity'] as num).toInt();
    final baseJoined = (op['joined'] as num).toInt();
    final isFull = capacity > 0 && baseJoined >= capacity;
    final time = (op['time'] as String).split(' – ');
    final guide = guideOf(op);
    // The sample events share one text; real events and Sangamam have their own.
    final own = Live.on || op['guide'] != null;

    Widget metric(String icon, String value, String sub, bool last) => Expanded(
      child: Container(
        decoration: last
            ? null
            : const BoxDecoration(
                border: Border(right: BorderSide(color: MqColors.divider)),
              ),
        child: Column(
          children: [
            Lucide(icon, size: 22, fill: MqColors.yellow, color: MqColors.ink),
            const SizedBox(height: 3),
            Text(
              value,
              textAlign: TextAlign.center,
              style: mqText(
                size: 11,
                weight: FontWeight.w500,
                color: MqColors.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: mqText(size: 8, color: MqColors.ink),
            ),
          ],
        ),
      ),
    );

    return MaPage(
      children: [
        MaHeader(
          back: '/opportunities',
          tools: [
            MaIconAction(
              icon: _saved ? 'Check' : 'Bookmark',
              label: _saved ? 'Remove bookmark' : 'Bookmark opportunity',
              onTap: () => setState(() => _saved = !_saved),
            ),
            MaIconAction(
              icon: 'Share2',
              label: 'Share opportunity',
              onTap: () {
                setState(() => _feedback = 'Opportunity link copied.');
                copyCurrentLink(context);
              },
            ),
          ],
        ),
        MaHeading.details(
          top: 3,
          title: 'Opportunity Details',
          subtitle: 'View complete details and contribute to this opportunity',
        ),
        _PhotoBox(
          poster: isSangamamPoster(op['photo']),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                EventPhoto(
                  id == 'palm-seeds' && !Live.on
                      ? 'hero'
                      : op['photo'] as String,
                  fit: BoxFit.cover,
                  semanticLabel: op['name'] as String,
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: MaCategory(
                    op['category'] as String,
                    background: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        MaHeading.details(
          title: op['name'] as String,
          subtitle: op['description'] as String,
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: MqColors.cream,
            borderRadius: BorderRadius.circular(13),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                metric('MapPin', op['location'] as String, '', false),
                metric('CalendarDays', op['date'] as String, '', false),
                metric(
                  'Clock3',
                  time.first,
                  time.length > 1 ? time[1] : '',
                  false,
                ),
                metric(
                  'Users',
                  '${baseJoined + (!Live.on && joined ? 1 : 0)} / $capacity',
                  'Volunteers Joined',
                  true,
                ),
              ],
            ),
          ),
        ),
        // About the event
        MaHeading.details(title: 'About the Event', titleSize: 16),
        LayoutBuilder(
          builder: (context, c) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          own
                              ? op['description'] as String
                              : 'A tree plantation drive aimed at planting palm seeds across designated areas to restore green cover, combat climate change and create a cleaner, healthier environment for our future generations. This initiative encourages student participation in hands-on environmental action, fostering a sense of responsibility towards nature and a sustainable tomorrow.',
                          style: mqText(
                            size: 9,
                            height: 1.3,
                            color: MqColors.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: isSangamamPoster(op['photo'])
                          ? SizedBox(
                              width: c.maxWidth * 0.34,
                              child: const AspectRatio(
                                aspectRatio: sangamamPosterRatio,
                                child: SangamamPoster(),
                              ),
                            )
                          : EventPhoto(
                              own ? op['photo'] as String : 'palm-team',
                              width: c.maxWidth * 0.27,
                              height: 75,
                              fit: BoxFit.cover,
                              semanticLabel: op['name'] as String,
                            ),
                    ),
                  ],
                ),
                MaAction(
                  onTap: () => setState(
                    () => _feedback = own
                        ? guide.first['text'] as String
                        : 'Every seed planted contributes to biodiversity and a greener community.',
                  ),
                  fontSize: 10,
                  minHeight: 18,
                  padding: EdgeInsets.zero,
                  child: const Gap([
                    Text('Read More'),
                    Lucide('ArrowRight', size: 17, color: MqColors.ink),
                  ]),
                ),
              ],
            );
          },
        ),
        MaHeading.details(
          title: 'Event Guide',
          subtitle: 'Complete details to help you participate effectively.',
          titleSize: 16,
        ),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            border: Border.all(color: MqColors.divider),
            borderRadius: BorderRadius.circular(12),
            color: MqColors.surfaceWarm,
          ),
          child: Column(
            children: [
              for (var i = 0; i < guide.length; i++)
                Container(
                  decoration: i == 0
                      ? null
                      : const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: MqColors.divider),
                          ),
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(
                          () => _open.contains(i)
                              ? _open.remove(i)
                              : _open.add(i),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 5,
                            horizontal: 3,
                          ),
                          child: LayoutBuilder(
                            builder: (context, c) {
                              return Row(
                                children: [
                                  Container(
                                    width: 22,
                                    height: 24,
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: MqColors.yellowPale,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Lucide(
                                      _guideIcons[i % _guideIcons.length],
                                      size: 18,
                                      color: MqColors.ink,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Container(
                                    width: (c.maxWidth - 22 - 12 - 21) * 0.3,
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        right: BorderSide(
                                          color: MqColors.divider,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      guide[i]['title'] as String,
                                      style: mqText(
                                        size: 10,
                                        weight: FontWeight.w700,
                                        color: MqColors.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      (guide[i]['text'] as String)
                                          .split('\n')
                                          .first,
                                      style: mqText(
                                        size: 8,
                                        height: 1.3,
                                        color: MqColors.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  AnimatedRotation(
                                    turns: _open.contains(i) ? 0.5 : 0,
                                    duration: const Duration(milliseconds: 150),
                                    child: const Lucide(
                                      'ChevronDown',
                                      size: 12,
                                      color: MqColors.ink,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      if (_open.contains(i))
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            guide[i]['text'] as String,
                            style: mqText(size: 10, color: MqColors.ink),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (isFull)
          FairTurnPanel(id: id, name: op['name'] as String)
        else
          Container(
            margin: const EdgeInsets.symmetric(vertical: 14),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: MqColors.successSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 25,
                  child: Lucide('Users', size: 23, color: MqColors.ink),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${capacity - baseJoined - (!Live.on && joined ? 1 : 0)} Slots Remaining!',
                        style: mqText(
                          size: 12,
                          weight: FontWeight.w700,
                          color: MqColors.ink,
                        ),
                      ),
                      Text(
                        own
                            ? 'Join in and make a difference.'
                            : 'Be a part of this green mission.',
                        style: mqText(size: 8, color: MqColors.ink),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const SizedBox(
                  width: 25,
                  child: Lucide('Users', size: 23, color: MqColors.ink),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${baseJoined + (!Live.on && joined ? 1 : 0)} / $capacity',
                        style: mqText(
                          size: 12,
                          weight: FontWeight.w700,
                          color: MqColors.ink,
                        ),
                      ),
                      Text(
                        'Slots Filled',
                        style: mqText(size: 8, color: MqColors.ink),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (_feedback.isNotEmpty) MaFeedback(_feedback),
        Padding(
          padding: const EdgeInsets.only(top: 13, bottom: 16),
          child: Column(
            children: [
              if (!isFull) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 115,
                      child: _Btn3D(
                        kind: _BtnKind.interested,
                        onTap: () => _openRegistration(context, op),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Lucide(
                              'HandHeart',
                              size: 20,
                              color: Color(0xFF0F172A),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  joined ? 'Joined' : 'Interested',
                                  style: mqText(
                                    size: 16,
                                    weight: FontWeight.w800,
                                    height: 1.15,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  '(Contribute)',
                                  style: mqText(
                                    size: 11.5,
                                    weight: FontWeight.w700,
                                    height: 1.15,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 100,
                      child: _Btn3D(
                        kind: _BtnKind.notInterested,
                        onTap: () => _openNotInterested(context, op),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide(
                                'XCircle',
                                size: 20,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Not Interested',
                                style:
                                    mqText(
                                      size: 15.5,
                                      weight: FontWeight.w800,
                                      color: Colors.white,
                                    ).copyWith(
                                      shadows: [
                                        const Shadow(
                                          offset: Offset(0, 1),
                                          blurRadius: 2,
                                          color: Color.fromRGBO(0, 0, 0, 0.22),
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
                ),
                const SizedBox(height: 14),
              ],
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: _Btn3D(
                    kind: _BtnKind.guide,
                    onTap: () => navTo(context, '/opportunities/$id/guide'),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Lucide(
                          'BookOpen',
                          size: 20,
                          color: Color(0xFF0F172A),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Read Guide',
                          style: mqText(
                            size: 16,
                            weight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openRegistration(BuildContext context, Json op) {
    if (Live.on) {
      final s = context.read<MaatramState>();
      if (s.joined.contains(op['id'])) {
        navTo(context, '/community/${op['id']}');
        return;
      }
      if (op['status'] != 'Upcoming') {
        setState(() => _feedback = 'Registration has closed for this event.');
        return;
      }
    }
    showRegistrationModal(context, op);
  }

  void _openNotInterested(BuildContext context, Json op) {
    final leaving =
        Live.on && context.read<MaatramState>().joined.contains(op['id']);
    showMaModal(
      context,
      title: 'Not interested confirmation',
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: const BoxDecoration(
                color: MqColors.yellowPale,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Lucide('XCircle', size: 30, color: MqColors.gold),
              ),
            ),
            Text(
              'Are you sure?',
              style: mqText(
                size: 18,
                weight: FontWeight.w800,
                height: 1.2,
                color: MqColors.ink,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: leaving
                          ? 'You are about to give up your place at '
                          : 'You are about to mark ',
                    ),
                    TextSpan(
                      text: op['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: leaving
                          ? '. It goes to the next volunteer in line.'
                          : ' as not interested. You can still come back and contribute later.',
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: mqText(size: 12, height: 1.45, color: MqColors.ink),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: MaAction(
                    onTap: () => Navigator.of(ctx).pop(),
                    minHeight: 40,
                    border: Border.all(color: MqColors.border),
                    child: const Text('No, Go Back'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MaPrimary(
                    minHeight: 40,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      if (leaving) {
                        final ok = await attempt(
                          context,
                          () => context.read<MaatramState>().cancel(
                            op['id'] as String,
                          ),
                        );
                        if (!ok || !context.mounted) return;
                        showMessage(context, 'Your registration is cancelled.');
                      }
                      navTo(context, '/opportunities');
                    },
                    child: const Text("Yes, I'm Sure"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _BtnKind { interested, notInterested, guide }

/// The three tactile 3D buttons of `.ma-detail-actions`.
class _Btn3D extends StatefulWidget {
  const _Btn3D({required this.kind, required this.onTap, required this.child});
  final _BtnKind kind;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Btn3D> createState() => _Btn3DState();
}

class _Btn3DState extends State<_Btn3D> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final (grad, border, ledge, glow, minH) = switch (widget.kind) {
      _BtnKind.interested => (
        const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE033), Color(0xFFFEC802), Color(0xFFE6B200)],
          stops: [0, 0.58, 1],
        ),
        const Color(0xFFD99B00),
        const Color(0xFFB87D00),
        rgba(234, 179, 8, 0.34),
        56.0,
      ),
      _BtnKind.notInterested => (
        const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF5555), Color(0xFFEE3232), Color(0xFFD62222)],
          stops: [0, 0.58, 1],
        ),
        const Color(0xFFB91C1C),
        const Color(0xFF9E1B1B),
        rgba(220, 38, 38, 0.28),
        56.0,
      ),
      _BtnKind.guide => (
        null,
        const Color(0xFFCBD5E1),
        const Color(0xFFCBD5E1),
        rgba(15, 23, 42, 0.08),
        50.0,
      ),
    };
    final ledgeH = _down ? 2.0 : (widget.kind == _BtnKind.guide ? 4.0 : 5.0);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          transform: Matrix4.translationValues(0, _down ? 3 : 0, 0),
          constraints: BoxConstraints(minHeight: minH),
          padding: EdgeInsets.symmetric(
            horizontal: widget.kind == _BtnKind.guide ? 22 : 12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            gradient: grad,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border, width: 1.5),
            boxShadow: [
              BoxShadow(color: ledge, offset: Offset(0, ledgeH)),
              cssShadow(0, _down ? 4 : 9, _down ? 10 : 18, glow),
            ],
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Registration modal + celebration
// ---------------------------------------------------------------------------

Future<void> showRegistrationModal(BuildContext context, Json op) async {
  final registered = await showMaModal<bool>(
    context,
    title: 'Registration Confirmation',
    builder: (ctx) => _RegistrationBody(op: op),
  );
  if (registered == true && context.mounted) {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (ctx, _, _) =>
          _RegistrationCelebration(op: op, rootContext: context),
    );
  }
}

class _RegistrationBody extends StatefulWidget {
  const _RegistrationBody({required this.op});
  final Json op;

  @override
  State<_RegistrationBody> createState() => _RegistrationBodyState();
}

class _RegistrationBodyState extends State<_RegistrationBody> {
  final _checks = [true, true, true, true];
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final op = widget.op;
    final acks = (MockData.I.mock['registrationAcknowledgements'] as List)
        .cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MaModalLogo(),
        const MaHeading.modal(
          title: 'Registration Confirmation',
          subtitle: 'Review the details before officially joining',
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: MqShadows.sm,
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              return Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: EventPhoto(
                      op['photo'] as String,
                      width: c.maxWidth * 0.31,
                      height: 82,
                      fit: BoxFit.cover,
                      semanticLabel: op['name'] as String,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          op['name'] as String,
                          style: mqText(
                            size: 12,
                            weight: FontWeight.w800,
                            height: 1.2,
                            color: MqColors.ink,
                          ),
                        ),
                        MaCategory(op['category'] as String),
                        const SizedBox(height: 5),
                        MaMeta(
                          location: op['location'] as String,
                          date: op['date'] as String,
                          time: op['time'] as String,
                          fontSize: 6,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              const Lucide(
                                'Users',
                                size: 13,
                                color: MqColors.ink,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${op['joined']} / ${op['capacity']} Volunteers Joined',
                                style: mqText(size: 7, color: MqColors.ink),
                              ),
                            ],
                          ),
                        ),
                        MaProgress(
                          value: op['joined'] as num,
                          max: op['capacity'] as num,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const MaHeading.modal(
          title: 'Confirm Your Registration',
          subtitle: 'By joining, you agree to the following.',
        ),
        for (var i = 0; i < acks.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: InkWell(
              onTap: () => setState(() => _checks[i] = !_checks[i]),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: Checkbox(
                      value: _checks[i],
                      onChanged: (v) => setState(() => _checks[i] = v ?? false),
                      activeColor: MqColors.yellow,
                      checkColor: MqColors.ink,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      acks[i],
                      style: mqText(size: 9, height: 1.4, color: MqColors.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const MaNotice(
          text:
              'Once you confirm, you will be added to the event community for all updates and coordination.',
        ),
        const SizedBox(height: 10),
        MaPrimary(
          onTap: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final ok = await attempt(
                    context,
                    () => context.read<MaatramState>().register(
                      op['id'] as String,
                    ),
                  );
                  if (!context.mounted) return;
                  setState(() => _busy = false);
                  if (ok) Navigator.of(context).pop(true);
                },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Lucide('HandHeart', size: 17, color: MqColors.ink),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_busy ? 'Registering…' : 'Yes, Register Me'),
                  Text(
                    'Join the opportunity',
                    style: mqText(
                      size: 9,
                      weight: FontWeight.w500,
                      color: MqColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              const Lucide('ArrowRight', size: 17, color: MqColors.ink),
            ],
          ),
        ),
        const SizedBox(height: 6),
        MaAction(
          onTap: () => Navigator.of(context).pop(false),
          width: double.infinity,
          minHeight: 28,
          border: Border.all(color: MqColors.border),
          child: const Gap([
            Lucide('XCircle', size: 17, color: MqColors.ink),
            Text('Cancel'),
          ]),
        ),
      ],
    );
  }
}

final _regConfetti = List.generate(32, (i) {
  const colors = [
    Color(0xFFFEC802),
    Color(0xFFFFD000),
    Color(0xFF20B83A),
    Color(0xFFFF8A00),
    Color(0xFF2B4EBC),
    Color(0xFFE53935),
  ];
  final angle = (i / 32) * math.pi * 2;
  final dist = 90 + (i % 6) * 28.0;
  return ConfettiPiece(
    tx: math.cos(angle) * dist,
    ty: math.sin(angle) * dist - 20,
    rot: ((i * 47) % 360).toDouble(),
    delay: (i % 8) * 0.035,
    color: colors[i % colors.length],
    w: 6 + (i % 3) * 3.0,
    h: 10 + (i % 4) * 3.0,
  );
});

class _RegistrationCelebration extends StatefulWidget {
  const _RegistrationCelebration({required this.op, required this.rootContext});
  final Json op;
  final BuildContext rootContext;

  @override
  State<_RegistrationCelebration> createState() =>
      _RegistrationCelebrationState();
}

class _RegistrationCelebrationState extends State<_RegistrationCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final op = widget.op;
    final s = MockData.I.student;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * 1.5;
        final fade = (t / 0.25).clamp(0.0, 1.0);
        final pop = const Cubic(
          0.2,
          1.4,
          0.4,
          1,
        ).transform((t / 0.45).clamp(0.0, 1.0));
        final badge = const Cubic(
          0.2,
          1.6,
          0.4,
          1,
        ).transform(((t - 0.1) / 0.6).clamp(0.0, 1.0));
        return Material(
          color: Color.fromRGBO(10, 14, 24, 0.65 * fade),
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            label: 'Registration confirmed celebration',
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Opacity(
                  opacity: pop.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - pop)),
                    child: Transform.scale(
                      scale: 0.82 + 0.18 * pop,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 360,
                          maxHeight: MediaQuery.sizeOf(context).height - 32,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: [
                              cssShadow(0, 20, 40, rgba(0, 0, 0, 0.25)),
                              const BoxShadow(
                                color: Color.fromRGBO(254, 200, 2, 0.25),
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          clipBehavior: Clip.hardEdge,
                          child: Stack(
                            children: [
                              SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  24,
                                  18,
                                  22,
                                ),
                                child: Column(
                                  children: [
                                    SizedBox(
                                      width: 130,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.center,
                                        children: [
                                          Opacity(
                                            opacity: badge.clamp(0.0, 1.0),
                                            child: Transform.rotate(
                                              angle:
                                                  -12 *
                                                  math.pi /
                                                  180 *
                                                  (1 - badge),
                                              child: Transform.scale(
                                                scale: 0.4 + 0.6 * badge,
                                                child: Image.asset(
                                                  asset(
                                                    '/src/assets/profile/golden-checkmark-badge.png',
                                                  ),
                                                  width: 130,
                                                  semanticLabel:
                                                      'Registration badge',
                                                ),
                                              ),
                                            ),
                                          ),
                                          ConfettiBurst(
                                            pieces: _regConfetti,
                                            elapsed: t,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: const Color(0xFFFDE68A),
                                        ),
                                      ),
                                      child: Text(
                                        '🎉 SEAT CONFIRMED',
                                        style: mqText(
                                          size: 10,
                                          weight: FontWeight.w800,
                                          color: const Color(0xFFB45309),
                                        ).copyWith(letterSpacing: 0.5),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 2,
                                        bottom: 3,
                                      ),
                                      child: Text(
                                        'Congratulations!',
                                        style: mqText(
                                          size: 24,
                                          weight: FontWeight.w900,
                                          height: 1.2,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: Text(
                                        'You are officially registered as a volunteer for',
                                        textAlign: TextAlign.center,
                                        style: mqText(
                                          size: 11.5,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      child: CustomPaint(
                                        painter: _DashedBox(),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFFBEB),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 6,
                                                ),
                                                child: Text(
                                                  op['name'] as String,
                                                  style: mqText(
                                                    size: 13.5,
                                                    weight: FontWeight.w800,
                                                    color: const Color(
                                                      0xFF0F172A,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: [
                                                  for (final (ic, v) in [
                                                    (
                                                      'CalendarDays',
                                                      op['date'],
                                                    ),
                                                    ('Clock3', op['time']),
                                                    ('MapPin', op['location']),
                                                  ])
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Lucide(
                                                          ic,
                                                          size: 13,
                                                          color: const Color(
                                                            0xFFD97706,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          '$v',
                                                          style: mqText(
                                                            size: 10.5,
                                                            color: const Color(
                                                              0xFF78350F,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Container(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                ),
                                                decoration: const BoxDecoration(
                                                  border: Border(
                                                    top: BorderSide(
                                                      color: Color(0xFFFDE68A),
                                                    ),
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text.rich(
                                                        TextSpan(
                                                          children: [
                                                            const TextSpan(
                                                              text:
                                                                  'Volunteer: ',
                                                            ),
                                                            TextSpan(
                                                              text:
                                                                  '${Live.on ? s['name'] : 'Sanjai R'} · ${s['maatramId']}',
                                                              style: const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        style: mqText(
                                                          size: 10.5,
                                                          color: const Color(
                                                            0xFF451A03,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 9,
                                                            vertical: 3,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                          0xFFDCFCE7,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              9999,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        '✓ Enrolled',
                                                        style: mqText(
                                                          size: 11,
                                                          weight:
                                                              FontWeight.w800,
                                                          color: const Color(
                                                            0xFF15803D,
                                                          ),
                                                        ),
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
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 16),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        children: [
                                          for (final (e, t2) in const [
                                            (
                                              '💬',
                                              'Community group chat unlocked',
                                            ),
                                            (
                                              '📍',
                                              'GPS geofence check-in pass active',
                                            ),
                                            (
                                              '🏆',
                                              'Hours eligible for volunteer certificate',
                                            ),
                                          ])
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 3,
                                                  ),
                                              child: Row(
                                                children: [
                                                  Text(
                                                    e,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      t2,
                                                      style: mqText(
                                                        size: 11,
                                                        weight: FontWeight.w600,
                                                        color: const Color(
                                                          0xFF334155,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: MqColors.yellow,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        boxShadow: [
                                          cssShadow(
                                            0,
                                            4,
                                            14,
                                            rgba(254, 200, 2, 0.45),
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        type: MaterialType.transparency,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          onTap: () {
                                            _close();
                                            final cid =
                                                Live.on ||
                                                    op['id'] == 'sangamam-2027'
                                                ? op['id']
                                                : op['id'] == 'palm-seeds'
                                                ? 'palm-plantation'
                                                : 'physical-verification';
                                            navTo(
                                              widget.rootContext,
                                              '/community/$cid',
                                            );
                                          },
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 48,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  'Enter Event Community & Chats',
                                                  style: mqText(
                                                    size: 13.5,
                                                    weight: FontWeight.w800,
                                                    color: const Color(
                                                      0xFF0F172A,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                const Lucide(
                                                  'ArrowRight',
                                                  size: 17,
                                                  color: Color(0xFF0F172A),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: _close,
                                      child: Text(
                                        'Done, Stay Here',
                                        style: mqText(
                                          size: 11.5,
                                          weight: FontWeight.w700,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                top: 12,
                                right: 12,
                                child: Semantics(
                                  button: true,
                                  label: 'Close',
                                  child: GestureDetector(
                                    onTap: _close,
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: MqColors.surface,
                                        shape: BoxShape.circle,
                                        boxShadow: MqShadows.sm,
                                      ),
                                      child: const Center(
                                        child: Lucide(
                                          'XCircle',
                                          size: 16,
                                          color: MqColors.ink,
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
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DashedBox extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFFCD34D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          const Radius.circular(14),
        ),
      );
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 4.5), p);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// Guide
// ---------------------------------------------------------------------------

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key, required this.id});
  final String id;

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  bool _saved = false;
  String _feedback = '';
  bool _busy = false;

  Future<void> _download(Json op) async {
    setState(() => _busy = true);
    try {
      await downloadGuide(op);
    } catch (e) {
      if (mounted) {
        setState(() => _feedback = 'Could not create the guide PDF: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _launch(Uri uri) async {
    if (!await launchUrl(uri) && mounted) {
      setState(
        () => _feedback =
            'No app available to open ${uri.scheme == 'tel' ? 'the dialer' : 'email'}.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final op = getOpportunity(widget.id);
    final guide = guideOf(op);
    final txt = mqText(size: 10, height: 1.35, color: MqColors.ink);
    return MaPage(
      children: [
        MaHeader(
          back: '/opportunities/${op['id']}',
          tools: [
            MaIconAction(
              icon: 'Share2',
              label: 'Share guide',
              onTap: () {
                setState(() => _feedback = 'Guide link copied.');
                copyCurrentLink(context);
              },
            ),
            MaIconAction(
              icon: _saved ? 'Check' : 'Bookmark',
              label: 'Bookmark guide',
              onTap: () => setState(() => _saved = !_saved),
            ),
          ],
        ),
        const MaHeading(
          title: 'Event Guide',
          subtitle: 'All the details you need to participate effectively',
        ),
        Container(
          margin: const EdgeInsets.only(top: 3, bottom: 18),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: MqShadows.sm,
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: EventPhoto(
                      op['photo'] as String,
                      width: c.maxWidth * 0.35,
                      height: 98,
                      fit: BoxFit.cover,
                      semanticLabel: op['name'] as String,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            op['name'] as String,
                            style: mqText(
                              size: 16,
                              weight: FontWeight.w800,
                              height: 1.2,
                              color: MqColors.ink,
                            ),
                          ),
                        ),
                        MaMeta(
                          location: op['location'] as String,
                          date: op['date'] as String,
                          time: op['time'] as String,
                        ),
                        const SizedBox(height: 12),
                        const MaCategory(
                          'Event Guide',
                          fontSize: 11,
                          weight: FontWeight.w800,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        for (var i = 0; i < guide.length; i++)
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
                    child: Center(
                      child: Lucide(
                        _guideIcons[i % _guideIcons.length],
                        size: 31,
                        color: MqColors.ink,
                      ),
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
                            guide[i]['title'] as String,
                            style: mqText(
                              size: 13,
                              weight: FontWeight.w800,
                              height: 1.2,
                              color: MqColors.ink,
                            ),
                          ),
                        ),
                        _guideBody(guide[i], txt),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_feedback.isNotEmpty) MaFeedback(_feedback),
        const SizedBox(height: 4),
        MaPrimary(
          onTap: _busy ? null : () => _download(op),
          child: Gap([
            const Lucide('Download', size: 17, color: MqColors.ink),
            Text(_busy ? 'Preparing…' : 'Download Guide'),
          ]),
        ),
      ],
    );
  }

  Widget _guideBody(Json g, TextStyle txt) {
    final title = g['title'] as String;
    final text = g['text'] as String;
    if (title == 'Responsibilities' || title == 'Preparation Requirements') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in text.split('\n'))
            Padding(
              padding: const EdgeInsets.only(left: 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 12,
                    child: Text(
                      '•',
                      style: txt.copyWith(color: MqColors.yellow),
                    ),
                  ),
                  Expanded(child: Text(t, style: txt)),
                ],
              ),
            ),
        ],
      );
    }
    if (title == 'Schedule') {
      return Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.only(left: 14),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: MqColors.yellow, width: 2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final t in text.split('\n'))
              Builder(
                builder: (context) {
                  final parts = t.split(' — ');
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: -20,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: MqColors.yellow,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: MqColors.yellowPale,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                parts.first,
                                style: mqText(
                                  size: 10,
                                  weight: FontWeight.w700,
                                  color: MqColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '– ${parts.length > 1 ? parts[1] : ''}',
                                style: txt,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      );
    }
    if (title == 'Contact Details') {
      // "Name · Role", then a phone number and an email when there are any.
      final lines = text.split('\n');
      final who = lines.first.split(' · ');
      final phone = lines.where((l) => RegExp(r'^\+?[\d ]{8,}$').hasMatch(l));
      final mail = lines.where((l) => l.contains('@'));
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(right: BorderSide(color: MqColors.divider)),
                ),
                child: Row(
                  children: [
                    const Lucide('UserRound', size: 16, color: MqColors.ink),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            who.first,
                            style: mqText(
                              size: 10,
                              weight: FontWeight.w700,
                              color: MqColors.ink,
                            ),
                          ),
                          if (who.length > 1)
                            Text(
                              who[1],
                              style: mqText(size: 9, color: MqColors.ink),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (phone.isEmpty && mail.isEmpty)
                    Text(
                      'Ask in the event community chat.',
                      style: mqText(size: 10, color: MqColors.ink),
                    ),
                  for (final p in phone)
                    _link(
                      'Phone',
                      p,
                      Uri.parse('tel:${p.replaceAll(' ', '')}'),
                    ),
                  if (phone.isNotEmpty && mail.isNotEmpty)
                    const SizedBox(height: 5),
                  for (final m in mail)
                    _link('Mail', m, Uri.parse('mailto:$m')),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Text(text, style: txt);
  }

  Widget _link(String icon, String label, Uri uri) => InkWell(
    onTap: () => unawaited(_launch(uri)),
    child: Row(
      children: [
        Lucide(icon, size: 16, color: MqColors.ink),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: mqText(size: 10, color: MqColors.ink)),
        ),
      ],
    ),
  );
}

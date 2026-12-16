import 'package:material_ui/material_ui.dart';

import '../../core/assets.dart';
import '../../core/data/mock_data.dart' show Json;
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/motion.dart';

const _poster = '/assets/dashboard/sangamam-2027.jpg';
const _portrait = '/assets/dashboard/sangamam-2027-portrait.jpg';

/// Width to height of the poster, so a box can fit it exactly.
const sangamamPosterRatio = 1672 / 941;

bool isSangamamPoster(Object? photo) => photo == _poster;

/// The Sangamam event among the open ones, or null until it is published. An
/// admin publishes it like any other event, with "Sangamam" in its name.
Json? sangamamEvent(List<Json> open) => open
    .where((e) => '${e['name']}'.toLowerCase().contains('sangamam'))
    .firstOrNull;

/// The conference poster. [whole] keeps every word visible in a box of another
/// shape, on the poster's own orange.
class SangamamPoster extends StatelessWidget {
  const SangamamPoster({super.key, this.whole = false});
  final bool whole;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF26A05), Color(0xFFE64A02)],
      ),
    ),
    child: Image.asset(
      asset(_poster),
      fit: whole ? BoxFit.contain : BoxFit.cover,
      filterQuality: FilterQuality.medium,
      semanticLabel:
          'Sangamam 2027, conference of Maatram Foundation. Learn through education.',
    ),
  );
}

/// The upright 4:5 poster, always shown whole.
class SangamamPortrait extends StatelessWidget {
  const SangamamPortrait({super.key});

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 4 / 5,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        asset(_portrait),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        semanticLabel:
            'Sangamam 2027, conference of Maatram Foundation. Learn through education.',
      ),
    ),
  );
}

/// "Upcoming Opportunities" on the dashboard: Sangamam 2027, with the 4:5
/// poster on the left and the details and button on the right. Seats and dates
/// come from the published [event]; before that it is only announced.
class SangamamCard extends StatelessWidget {
  const SangamamCard({super.key, required this.event});
  final Json? event;

  static const _ink = Color(0xFF0F172A), _soft = Color(0xFF475569);

  Widget _meta(String icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Lucide(icon, size: 13, color: const Color(0xFF64748B)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: mqText(
            size: 11,
            weight: FontWeight.w600,
            height: 1.35,
            color: _soft,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final e = event;
    void open() => navTo(
      context,
      e == null ? '/opportunities' : '/opportunities/${e['id']}',
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF0EFF0)),
        boxShadow: [cssShadow(0, 4, 12, rgba(0, 0, 0, 0.08))],
      ),
      child: LayoutBuilder(
        builder: (context, c) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: (c.maxWidth - 12) * 0.46,
                child: Center(
                  child: GestureDetector(
                    onTap: open,
                    child: const SangamamPortrait(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                // Title level with the poster's top, button with its bottom.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sangamam 2027 Volunteering',
                      style: mqText(
                        size: 16,
                        weight: FontWeight.w800,
                        height: 1.25,
                        letterSpacingEm: -0.035,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    if (e == null) ...[
                      Text(
                        'Be part of the team behind the conference of Maatram Foundation.',
                        style: mqText(size: 11.5, height: 1.4, color: _soft),
                      ),
                      const SizedBox(height: 6),
                      _meta('CalendarDays', 'Dates to be announced'),
                    ] else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _meta('MapPin', '${e['location']}'),
                          _meta('CalendarDays', '${e['date']}'),
                          _meta('Clock3', '${e['time']}'),
                        ],
                      ),
                      const SizedBox(height: 7),
                      _Seats(
                        joined: (e['joined'] as num).toInt(),
                        capacity: (e['capacity'] as num).toInt(),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _button(e == null ? 'See All' : 'Contribute', open),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback onTap) => PressScale(
    scale: 0.98,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: MqColors.yellow,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [cssShadow(0, 2, 8, rgba(254, 200, 2, 0.4))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: mqText(
                      size: 14,
                      weight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Lucide('ArrowRight', size: 18, color: _ink),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Seats extends StatelessWidget {
  const _Seats({required this.joined, required this.capacity});
  final int joined, capacity;

  @override
  Widget build(BuildContext context) {
    final left = (capacity - joined).clamp(0, capacity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Lucide('Users', size: 15, color: SangamamCard._ink),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '$joined / $capacity Joined',
                style: mqText(
                  size: 12,
                  weight: FontWeight.w700,
                  color: SangamamCard._ink,
                ),
              ),
            ),
          ],
        ),
        Container(
          width: double.infinity,
          height: 7,
          margin: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFEDE8DC),
            borderRadius: BorderRadius.circular(99),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: capacity == 0
                ? 0
                : (joined / capacity).clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: MqColors.yellow,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
        Text(
          left == 0 ? 'Waitlist open' : '$left Slots Remaining!',
          style: mqText(
            size: 12,
            weight: FontWeight.w800,
            height: 1.3,
            color: const Color(0xFFC2410C),
          ),
        ),
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';

/// Port of `fair-turn.tsx` — RESERVE waitlist with Fair Turn credits.
class FairTurnPanel extends StatelessWidget {
  const FairTurnPanel({super.key, required this.id, required this.name});
  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MaatramState>();
    final ft = MockData.I.fairTurn;
    final waiting = s.waitlisted.contains(id);
    final promoted = s.promoted.contains(id);
    final queue = jsonList((ft['waitlists'] as Json)[id]);
    // The server sends the real queue in order, with me in it.
    final mine = queue.indexWhere((q) => q['me'] == true);
    final ahead = Live.on
        ? (mine < 0 ? queue.length : mine)
        : math.max(0, queueAhead(id, s.credits) - (s.freedSlots[id] ?? 0));

    BoxDecoration box({bool won = false}) => BoxDecoration(
      color: won ? MqColors.successSoft : MqColors.surfaceWarm,
      border: Border.all(color: won ? MqColors.success : MqColors.borderSoft),
      borderRadius: BorderRadius.circular(24),
    );

    if (promoted) {
      return Semantics(
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 14),
          padding: const EdgeInsets.all(12),
          decoration: box(won: true),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Lucide('Sparkles', size: 16, color: MqColors.ink),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your Fair Turn came through!',
                      style: mqText(
                        size: 12,
                        weight: FontWeight.w700,
                        color: MqColors.navy,
                      ),
                    ),
                    Text(
                      'A slot opened for $name and was given to you first. You are now registered, and your Fair Turn credits have been used.',
                      style: mqText(
                        size: 10,
                        height: 1.4,
                        color: MqColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final credits = s.credits;
    return Semantics(
      label: 'Fair Turn waitlist',
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 14),
        padding: const EdgeInsets.all(12),
        decoration: box(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Lucide('Scale', size: 16, color: MqColors.ink),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'All slots are filled. The RESERVE waitlist is open.',
                        style: mqText(
                          size: 12,
                          weight: FontWeight.w700,
                          color: MqColors.navy,
                        ),
                      ),
                      Text(
                        'When someone cancels, the slot goes to the next person in the Fair Turn queue, not to whoever taps fastest.',
                        style: mqText(
                          size: 10,
                          height: 1.4,
                          color: MqColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: MqColors.yellowPale,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Lucide(
                        'ShieldCheck',
                        size: 16,
                        color: MqColors.navy,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$credits Fair Turn credit${credits == 1 ? '' : 's'}',
                        style: mqText(
                          size: 11,
                          weight: FontWeight.w700,
                          color: MqColors.navy,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  'Last served: ${ft['myLastServed']}',
                  style: mqText(size: 10, color: MqColors.muted),
                ),
              ],
            ),
            if (credits > 0) ...[
              const SizedBox(height: 10),
              for (final h in jsonList(ft['history'])) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${h['event']} · ${h['date']}',
                        style: mqText(size: 10, color: MqColors.ink),
                      ),
                      Text(
                        '${h['note']} · +${h['credit']}',
                        style: mqText(
                          size: 10,
                          weight: FontWeight.w600,
                          color: MqColors.successDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 10),
            if (waiting) ...[
              Semantics(
                label: 'Waitlist order',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < math.min(ahead, queue.length); i++)
                      _queueRow(
                        i + 1,
                        queue[i]['name'] as String,
                        '${queue[i]['credits']} cr · ${queue[i]['level']}',
                      ),
                    _queueRow(ahead + 1, 'You', '$credits cr', me: true),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Lucide('Hourglass', size: 16, color: MqColors.ink),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'You are '),
                          TextSpan(
                            text: '#${ahead + 1}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text:
                                ' in line${ahead == 0 ? ', so you get the next free slot.' : '.'}',
                          ),
                        ],
                      ),
                      style: mqText(size: 11, color: MqColors.ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!Live.on) ...[
                MaPrimary(
                  onTap: () => context.read<MaatramState>().freeSlot(id),
                  child: const Text('Simulate a cancellation'),
                ),
                const SizedBox(height: 6),
              ],
              MaAction(
                onTap: () => attempt(
                  context,
                  () => context.read<MaatramState>().cancel(id),
                ),
                width: double.infinity,
                minHeight: 28,
                border: Border.all(color: MqColors.border),
                child: const Gap([
                  Lucide('UserMinus', size: 16, color: MqColors.ink),
                  Text('Leave waitlist'),
                ], gap: 8),
              ),
            ] else
              MaPrimary(
                onTap: () => attempt(
                  context,
                  () => context.read<MaatramState>().joinWaitlist(id),
                ),
                child: const Gap([
                  Lucide('Hourglass', size: 16, color: MqColors.ink),
                  Text('Join RESERVE Waitlist'),
                ], gap: 8),
              ),
          ],
        ),
      ),
    );
  }

  Widget _queueRow(int n, String name, String meta, {bool me = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Text(
              '$n.',
              style: mqText(size: 11, color: me ? MqColors.navy : MqColors.ink),
            ),
          ),
          Container(
            padding: me
                ? const EdgeInsets.symmetric(horizontal: 6, vertical: 1)
                : EdgeInsets.zero,
            decoration: me
                ? BoxDecoration(
                    color: MqColors.yellowPale,
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: Text(
              name,
              style: mqText(
                size: 11,
                weight: FontWeight.w600,
                color: me ? MqColors.navy : MqColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(meta, style: mqText(size: 11, color: MqColors.muted)),
          ),
        ],
      ),
    );
  }
}

/// Trust ladder: progression that unlocks real responsibilities at Maatram.
class TrustLadder extends StatelessWidget {
  const TrustLadder({super.key});

  @override
  Widget build(BuildContext context) {
    final levels = MockData.I.trustLevels;
    final t = MockData.I.myTrust;
    final level = (t['level'] as num).toInt();
    final done = t['done'] as num;
    final needed = t['needed'] as num;
    final pct = (done / needed * 100).round();
    final next = level + 1 < levels.length ? levels[level + 1] : null;
    return Semantics(
      label: 'Volunteer trust level',
      child: Container(
        margin: const EdgeInsets.only(top: 8, bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: MqColors.borderSoft),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              levels[level]['name'] as String,
              style: mqText(
                size: 14,
                weight: FontWeight.w700,
                color: MqColors.navy,
              ),
            ),
            if (next != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 6),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$done/$needed toward '),
                      TextSpan(
                        text: next['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ': unlocks ${next['unlocks']}'),
                    ],
                  ),
                  style: mqText(size: 10, color: MqColors.muted),
                ),
              ),
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: MqColors.divider,
                borderRadius: BorderRadius.circular(999),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: pct / 100,
                child: Container(
                  decoration: BoxDecoration(
                    color: MqColors.gold,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < levels.length; i++)
              _step(
                levels[i],
                i < level
                    ? 'done'
                    : i == level
                    ? 'now'
                    : 'locked',
              ),
          ],
        ),
      ),
    );
  }

  Widget _step(Json l, String state) {
    final bg = switch (state) {
      'done' => MqColors.success,
      'now' => MqColors.gold,
      _ => MqColors.divider,
    };
    final fg = switch (state) {
      'done' => Colors.white,
      'now' => MqColors.navy,
      _ => MqColors.muted,
    };
    return Opacity(
      opacity: state == 'locked' ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Center(
                child: Lucide(
                  state == 'locked' ? 'Lock' : 'Check',
                  size: 11,
                  color: fg,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l['name'] as String,
                    style: mqText(
                      size: 11,
                      weight: FontWeight.w700,
                      color: state == 'now' ? MqColors.navy : MqColors.ink,
                    ),
                  ),
                  Text(
                    '${l['unlocks']} · ${l['need']}',
                    style: mqText(size: 9.5, color: MqColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/backend/adventure_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/motion.dart';
import 'adventures.dart';

/// "Volunteer Adventures" on the dashboard: six cards to scroll sideways.
class AdventuresSection extends StatefulWidget {
  const AdventuresSection({super.key});

  @override
  State<AdventuresSection> createState() => _AdventuresSectionState();
}

class _AdventuresSectionState extends State<AdventuresSection> {
  @override
  void initState() {
    super.initState();
    unawaited(AdventureStore.I.load());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 18,
              decoration: BoxDecoration(
                color: MqColors.yellow,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Volunteer Adventures',
                style: mqText(
                  size: 15,
                  height: 1.2,
                  letterSpacingEm: -0.03,
                  weight: FontWeight.w800,
                  color: const Color(0xFF090A0E),
                ),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 2, 10),
        child: Text(
          'Play. Experience. Learn. Create a Change.',
          style: mqText(size: 12, color: const Color(0xFF475569)),
        ),
      ),
      SizedBox(
        height: 272,
        child: ListenableBuilder(
          listenable: AdventureStore.I,
          builder: (context, _) => ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            itemCount: adventures.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) =>
                AdventureCard(adventure: adventures[i], number: i + 1),
          ),
        ),
      ),
      ListenableBuilder(
        listenable: AdventureStore.I,
        builder: (context, _) {
          final store = AdventureStore.I;
          for (final a in adventures) {
            final ref = store.pass(a.id)['ref'];
            final text = ref != null
                ? '${a.title} Priority Pass $ref is registered.'
                : store.passWaiting(a.id)
                ? 'Your ${a.title} Priority Pass request waits for the internet.'
                : null;
            if (text == null) continue;
            return Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
              child: Text(
                text,
                style: mqText(
                  size: 12,
                  height: 1.4,
                  weight: FontWeight.w600,
                  color: const Color(0xFF475569),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    ],
  );
}

/// One adventure: its picture from the game world, name and what can be done.
class AdventureCard extends StatelessWidget {
  const AdventureCard({
    super.key,
    required this.adventure,
    required this.number,
  });

  final Adventure adventure;
  final int number;

  @override
  Widget build(BuildContext context) {
    final a = adventure, store = AdventureStore.I;
    final done = a.live && store.completed(a.id);
    final action = !a.live
        ? 'Coming Soon'
        : done
        ? 'Play Again'
        : store.started(a.id)
        ? 'Continue'
        : 'Play Now';
    final card = Container(
      width: 186,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: a.live ? MqColors.yellow : const Color(0xFFE7E1D3),
          width: a.live ? 2 : 1,
        ),
        boxShadow: [cssShadow(0, 6, 14, rgba(60, 40, 0, a.live ? 0.2 : 0.1))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(a.image, fit: BoxFit.cover, excludeFromSemantics: true),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.28, 0.5, 1],
                colors: [
                  Color(0x59000000),
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xF20B0803),
                ],
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: 9,
            child: Text(
              number.toString().padLeft(2, '0'),
              style: mqText(
                size: 22,
                weight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          if (done)
            Positioned(
              right: 9,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF12862A),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Completed',
                  style: mqText(
                    size: 10,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  maxLines: 2,
                  style: mqText(
                    size: 16,
                    height: 1.2,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  a.tagline,
                  maxLines: 2,
                  style: mqText(
                    size: 12,
                    height: 1.3,
                    color: const Color(0xFFF5E9CB),
                  ),
                ),
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: a.live ? MqColors.yellow : const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    action,
                    style: mqText(
                      size: 12,
                      weight: FontWeight.w800,
                      color: a.live ? MqColors.ink : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    void play() => navTo(context, '/adventures/${a.id}');
    return Semantics(
      button: a.live,
      enabled: a.live,
      label: '${a.title}. ${a.tagline} $action.',
      excludeSemantics: true,
      onTap: a.live ? play : null,
      child: a.live
          ? GestureDetector(
              onTap: play,
              child: PressScale(child: card),
            )
          : card,
    );
  }
}

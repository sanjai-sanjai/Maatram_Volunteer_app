import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/backend/live.dart';
import '../../core/routing/nav.dart';
import '../../core/state/admin_state.dart';
import '../../shared/icons/lucide.dart';
import 'admin_ui.dart';

/// Port of `src/routes/admin.opportunities.published.tsx`.
class PublishedScreen extends StatefulWidget {
  const PublishedScreen({super.key});

  @override
  State<PublishedScreen> createState() => _PublishedScreenState();
}

class _PublishedScreenState extends State<PublishedScreen> {
  String _note = '';

  /// `navigator.share` → native share sheet; clipboard fallback like React.
  Future<void> _share(AdminEvent ev) async {
    final text =
        'Join "${ev.name}" on ${ev.date} at ${ev.fullLocation} with Maatram Foundation!';
    try {
      final r = await SharePlus.instance.share(
        ShareParams(title: ev.name, text: text),
      );
      if (r.status == ShareResultStatus.dismissed && mounted) {
        setState(() => _note = 'Sharing was cancelled.');
      }
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => _note = 'Event details copied to clipboard.');
    }
  }

  void _preview(AdminEvent ev, AdminState admin) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
          ),
          child: Semantics(
            label: 'Event preview',
            scopesRoute: true,
            explicitChildNodes: true,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  20 + MediaQuery.paddingOf(ctx).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Volunteer view',
                            style: adText(20, weight: FontWeight.w700),
                          ),
                        ),
                        AdRoundBtn(
                          icon: 'X',
                          label: 'Close',
                          onTap: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: adImage(
                        ev.image,
                        height: 200,
                        width: double.infinity,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(ev.name, style: adText(17, weight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Text(
                      '${ev.fullLocation} · ${ev.date} · ${ev.time}',
                      style: adText(14, color: Ad.navy),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      ev.description.isNotEmpty
                          ? ev.description
                          : 'Join fellow volunteers to plant palm seeds and restore green cover.',
                      style: adText(14, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${ev.registered} of ${ev.needed} volunteers registered',
                      style: adText(13, color: Ad.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final ev = admin.published ?? admin.current;
    Widget shortcut(String icon, String label, VoidCallback onTap) => Expanded(
      child: AdCard(
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Ad.yellowSoft,
                shape: BoxShape.circle,
              ),
              child: Center(child: Lucide(icon, size: 20, color: Ad.ink)),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: adText(12, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
    return AdminFrame(
      gradient: const RadialGradient(
        center: Alignment(0, -0.64),
        radius: 1.1,
        colors: [Ad.cream, Colors.white],
        stops: [0, 0.55],
      ),
      children: [
        const PageHeader(
          back: '/admin',
          title: 'Opportunity Published',
          sub: 'Your volunteering event is now live!',
        ),
        SizedBox(
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 90,
                child: Container(
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.elliptical(400, 90),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFF0C2), Ad.cream],
                    ),
                  ),
                ),
              ),
              Image.asset(
                'assets/src/admin/megaphone-success.png',
                width: 220,
                height: 220,
                fit: BoxFit.contain,
                semanticLabel: 'Published',
              ),
            ],
          ),
        ),
        Text(
          'Opportunity Published!',
          textAlign: TextAlign.center,
          style: adText(26, weight: FontWeight.w700, letterSpacingEm: -0.02),
        ),
        Transform.translate(
          offset: const Offset(0, -6),
          child: Text(
            'The event has been successfully created and is now live for volunteers to join.',
            textAlign: TextAlign.center,
            style: adText(15, color: Ad.navy),
          ),
        ),
        EventSummaryCard(
          name: ev.name,
          category: ev.category,
          fullLocation: ev.fullLocation,
          date: ev.date,
          time: ev.time,
          needed: ev.needed,
          image: ev.image,
          badge: const AdChip('Live', tone: ChipTone.live),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              shortcut('Eye', 'View Event', () => _preview(ev, admin)),
              const SizedBox(width: 8),
              shortcut('Share2', 'Share', () => _share(ev)),
              const SizedBox(width: 8),
              shortcut(
                'UsersRound',
                'View Community',
                () => navTo(context, '/admin/manage/communities'),
              ),
              const SizedBox(width: 8),
              shortcut(
                'ChartNoAxesColumnIncreasing',
                'Track Registrations',
                () => navTo(context, '/admin/manage/events'),
              ),
            ],
          ),
        ),
        if (_note.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              _note,
              textAlign: TextAlign.center,
              style: adText(13, color: Ad.muted),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Ad.greenSoft,
            border: Border.all(color: const Color(0xFFBFE9C4)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Lucide('UsersRound', size: 20, color: Ad.greenDark),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'Volunteers can now discover '),
                      TextSpan(
                        text: 'and',
                        style: TextStyle(color: Ad.greenDark),
                      ),
                      TextSpan(text: ' register for this opportunity.'),
                    ],
                  ),
                  style: adText(14, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        AdButton(
          label: 'Send Announcement',
          icon: 'Megaphone',
          minHeight: 54,
          fontSize: 15,
          onTap: Live.on && ev.id.isEmpty
              ? null
              : () {
                  admin.resetDraft();
                  navTo(
                    context,
                    '/admin/pulse/targeting?event=${Uri.encodeQueryComponent(ev.id)}',
                  );
                },
        ),
      ],
    );
  }
}

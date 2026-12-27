import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';
import '../opportunities/opportunity_screens.dart' show getOpportunity;

/// Dedicated volunteer notification inbox connected to Supabase RLS + Realtime.
class VolunteerNotificationsScreen extends StatefulWidget {
  const VolunteerNotificationsScreen({super.key});

  @override
  State<VolunteerNotificationsScreen> createState() =>
      _VolunteerNotificationsScreenState();
}

class _VolunteerNotificationsScreenState
    extends State<VolunteerNotificationsScreen> {
  final Set<String> _registering = {};
  bool _markingRead = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<MaatramState>().loadNotifications();
    });
  }

  Future<void> _markAllRead() async {
    if (_markingRead) return;
    setState(() => _markingRead = true);
    try {
      await context.read<MaatramState>().markAllNotificationsRead();
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _markingRead = false);
    }
  }

  Future<void> _register(String eventId) async {
    if (_registering.contains(eventId)) return;
    setState(() => _registering.add(eventId));
    try {
      await context.read<MaatramState>().register(eventId);
      if (mounted) {
        showMessage(context, 'Registration updated.');
      }
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _registering.remove(eventId));
    }
  }

  Future<void> _joinWaitlist(String eventId) async {
    if (_registering.contains(eventId)) return;
    setState(() => _registering.add(eventId));
    try {
      await context.read<MaatramState>().joinWaitlist(eventId);
      if (mounted) {
        showMessage(context, 'Added to reserve waitlist.');
      }
    } catch (e) {
      if (mounted) showMessage(context, accountError(e));
    } finally {
      if (mounted) setState(() => _registering.remove(eventId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MaatramState>();
    final items = s.notifications;
    final unread = s.unreadNotificationCount;

    return MqScreen(
      deco: Deco.tr,
      footer: Footer.waves,
      children: [
        const TopNav(back: '/dashboard'),
        const SizedBox(height: 16),
        const MqTitle(['Your ', HlText('Notifications')], size: TitleSize.lg),
        const SizedBox(height: 6),
        MqSub(
          Live.on
              ? 'Live announcements and event updates for your account.'
              : 'Sample announcements (sign in for your live notifications).',
          marginTop: 0,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: unread > 0 ? MqColors.yellowSoft : MqColors.surfaceWarm,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: unread > 0 ? MqColors.gold : MqColors.border,
                ),
              ),
              child: Text(
                unread > 0 ? '$unread unread' : 'All caught up',
                style: mqText(
                  size: 11,
                  weight: FontWeight.w700,
                  color: MqColors.ink,
                ),
              ),
            ),
            const Spacer(),
            if (unread > 0)
              Semantics(
                button: true,
                label: 'Mark all read',
                child: InkWell(
                  onTap: _markingRead ? null : _markAllRead,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: MqColors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: MqColors.ink),
                    ),
                    child: Text(
                      _markingRead ? 'Marking…' : 'Mark all read',
                      style: mqText(
                        size: 11,
                        weight: FontWeight.w700,
                        color: MqColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (s.notificationsLoading && items.isEmpty)
          const _StatusCard(
            icon: 'LoaderCircle',
            title: 'Loading notifications…',
            message: 'Fetching your latest announcements.',
            loading: true,
          )
        else if (s.notificationsError != null && items.isEmpty)
          _StatusCard(
            icon: 'AlertTriangle',
            title: 'Could not load notifications',
            message: accountError(s.notificationsError!),
            actionLabel: 'Retry',
            onAction: () => s.loadNotifications(),
          )
        else if (items.isEmpty)
          _StatusCard(
            icon: 'Bell',
            title: 'No notifications yet',
            message:
                'Announcements and event updates for your tier will appear here.',
            actionLabel: 'Browse Opportunities',
            onAction: () => navTo(context, '/opportunities'),
          )
        else ...[
          if (s.notificationsError != null) ...[
            _StatusCard(
              icon: 'AlertTriangle',
              title: 'Could not refresh notifications',
              message: accountError(s.notificationsError!),
              actionLabel: 'Retry',
              onAction: () => s.loadNotifications(),
            ),
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < items.length; i++) ...[
            Enter(
              dy: 10,
              ms: 220 + math.min(i, 6) * 40,
              child: _NotificationCard(
                key: ValueKey('notif-${items[i].id}'),
                note: items[i],
                joinedIds: s.joined,
                waitlistedIds: s.waitlisted,
                busy:
                    items[i].eventId != null &&
                    _registering.contains(items[i].eventId),
                onViewDetails: (link) => navTo(context, link),
                onRegister: _register,
                onJoinWaitlist: _joinWaitlist,
              ),
            ),
            if (i < items.length - 1) const SizedBox(height: 12),
          ],
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.message,
    this.loading = false,
    this.actionLabel,
    this.onAction,
  });

  final String icon;
  final String title;
  final String message;
  final bool loading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MqColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MqColors.border),
        boxShadow: [cssShadow(0, 6, 20, rgba(0, 0, 0, 0.05))],
      ),
      child: Column(
        children: [
          if (loading)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: MqColors.ink,
              ),
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: MqColors.yellowSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Lucide(icon, size: 22, color: MqColors.ink),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: mqText(size: 15, weight: FontWeight.w700, color: MqColors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: mqText(size: 12, color: MqColors.navy, height: 1.45),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            _ActionButton(label: actionLabel!, filled: true, onTap: onAction!),
          ],
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    super.key,
    required this.note,
    required this.joinedIds,
    required this.waitlistedIds,
    required this.busy,
    required this.onViewDetails,
    required this.onRegister,
    required this.onJoinWaitlist,
  });

  final VolunteerNotification note;
  final List<String> joinedIds;
  final List<String> waitlistedIds;
  final bool busy;
  final ValueChanged<String> onViewDetails;
  final ValueChanged<String> onRegister;
  final ValueChanged<String> onJoinWaitlist;

  @override
  Widget build(BuildContext context) {
    final eventId = note.eventId;
    final Json? op = () {
      if (eventId == null || eventId.isEmpty) return null;
      final candidate = getOpportunity(eventId);
      if (candidate['id']?.toString() != eventId) return null;
      return candidate;
    }();

    final isJoined = eventId != null && joinedIds.contains(eventId);
    final isWaitlisted = eventId != null && waitlistedIds.contains(eventId);
    final baseJoined = (op?['joined'] as num?)?.toInt() ?? 0;
    final capacity = (op?['capacity'] as num?)?.toInt() ?? 0;
    final currentJoined = baseJoined + (!Live.on && isJoined ? 1 : 0);
    final isFull = capacity > 0 && currentJoined >= capacity;
    final isCancelled = op?['status'] == 'Cancelled';
    final detailsLink =
        (note.link != null && note.link!.isNotEmpty)
            ? note.link!
            : (eventId != null ? '/opportunities/$eventId' : null);

    final heading = isCancelled
        ? 'Event Cancelled'
        : op != null
        ? 'New Opportunity'
        : 'Announcement';
    final eventTitle = op?['name']?.toString() ?? '';
    final shortDesc = isFull
        ? 'The event is now full.'
        : (op?['description']?.toString().trim().isNotEmpty == true
              ? op!['description'].toString().trim()
              : note.text);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: note.read ? MqColors.white : const Color(0xFFFFFCF0),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: note.read ? MqColors.border : MqColors.yellow,
          width: note.read ? 1 : 1.5,
        ),
        boxShadow: [cssShadow(0, 6, 20, rgba(0, 0, 0, 0.05))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Image.asset(
                  a('brand/maatram-foundation-logo.png'),
                  fit: BoxFit.contain,
                  semanticLabel: 'Maatram',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        heading,
                        style: mqText(
                          size: 13.5,
                          weight: FontWeight.w700,
                          color: MqColors.ink,
                        ),
                      ),
                    ),
                    if (!note.read) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        label: 'Unread notification',
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: MqColors.gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                    if (note.tier != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: MqColors.yellowSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Tier ${note.tier}',
                          style: mqText(
                            size: 10,
                            weight: FontWeight.w700,
                            color: MqColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (note.time.isNotEmpty)
                Text(
                  note.time,
                  style: mqText(size: 10.5, color: MqColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (eventTitle.isNotEmpty) ...[
            Text(
              eventTitle,
              style: mqText(
                size: 15,
                weight: FontWeight.w800,
                color: MqColors.ink,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            shortDesc,
            style: mqText(
              size: 12.5,
              weight: FontWeight.w500,
              color: MqColors.navy,
              height: 1.4,
            ),
          ),
          if (op != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if ((op['date']?.toString() ?? '').isNotEmpty)
                  _InfoChip(
                    icon: 'CalendarDays',
                    label: op['date'].toString(),
                  ),
                if ((op['location']?.toString() ?? '').isNotEmpty)
                  _InfoChip(
                    icon: 'MapPin',
                    label: op['location'].toString(),
                  ),
                _CountBadge(
                  joined: currentJoined,
                  capacity: capacity,
                  isFull: isFull || isCancelled,
                ),
              ],
            ),
          ],
          if (detailsLink != null || op != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (detailsLink != null)
                  Expanded(
                    child: _ActionButton(
                      label: 'View Details',
                      filled: false,
                      onTap: () => onViewDetails(detailsLink),
                    ),
                  ),
                if (detailsLink != null && op != null && eventId != null)
                  const SizedBox(width: 8),
                if (op != null && eventId != null)
                  Expanded(
                    child: _ActionButton(
                      label: isCancelled
                          ? 'Cancelled'
                          : isJoined
                          ? 'Joined'
                          : isWaitlisted
                          ? 'On Waitlist'
                          : isFull
                          ? (busy ? 'Joining…' : 'Join Waitlist')
                          : busy
                          ? 'Registering…'
                          : 'Register Now',
                      filled: true,
                      disabled: isCancelled || isJoined || isWaitlisted || busy,
                      onTap: () => isFull
                          ? onJoinWaitlist(eventId)
                          : onRegister(eventId),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});
  final String icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: MqColors.borderSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lucide(icon, size: 12, color: MqColors.ink),
          const SizedBox(width: 5),
          Text(
            label,
            style: mqText(
              size: 11,
              weight: FontWeight.w500,
              color: MqColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.joined,
    required this.capacity,
    required this.isFull,
  });

  final int joined;
  final int capacity;
  final bool isFull;

  @override
  Widget build(BuildContext context) {
    final bg = isFull ? const Color(0xFFFEE2E2) : MqColors.yellowPale;
    final fg = isFull ? const Color(0xFFB91C1C) : MqColors.ink;
    final countText = capacity > 0 ? '$joined/$capacity' : '$joined';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lucide('Users', size: 13, color: fg),
          const SizedBox(width: 5),
          Text(
            isFull ? '$countText Full' : countText,
            style: mqText(size: 11, weight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.filled,
    this.disabled = false,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !disabled,
      label: label,
      child: Material(
        color: filled
            ? (disabled ? MqColors.borderSoft : MqColors.yellow)
            : MqColors.borderSoft,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Center(
              child: Text(
                label,
                style: mqText(
                  size: 12,
                  weight: FontWeight.w700,
                  color: disabled ? MqColors.muted : MqColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

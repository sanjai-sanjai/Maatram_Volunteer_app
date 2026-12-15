import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/routing/nav.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../../../shared/media/chat_media_capture.dart' show VoiceRecorder;
import '../admin_ui.dart';
import 'adc_ui.dart';
import 'admin_community_chat.dart';
import 'admin_event_management.dart';
import 'admin_floating_plus.dart';
import '../../../shared/widgets/motion.dart';

/// Port of `AdminCommunityDashboard.tsx` (route `/admin/community/:id`).

const _walkieSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#1F2937" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M8.5 2v4.5"/><path d="M15.5 3.5v3"/>'
    '<rect x="5" y="6" width="14" height="16" rx="3" fill="#FEC802" fill-opacity="0.18" stroke="#1F2937"/>'
    '<rect x="7.5" y="8.5" width="9" height="4.5" rx="1" fill="#FEF3C7" stroke="#1F2937" stroke-width="1.4"/>'
    '<path d="M9.5 10.8h5" stroke="#1F2937" stroke-width="1.2"/>'
    '<circle cx="9.5" cy="16" r="1.1" fill="#1F2937" stroke="none"/><circle cx="14.5" cy="16" r="1.1" fill="#1F2937" stroke="none"/>'
    '<circle cx="9.5" cy="19" r="1.1" fill="#1F2937" stroke="none"/><circle cx="14.5" cy="19" r="1.1" fill="#1F2937" stroke="none"/></svg>';

class AdminCommunityDashboard extends StatefulWidget {
  const AdminCommunityDashboard({super.key});

  @override
  State<AdminCommunityDashboard> createState() =>
      _AdminCommunityDashboardState();
}

class _AdminCommunityDashboardState extends State<AdminCommunityDashboard> {
  bool _menu = false, _muted = false;

  void _walkie(AdminCommunityState st) {
    WalkieSquelch.play(true);
    showAdcModal<void>(
      context,
      title: 'Live Ops Walkie-Talkie',
      icon: 'Radio',
      maxWidth: 390,
      center: true,
      builder: (ctx) => _WalkieBody(st: st),
    );
  }

  void _details(Json c) => showAdcModal<void>(
    context,
    title: 'Community Details',
    maxWidth: 410,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClipOval(
              child: adImage(
                (c['logo'] as String?) ??
                    '/assets/brand/maatram-foundation-logo.png',
                width: 56,
                height: 56,
                semanticLabel: c['name'] as String,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c['name'] as String,
                    style: adcText(16, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: adcAmberSoft,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      c['category'] as String,
                      style: adcText(
                        11,
                        weight: FontWeight.w700,
                        color: adcAmberInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          c['description'] as String,
          style: adcText(13, color: adcGray6, height: 1.5),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: adcFaint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: adcLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (icon, color, span) in [
                (
                  'Calendar',
                  adcAmber,
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: 'Active Event: ',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: c['eventName'] as String),
                    ],
                  ),
                ),
                (
                  'Clock',
                  adcAmber,
                  TextSpan(text: '${c['eventDate']} • ${c['eventTime']}'),
                ),
                (
                  'MapPin',
                  adcAmber,
                  TextSpan(
                    text: '${c['eventLocation']} (Radius: ${c['eventRadius']})',
                  ),
                ),
                (
                  'Users',
                  adcAmber,
                  TextSpan(
                    text:
                        '${c['members']} Total Scholars • ${c['activeVolunteers']} Active on Site',
                  ),
                ),
                (
                  'ShieldCheck',
                  adcGreen,
                  const TextSpan(
                    children: [
                      TextSpan(
                        text: 'Lead Desk: ',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: 'Maatram Foundation Central Operations'),
                    ],
                  ),
                ),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Lucide(icon, size: 14, color: color),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          span,
                          style: adcText(12, color: adcGray7),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        AdcButton('Close Details', onTap: () => Navigator.of(ctx).pop()),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final c = st.selectedCommunity;
    final chats = st.activeTab == 'chats';
    final mq = MediaQuery.of(context);

    Widget menuItem(
      String icon,
      Color color,
      String label,
      VoidCallback onTap,
    ) => InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() => _menu = false);
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Lucide(icon, size: 15, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: adcText(13))),
          ],
        ),
      ),
    );

    Widget tab(String key, String icon, String label) {
      final on = st.activeTab == key;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: GestureDetector(
            onTap: () {
              st.setActiveTab(key);
              if (key == 'event-mgmt') st.setActiveMgmtView('overview');
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: on ? MqColors.yellow : Colors.transparent,
                borderRadius: BorderRadius.circular(9999),
                boxShadow: on
                    ? [cssShadow(0, 2, 6, rgba(0, 0, 0, 0.06))]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide(
                    icon,
                    size: 16,
                    strokeWidth: key == 'chats' ? 2.4 : 2.2,
                    color: on ? adcInk : adcGray7,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: adcText(
                        13,
                        weight: on ? FontWeight.w700 : FontWeight.w600,
                        color: on ? adcInk : adcGray7,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final header = Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(12, 10 + mq.padding.top, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Semantics(
                  onTap: () => navReplace(context, '/admin/communities'),
                  button: true,
                  label: 'Back to communities',
                  excludeSemantics: true,
                  child: Material(
                    color: adcSoft,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => navReplace(context, '/admin/communities'),
                      child: const SizedBox(
                        width: 32,
                        height: 32,
                        child: Center(
                          child: Lucide('ArrowLeft', size: 18, color: adcInk),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 42,
                  height: 42,
                  padding: const EdgeInsets.all(1),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: adcSoft, width: 1.5),
                    boxShadow: [cssShadow(0, 2, 5, rgba(0, 0, 0, 0.06))],
                  ),
                  child: ClipOval(
                    child: adImage(
                      (c['logo'] as String?) ??
                          '/assets/brand/maatram-foundation-logo.png',
                      semanticLabel: c['name'] as String,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Semantics(
                              header: true,
                              child: Text(
                                c['name'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: adcText(
                                  14.5,
                                  weight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: adcAmberSoft,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Admin 👑',
                              style: adcText(
                                9.5,
                                weight: FontWeight.w800,
                                color: adcAmberInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        c['tagline'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: adcText(10.5, color: adcGray),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  onTap: () => _walkie(st),
                  button: true,
                  label: 'Walkie-Talkie Channel',
                  excludeSemantics: true,
                  child: PressScale(
                    scale: 0.96,
                    child: GestureDetector(
                      onTap: () => _walkie(st),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: adcAmberSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFFDE68A),
                            width: 1.5,
                          ),
                          boxShadow: [
                            cssShadow(0, 2, 6, rgba(245, 158, 11, 0.15)),
                          ],
                        ),
                        child: Center(
                          child: SvgPicture.string(
                            _walkieSvg,
                            width: 27,
                            height: 27,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  onTap: () => setState(() => _menu = !_menu),
                  button: true,
                  label: 'Community Controls',
                  expanded: _menu,
                  excludeSemantics: true,
                  child: Material(
                    color: _menu ? adcSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _menu = !_menu),
                      child: const SizedBox(
                        width: 36,
                        height: 40,
                        child: Center(
                          child: Lucide(
                            'MoreVertical',
                            size: 20,
                            color: adcInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: adcSoft,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              children: [
                tab('chats', 'MessageSquare', 'Chats'),
                const SizedBox(width: 4),
                tab('event-mgmt', 'LayoutGrid', 'Event Management'),
              ],
            ),
          ),
          if (chats && (!st.live || c['attendanceOpen'] == true))
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: () {
                  st.setActiveTab('event-mgmt');
                  st.setActiveMgmtView('attendance');
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    border: Border.all(color: adcAmberSoft),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEEFBB),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: Lucide(
                            'Megaphone',
                            size: 20,
                            strokeWidth: 2.2,
                            color: adcAmber,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mark Your Attendance!',
                              style: adcText(
                                13.5,
                                weight: FontWeight.w700,
                                color: adcAmber,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Attendance for ${c['eventName']} is now open.',
                              style: adcText(
                                11.5,
                                weight: FontWeight.w500,
                                color: const Color(0xFF1F2937),
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Click to inspect live turnout.',
                              style: adcText(
                                11.5,
                                weight: FontWeight.w600,
                                color: adcBlue,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Lucide(
                        'ChevronRight',
                        size: 18,
                        strokeWidth: 2.2,
                        color: Color(0xFF1F2937),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFFAF8F2),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Stack(
            children: [
              Column(
                children: [
                  header,
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: chats
                          ? const AdminCommunityChat()
                          : const AdminEventManagement(),
                    ),
                  ),
                ],
              ),
              if (!chats) const Positioned.fill(child: AdminFloatingPlus()),
              if (_menu) ...[
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => setState(() => _menu = false),
                    child: const ColoredBox(color: Colors.transparent),
                  ),
                ),
                Positioned(
                  top: mq.padding.top + 10 + 50,
                  right: 12,
                  child: Container(
                    width: 220,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: adcLine),
                      boxShadow: [cssShadow(0, 10, 30, rgba(0, 0, 0, 0.18))],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          menuItem(
                            'Calendar',
                            adcBlue,
                            'Attendance Records',
                            () {
                              st.setActiveTab('event-mgmt');
                              st.setActiveMgmtView('attendance');
                            },
                          ),
                          menuItem('Users', adcGreen, 'Review Proofs', () {
                            st.setActiveTab('event-mgmt');
                            st.setActiveMgmtView('proofs');
                          }),
                          menuItem('LayoutGrid', adcAmber, 'Review Funds', () {
                            st.setActiveTab('event-mgmt');
                            st.setActiveMgmtView('funds');
                          }),
                          if (!st.live)
                            menuItem(
                              _muted ? 'VolumeX' : 'Volume2',
                              _muted ? const Color(0xFFDC2626) : adcGray,
                              _muted
                                  ? 'Unmute Notifications'
                                  : 'Mute Notifications',
                              () => setState(() => _muted = !_muted),
                            ),
                          Container(
                            height: 1,
                            color: adcLine,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                          ),
                          menuItem(
                            'Info',
                            const Color(0xFF4F46E5),
                            'Community Details',
                            () => _details(c),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (st.toastMessage != null)
                AdcToast(text: st.toastMessage!, onClose: st.clearToast),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalkieBody extends StatefulWidget {
  const _WalkieBody({required this.st});
  final AdminCommunityState st;

  @override
  State<_WalkieBody> createState() => _WalkieBodyState();
}

class _WalkieBodyState extends State<_WalkieBody>
    with SingleTickerProviderStateMixin {
  bool _talking = false;
  final _recorder = VoiceRecorder();
  Future<void>? _starting;
  final _dispatch = TextEditingController();
  late final AnimationController _bars = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _recorder.dispose();
    _dispatch.dispose();
    _bars.dispose();
    super.dispose();
  }

  void _start() {
    WalkieSquelch.play(true);
    setState(() => _talking = true);
    if (widget.st.live) _starting = _recorder.startRecording();
  }

  /// For real accounts the recording is posted to the chat on release.
  Future<void> _stop() async {
    if (!_talking) return;
    WalkieSquelch.play(false);
    setState(() => _talking = false);
    if (!widget.st.live) return;
    await _starting; // the microphone may still be opening
    final r = await _recorder.stopRecording();
    final ok = await widget.st.sendVoiceMessage(
      audioPath: r.audioPath,
      duration: r.durationStr,
    );
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop();
    setState(() => _problem = widget.st.toastMessage);
  }

  String? _problem;

  Future<void> _send() async {
    final c = widget.st.selectedCommunity;
    final content = _dispatch.text.trim().isNotEmpty
        ? _dispatch.text.trim()
        : 'Attention all ${c['name']} volunteers on site: Lead marshals please assemble near registration desk.';
    final ok = await widget.st.sendMessage(
      '🎙️ [Walkie Dispatch - Live Ops] Ops Lead: "$content"',
    );
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop();
    setState(() => _problem = widget.st.toastMessage);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.st.selectedCommunity;
    final fg = _talking ? const Color(0xFF15803D) : const Color(0xFFB45309);
    return Column(
      children: [
        Text(
          widget.st.live
              ? 'Hold the button and speak. Your voice message is posted to the community chat when you let go.'
              : 'Direct live push-to-talk voice channel connecting Admin Leads and field volunteers on duty.',
          textAlign: TextAlign.center,
          style: adcText(13, color: adcGray6),
        ),
        const SizedBox(height: 16),
        Semantics(
          button: true,
          label: _talking ? 'Transmitting' : 'Hold to talk',
          child: Listener(
            onPointerDown: (_) => _start(),
            onPointerUp: (_) => _stop(),
            onPointerCancel: (_) => _stop(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: _talking
                      ? const [Color(0xFFDCFCE7), Color(0xFFBBF7D0)]
                      : const [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                  stops: const [0.4, 1],
                ),
                border: Border.all(
                  color: _talking ? adcGreen : const Color(0xFFF59E0B),
                  width: 4,
                ),
                boxShadow: _talking
                    ? [cssShadow(0, 0, 35, rgba(22, 163, 74, 0.5))]
                    : [cssShadow(0, 8, 24, rgba(254, 200, 2, 0.25))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide('Volume2', size: 38, color: fg),
                  const SizedBox(height: 6),
                  Text(
                    _talking
                        ? (widget.st.live ? 'RECORDING…' : 'TRANSMITTING...')
                        : 'HOLD TO TALK',
                    style: adcText(11, weight: FontWeight.w800, color: fg),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 34,
          child: _talking
              ? AnimatedBuilder(
                  animation: _bars,
                  builder: (context, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (i, h) in const [
                        14,
                        22,
                        10,
                        24,
                        18,
                        22,
                        12,
                        20,
                      ].indexed)
                        Container(
                          width: 3,
                          height:
                              h * (0.5 + 0.5 * ((_bars.value + i * 0.12) % 1)),
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            color: adcGreen,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                )
              : null,
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_problem!, style: adcText(12.5, color: adcRed)),
          ),
        if (!widget.st.live)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: adcFaint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: adcLine),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Frequency: '),
                  const TextSpan(
                    text: '146.520 MHz',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' • Channel: '),
                  TextSpan(
                    text: '${c['name']} Ops',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: ' • ${c['activeVolunteers']} Volunteers Listening',
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: adcText(12, color: adcGray6),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              widget.st.live
                  ? 'Or send it as text:'
                  : 'Broadcast Voice Dispatch to Chat:',
              style: adcText(11.5, weight: FontWeight.w700, color: adcGray7),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _dispatch,
                style: adcText(12),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: adcInput(
                  hint: 'e.g. Muster at Gate 2 in 10 minutes...',
                ),
              ),
            ),
            const SizedBox(width: 6),
            AdcButton(
              'Send',
              icon: 'Send',
              kind: AdcBtnKind.dark,
              expand: false,
              onTap: _send,
            ),
          ],
        ),
      ],
    );
  }
}

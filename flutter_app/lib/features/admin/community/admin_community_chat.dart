import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/backend/community_feed.dart' show readCaptured;
import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import '../../../shared/media/chat_media_capture.dart';
import '../../chat/live_chat.dart';
import '../admin_ui.dart';
import 'adc_ui.dart';
import '../../../shared/widgets/motion.dart';

/// Why a meeting link can't be used, or null.
String? meetingLinkProblem(String? v) {
  final u = Uri.tryParse((v ?? '').trim());
  return u != null && u.isScheme('https') && u.host.contains('.')
      ? null
      : 'Paste the full link, starting with https://';
}

/// Port of `AdminCommunityChat.tsx` — admin chat timeline, composer (text,
/// live camera, voice) and the attachments sheet (poll, meeting, location,
/// media) with their publishing forms.
class AdminCommunityChat extends StatefulWidget {
  const AdminCommunityChat({super.key});

  @override
  State<AdminCommunityChat> createState() => _AdminCommunityChatState();
}

class _AdminCommunityChatState extends State<AdminCommunityChat> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _recorder = VoiceRecorder();
  int _lastCount = 0;

  // Form state persists between openings (React component state).
  final _meet = {
    'title': TextEditingController(text: 'Volunteers Sync & Site Briefing'),
    'desc': TextEditingController(
      text:
          'Pre-event review of sector trench boundaries, role assignments, and refresh points.',
    ),
    'date': TextEditingController(text: 'Nov 02, 2026'),
    'start': TextEditingController(text: '08:30 AM'),
    'end': TextEditingController(text: '09:00 AM'),
  };
  final _meetLink = TextEditingController();
  final _pollQ = TextEditingController(
    text: 'Which area requires extra volunteer deployment for the 2nd hour?',
  );
  final List<TextEditingController> _pollOpts = [
    for (final o in const [
      'North Bund Trench B',
      'South Embankment Sector',
      'Seed Bag Distribution Desk',
    ])
      TextEditingController(text: o),
  ];
  bool _multiple = false;
  final _loc = {
    'title': TextEditingController(
      text: 'Madhavaram Botanical Garden - Assembly Gate 2',
    ),
    'address': TextEditingController(
      text:
          'Madhavaram Botanical Garden, Madhavaram, Chennai, Tamil Nadu 600060',
    ),
    'coords': TextEditingController(text: '13.1485° N, 80.2312° E'),
  };
  final _caption = TextEditingController(
    text: 'Sector Map & Trench Allocation Blueprint 🗺️',
  );
  String _media = '/assets/dashboard/palm-seeds-opportunity.jpg';
  String _mediaName = 'Sector_Plan_Blueprint.jpg';
  String _mediaSize = '1.4 MB';

  @override
  void initState() {
    super.initState();
    _recorder.addListener(() => setState(() {}));
    _text.addListener(() => setState(() {}));
    final st = context.read<AdminCommunityState>();
    if (!st.live) return;
    // Real forms start from this event's own details.
    final c = st.selectedCommunity;
    _meet['title']!.clear();
    _meet['desc']!.clear();
    _meet['date']!.text = '${c['eventDate']}';
    _meet['start']!.clear();
    _meet['end']!.clear();
    _pollQ.clear();
    for (final o in _pollOpts) {
      o.clear();
    }
    _loc['title']!.text = '${c['eventName']}';
    _loc['address']!.text = '${c['eventLocation']}';
    _loc['coords']!.text = c['lat'] == null ? '' : '${c['lat']}, ${c['lng']}';
    _caption.clear();
  }

  @override
  void dispose() {
    _recorder.dispose();
    _text.dispose();
    _scroll.dispose();
    for (final c in [
      ..._meet.values,
      _meetLink,
      _pollQ,
      ..._pollOpts,
      ..._loc.values,
      _caption,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> _send(AdminCommunityState st) async {
    final t = _text.text;
    if (t.trim().isEmpty) return;
    _text.clear();
    // Put it back if it could not be sent.
    if (!await st.sendMessage(t) && mounted && _text.text.isEmpty) {
      _text.text = t;
    }
  }

  Future<void> _camera(AdminCommunityState st) async {
    final c = st.selectedCommunity;
    final shot = await showLiveCameraModal(
      context,
      title: 'Admin Live Camera',
      withGeotag: true,
      eventDetails: GeotagEventDetails(
        communityName: c['name'] as String,
        eventName: c['eventName'] as String,
        address: c['eventLocation'] as String,
        lat: st.live ? (c['lat'] as num? ?? 0).toDouble() : 13.0067,
        lng: st.live ? (c['lng'] as num? ?? 0).toDouble() : 80.0033,
      ),
    );
    if (shot != null && st.live) {
      await st.shareFile(
        'photo.png',
        () => readCaptured(shot.path),
        shot.caption,
      );
    } else if (shot != null) {
      st.shareMedia(
        shot.path,
        shot.caption.isEmpty ? 'Admin on-site camera capture' : shot.caption,
        'camera-capture.jpg',
        '1.4 MB',
      );
    }
  }

  Future<void> _stopVoice(AdminCommunityState st) async {
    final r = await _recorder.stopRecording();
    await st.sendVoiceMessage(audioPath: r.audioPath, duration: r.durationStr);
  }

  // ----------------------------------------------------------------- forms
  Widget _field(
    TextEditingController c, {
    bool multiline = false,
    String? hint,
    bool required = true,
  }) => TextFormField(
    controller: c,
    minLines: multiline ? 3 : 1,
    maxLines: multiline ? 6 : 1,
    style: adcText(13.5),
    decoration: adcInput(hint: hint),
    validator: required
        ? (v) => (v ?? '').trim().isEmpty ? 'This field is required' : null
        : null,
  );

  Future<void> _form(
    String title,
    String submit,
    List<Widget> Function(StateSetter set) fields,
    FutureOr<bool> Function() onSubmit,
  ) {
    final key = GlobalKey<FormState>();
    final st = context.read<AdminCommunityState>();
    var busy = false;
    String? problem;
    return showAdcModal<void>(
      context,
      title: title,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Form(
          key: key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...fields(set),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(problem!, style: adcText(12.5, color: adcRed)),
                ),
              Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: AdcButton(
                      'Cancel',
                      kind: AdcBtnKind.ghost,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 13,
                    child: AdcButton(
                      submit,
                      icon: 'Check',
                      busy: busy,
                      onTap: () async {
                        if (busy || !key.currentState!.validate()) return;
                        set(() {
                          busy = true;
                          problem = null;
                        });
                        final ok = await onSubmit();
                        if (!ctx.mounted) return;
                        if (ok) return Navigator.of(ctx).pop();
                        set(() {
                          busy = false;
                          problem = st.toastMessage;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _meeting(AdminCommunityState st) => _form(
    'Schedule Google Meet',
    'Schedule & Share',
    (set) => [
      AdcField(label: 'Meeting Title', child: _field(_meet['title']!)),
      AdcField(
        label: 'Description / Agenda',
        child: _field(_meet['desc']!, multiline: true, required: false),
      ),
      AdcField(label: 'Date', child: _field(_meet['date']!)),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AdcField(
              label: 'Start Time',
              child: _field(_meet['start']!),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AdcField(label: 'End Time', child: _field(_meet['end']!)),
          ),
        ],
      ),
      if (st.live)
        AdcField(
          label: 'Meeting Link (Google Meet, Zoom…)',
          child: TextFormField(
            controller: _meetLink,
            keyboardType: TextInputType.url,
            style: adcText(13.5),
            decoration: adcInput(hint: 'https://'),
            validator: meetingLinkProblem,
          ),
        ),
    ],
    () {
      return st.scheduleMeeting(
        link: _meetLink.text.trim(),
        title: _meet['title']!.text.trim(),
        description: _meet['desc']!.text.trim(),
        date: _meet['date']!.text.trim(),
        startTime: _meet['start']!.text.trim(),
        endTime: _meet['end']!.text.trim(),
      );
    },
  );

  void _poll(AdminCommunityState st) => _form(
    'Create WhatsApp Community Poll',
    'Create & Post Poll',
    (set) => [
      AdcField(
        label: 'Poll Question',
        child: _field(_pollQ, hint: 'Ask your community a question…'),
      ),
      AdcField(
        label: 'Options',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, c) in _pollOpts.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: c,
                        style: adcText(13.5),
                        decoration: adcInput(hint: 'Option ${i + 1}'),
                      ),
                    ),
                    if (_pollOpts.length > 2) ...[
                      const SizedBox(width: 8),
                      AdcCloseBtn(
                        onTap: () => set(() => _pollOpts.removeAt(i).dispose()),
                      ),
                    ],
                  ],
                ),
              ),
            if (_pollOpts.length < 5)
              AdcButton(
                '+ Add Another Option',
                kind: AdcBtnKind.ghost,
                fontSize: 12,
                onTap: () => set(() => _pollOpts.add(TextEditingController())),
              ),
            FormField<void>(
              validator: (_) =>
                  _pollOpts.where((c) => c.text.trim().isNotEmpty).length < 2
                  ? 'Add at least two options'
                  : null,
              builder: (f) => f.hasError
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        f.errorText!,
                        style: adcText(12, color: adcRed),
                      ),
                    )
                  : const SizedBox(),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: InkWell(
          onTap: () => set(() => _multiple = !_multiple),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: Checkbox(
                  value: _multiple,
                  activeColor: adcYellow,
                  checkColor: adcInk,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => set(() => _multiple = v ?? false),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Allow multiple answers',
                style: adcText(12.5, weight: FontWeight.w700, color: adcGray7),
              ),
            ],
          ),
        ),
      ),
    ],
    () {
      final opts = [
        for (final c in _pollOpts)
          if (c.text.trim().isNotEmpty) c.text.trim(),
      ];
      if (_pollQ.text.trim().isEmpty || opts.length < 2) return false;
      return st.createPoll(
        question: _pollQ.text.trim(),
        options: opts,
        multiple: _multiple,
      );
    },
  );

  void _location(AdminCommunityState st) => _form(
    'Share Event Location',
    'Share Location Pin',
    (set) => [
      AdcField(label: 'Venue / Location Name', child: _field(_loc['title']!)),
      AdcField(label: 'Full Address', child: _field(_loc['address']!)),
      AdcField(
        label: 'GPS Coordinates',
        child: _field(
          _loc['coords']!,
          hint: st.live ? 'Leave empty to find it from the address' : null,
          required: !st.live,
        ),
      ),
    ],
    () {
      return st.shareLocation(
        _loc['title']!.text.trim(),
        _loc['address']!.text.trim(),
        _loc['coords']!.text.trim(),
      );
    },
  );

  /// Real sharing: pick first, then add a caption.
  Future<void> _shareFile(AdminCommunityState st) async {
    final picked = await pickFilesWithBytes();
    if (picked.isEmpty || !mounted) return;
    final (name, bytes) = picked.first;
    _caption.clear();
    await _form(
      'Share Photo / Document',
      'Share to Chat',
      (set) => [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              const Lucide('FileText', size: 18, color: adcBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(name, style: adcText(13, weight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        AdcField(label: 'Caption', child: _field(_caption, required: false)),
      ],
      () => st.shareFile(name, () async => bytes, _caption.text.trim()),
    );
  }

  void _mediaForm(AdminCommunityState st) => _form(
    'Share Photo / Document',
    'Share to Chat',
    (set) => [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: adImage(
          _media,
          height: 160,
          width: double.infinity,
          semanticLabel: 'Selected',
        ),
      ),
      const SizedBox(height: 8),
      AdcButton(
        'Choose from gallery',
        icon: 'Image',
        kind: AdcBtnKind.ghost,
        fontSize: 12.5,
        onTap: () async {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery);
          if (x == null) return;
          final bytes = await x.length();
          set(() {
            _media = x.path;
            _mediaName = x.name;
            _mediaSize = '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
          });
        },
      ),
      const SizedBox(height: 12),
      AdcField(label: 'Caption', child: _field(_caption, required: false)),
    ],
    () {
      st.shareMedia(_media, _caption.text.trim(), _mediaName, _mediaSize);
      return true;
    },
  );

  Future<void> _attachments(AdminCommunityState st) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      barrierColor: rgba(0, 0, 0, 0.35),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget tile(
          String key,
          String icon,
          Color iconColor,
          Color bg,
          Color border,
          String title,
          String sub,
        ) => Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.of(ctx).pop(key),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Lucide(icon, size: 24, color: iconColor),
                      ),
                      const SizedBox(height: 8),
                      Text(title, style: adcText(13, weight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Padding(
                        padding: const EdgeInsets.only(right: 14),
                        child: Text(
                          sub,
                          style: adcText(10.5, color: adcGray6, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                  const Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Lucide('ChevronRight', size: 16, color: adcInk),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: adcLine,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Admin Attachments',
                            style: adcText(17, weight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Broadcast resources, polls & schedules to community',
                            style: adcText(12, color: adcGray),
                          ),
                        ],
                      ),
                    ),
                    AdcCloseBtn(onTap: () => Navigator.of(ctx).pop()),
                  ],
                ),
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: tile(
                          'poll',
                          'BarChart3',
                          const Color(0xFF7850C5),
                          const Color(0xFFF3EAFF),
                          const Color(0xFFE4D4FB),
                          'Create Poll',
                          'Take opinions and decide together',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: tile(
                          'meeting',
                          'Video',
                          adcBlue,
                          const Color(0xFFEFF6FF),
                          const Color(0xFFBFDBFE),
                          'Schedule Meeting',
                          'Set up virtual meet or review call',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: tile(
                          'location',
                          'MapPin',
                          const Color(0xFF059669),
                          const Color(0xFFECFDF5),
                          const Color(0xFFA7F3D0),
                          'Location Share',
                          'Broadcast event or landmark coordinates',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: tile(
                          'media',
                          'Image',
                          const Color(0xFF2498D2),
                          const Color(0xFFEDF5FF),
                          const Color(0xFFCFE4FA),
                          'Media',
                          'Share photos, documents & announcements',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    switch (pick) {
      case 'poll':
        _poll(st);
      case 'meeting':
        _meeting(st);
      case 'location':
        _location(st);
      case 'media':
        st.live ? await _shareFile(st) : _mediaForm(st);
    }
  }

  // ----------------------------------------------------------------- bubbles
  Widget _outgoing(AdminCommunityState st, Json m) {
    final live = st.live;
    final meeting = live ? null : m['meeting'] as Json?;
    final poll = live ? null : m['poll'] as Json?;
    final loc = live ? null : m['location'] as Json?;
    final media = live ? null : m['media'] as Json?;
    Widget box({
      required Color bg,
      required Color border,
      required Widget child,
    }) => Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: 0.86,
          alignment: Alignment.centerRight,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE5F9CB),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(15),
                  topRight: Radius.circular(3),
                  bottomLeft: Radius.circular(15),
                  bottomRight: Radius.circular(15),
                ),
                boxShadow: [cssShadow(0, 1, 2, rgba(0, 0, 0, 0.06))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            m['sender'] as String,
                            style: adcText(
                              10,
                              weight: FontWeight.w800,
                              color: adcAmberInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: adcAmberSoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Admin 👑',
                            style: adcText(
                              9,
                              weight: FontWeight.w800,
                              color: adcAmberInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (live)
                    LiveMessageBody(
                      m,
                      onVote: (o) => st.votePoll(m['id'] as String, o),
                    ),
                  if (!live &&
                      m['text'] != null &&
                      m['type'] != 'voice' &&
                      m['type'] != 'media')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        m['text'] as String,
                        style: adcText(13, height: 1.4),
                      ),
                    ),
                  if (!live && m['type'] == 'voice')
                    PlayableVoiceMessage(
                      audioPath: (m['voice'] as Json?)?['audioUrl'] as String?,
                      duration:
                          ((m['voice'] as Json?)?['duration'] as String?) ??
                          '0:12',
                    ),
                  if (meeting != null)
                    box(
                      bg: const Color(0xFFEFF6FF),
                      border: const Color(0xFFBFDBFE),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Lucide(
                                'Video',
                                size: 15,
                                color: Color(0xFF1E40AF),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  meeting['title'] as String,
                                  style: adcText(
                                    13,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF1E40AF),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            meeting['description'] as String,
                            style: adcText(11.5, color: adcGray6),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 10,
                            children: [
                              Text(
                                '📅 ${meeting['date']}',
                                style: adcText(11, color: adcGray),
                              ),
                              Text(
                                '⏰ ${meeting['startTime']} – ${meeting['endTime']}',
                                style: adcText(11, color: adcGray),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Material(
                            color: const Color(0xFF1E40AF),
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () =>
                                  _openUrl(meeting['meetUrl'] as String?),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Join Video Meeting',
                                      style: adcText(
                                        11.5,
                                        weight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Lucide(
                                      'ExternalLink',
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (poll != null) _pollCard(st, m, poll),
                  if (loc != null)
                    box(
                      bg: const Color(0xFFF0FDF4),
                      border: const Color(0xFFBBF7D0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Lucide(
                                'MapPin',
                                size: 15,
                                color: Color(0xFF15803D),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  loc['title'] as String,
                                  style: adcText(
                                    12.5,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            loc['address'] as String,
                            style: adcText(11, color: adcGray),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Coordinates: ${loc['coordinates']}',
                            style: adcText(
                              10.5,
                              color: const Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (media != null)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 200),
                            child: adImage(
                              media['url'] as String,
                              width: double.infinity,
                              semanticLabel: 'Media attachment',
                            ),
                          ),
                          if ((media['caption'] as String).isNotEmpty)
                            Container(
                              color: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(
                                media['caption'] as String,
                                style: adcText(11.5, color: adcGray7),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          m['time'] as String,
                          style: adcText(9.5, color: adcGray),
                        ),
                        const SizedBox(width: 3),
                        const Lucide('CheckCheck', size: 13, color: adcBlue),
                      ],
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

  Widget _pollCard(AdminCommunityState st, Json m, Json poll) {
    final total = (poll['totalVotes'] as num).toInt();
    final voted = ((poll['userVoted'] as List?) ?? const []).cast<String>();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: adcLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '📊 ${poll['question']}',
              style: adcText(13, weight: FontWeight.w700),
            ),
          ),
          for (final o in jsonList(poll['options'])) ...[
            Builder(
              builder: (context) {
                final votes = (o['votes'] as num).toInt();
                final pct = total > 0 ? (votes / total * 100).round() : 0;
                final mine = voted.contains(o['id']);
                return Semantics(
                  onTap: () =>
                      st.votePoll(m['id'] as String, o['id'] as String),
                  button: true,
                  selected: mine,
                  label: '${o['text']}, $pct percent, $votes votes',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () =>
                        st.votePoll(m['id'] as String, o['id'] as String),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: mine ? const Color(0xFFFEF9C3) : adcFaint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: mine ? adcYellow : adcLine,
                          width: mine ? 1.5 : 1,
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: pct / 100,
                              child: ColoredBox(color: rgba(254, 200, 2, 0.25)),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    o['text'] as String,
                                    style: adcText(12),
                                  ),
                                ),
                                Text(
                                  '$pct% ($votes)',
                                  style: adcText(12, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '$total votes total',
              style: adcText(10.5, color: adcGray),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(String? url) async {
    if (url == null) return;
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not open $url')));
    }
  }

  Widget _incoming(AdminCommunityState st, Json m) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        adcAvatar(
          m['avatar'] as String,
          size: 29,
          label: m['sender'] as String,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: m['sender'] as String),
                      if (m['role'] != null && !st.live)
                        TextSpan(
                          text: ' (${m['role']})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w400,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                    ],
                  ),
                  style: adcText(
                    10,
                    weight: FontWeight.w700,
                    color: MqColors.gold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(3),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                  boxShadow: MqShadows.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (st.live)
                      LiveMessageBody(
                        m,
                        onVote: (o) => st.votePoll(m['id'] as String, o),
                      ),
                    if (!st.live && m['text'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          m['text'] as String,
                          style: adcText(12, height: 1.35),
                        ),
                      ),
                    // React renders only `text` here, leaving polls from
                    // coordinators empty; show the votable poll card instead.
                    if (!st.live && m['poll'] != null)
                      _pollCard(st, m, m['poll'] as Json),
                    Text(
                      m['time'] as String,
                      textAlign: TextAlign.right,
                      style: adcText(8, color: MqColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    ),
  );

  // ----------------------------------------------------------------- composer
  Widget _composer(AdminCommunityState st) {
    Widget circle(
      String icon,
      String label,
      VoidCallback onTap, {
      Color bg = const Color(0xFFF1F3F5),
      double size = 44,
      Color fg = const Color(0xFF1F2937),
      List<BoxShadow>? shadow,
    }) => Semantics(
      onTap: onTap,
      button: true,
      label: label,
      excludeSemantics: true,
      child: PressScale(
        scale: 0.96,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: shadow,
            ),
            child: Center(child: Lucide(icon, size: 20, color: fg)),
          ),
        ),
      ),
    );
    final attach = circle('Paperclip', 'Attachments', () => _attachments(st));
    if (_recorder.isRecording) {
      final s = _recorder.seconds;
      return Row(
        children: [
          attach,
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: adcRedSoft,
                border: Border.all(color: const Color(0xFFF87171), width: 1.5),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDC2626),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        'Recording… ${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                        style: adcText(
                          13,
                          weight: FontWeight.w800,
                          color: const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ),
                  circle(
                    'X',
                    'Cancel recording',
                    _recorder.cancelRecording,
                    bg: Colors.white,
                    size: 32,
                    fg: const Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 8),
                  circle(
                    'Send',
                    'Send voice recording',
                    () => _stopVoice(st),
                    bg: adcGreen,
                    size: 34,
                    fg: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    final has = _text.text.trim().isNotEmpty;
    return Row(
      children: [
        attach,
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 44,
            padding: const EdgeInsets.only(left: 16, right: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Type a message',
                    child: TextField(
                      controller: _text,
                      style: adcText(13, color: const Color(0xFF1F2937)),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(st),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'Type a message…',
                        hintStyle: adcText(13, color: MqColors.subtle),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: const Color(0xFFD1D5DB),
                ),
                Semantics(
                  onTap: () => _camera(st),
                  button: true,
                  label: 'Media camera',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => _camera(st),
                    child: const Lucide(
                      'Camera',
                      size: 20,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        circle(
          has ? 'Send' : 'Mic',
          has ? 'Send message' : 'Record voice note',
          has ? () => _send(st) : _recorder.startRecording,
          bg: MqColors.yellow,
          size: 48,
          fg: Colors.black,
          shadow: [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.45))],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final msgs = st.messages;
    if (msgs.length != _lastCount) {
      _lastCount = msgs.length;
      _toBottom();
    }
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9999),
                    boxShadow: MqShadows.xs,
                  ),
                  child: Text(
                    '${st.live ? 'Event' : 'Today'} · ${(st.selectedCommunity['eventDate'] as String?) ?? 'Nov 02, 2026'}',
                    style: adcText(10, weight: FontWeight.w600, color: adcGray),
                  ),
                ),
              ),
              if (st.live && msgs.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: st.feed?.loaded == false && st.feed?.error == null
                        ? const CircularProgressIndicator(color: adcYellow)
                        : Text(
                            st.feed?.error ??
                                'No messages yet. Say hello to your volunteers!',
                            textAlign: TextAlign.center,
                            style: adcText(13, color: adcGray6),
                          ),
                  ),
                ),
              if (st.feed?.error != null)
                AdcButton(
                  'Try again',
                  kind: AdcBtnKind.ghost,
                  onTap: st.feed!.load,
                ),
              for (final m in msgs)
                (st.live
                        ? m['mine'] == true
                        : m['role'] == 'Admin' || m['sender'] == 'Sujith Kumar')
                    ? _outgoing(st, m)
                    : _incoming(st, m),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + bottom),
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(top: BorderSide(color: adcLine)),
            boxShadow: [cssShadow(0, -2, 10, rgba(0, 0, 0, 0.04))],
          ),
          child: _composer(st),
        ),
      ],
    );
  }
}

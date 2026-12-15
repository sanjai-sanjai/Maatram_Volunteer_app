import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/assets.dart';
import '../../core/backend/community_feed.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/services/guide_pdf.dart';
import '../../core/state/maatram_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/media/chat_media_capture.dart';
import '../../shared/media/geotag_proof_flow.dart';
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';
import '../community/community_screens.dart';
import '../opportunities/opportunity_screens.dart';
import 'action_centre.dart';
import 'assigned_students_view.dart';
import 'chat_modals.dart';
import 'live_chat.dart';
import '../../core/platform/local_media.dart';
import '../../shared/widgets/motion.dart';

/// Port of `ChatScreen` from `chat-screen.tsx` (`/community/:communityId/chat`).

const _chatBg = Color(0xFFFAF8F2);
const _outgoingBg = Color(0xFFE5F9CB);
const _warm = Color(0xFFFFFBF2);
const _mediaBg = Color(0xFFEDF5FF), _mediaInk = Color(0xFF2498D2);
const _pollBg = Color(0xFFF3EAFF), _pollInk = Color(0xFF7850C5);
const _map = Color(0xFFEDF2DF);

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = MqColors.ink,
  double? height,
  bool italic = false,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
  italic: italic,
);

bool isPhysicalVerificationCommunity(String id, Json c) {
  final lid = id.toLowerCase();
  final name = (c['name'] as String? ?? '').toLowerCase();
  final cat = c['category'] as String?;
  return id == 'physical-verification' ||
      id == 'bgv' ||
      lid.contains('physical') ||
      lid.contains('verification') ||
      c['id'] == 'physical-verification' ||
      c['id'] == 'bgv' ||
      cat == 'Physical Verification' ||
      cat == 'BGV' ||
      name.contains('physical verification') ||
      name.contains('bgv');
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.id, this.tab, this.student});
  final String id;

  /// `?tab=action|assigned`
  final String? tab;

  /// `?student=` deep link into the assigned student detail.
  final String? student;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final Json c = getCommunity(widget.id);
  late final bool isPV = isPhysicalVerificationCommunity(widget.id, c);
  late String _tab;
  bool _fabOpen = false;
  final List<ReportedIssue> _issues = [];
  final _recorder = VoiceRecorder();
  final _text = TextEditingController();
  bool _menu = false;
  String _notice = '';
  final Map<String, String> _votes = {};
  final _scroll = ScrollController();
  Widget? _assignedBottomBar;
  late final MaatramState _state;

  /// The real conversation; null in the demo.
  CommunityFeed? _feed;
  int _seen = 0;
  bool _sending = false;

  String get _eventId => c['eventId'] as String;
  Json get _event => getOpportunity(_eventId);

  void _feedChanged() {
    if (!mounted) return;
    setState(() {});
    final n = _feed!.messages.length;
    if (n == _seen) return;
    _seen = n;
    if (_tab == 'chats') _toBottom();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  });

  /// Posts to the community and shows the reason if it fails.
  Future<bool> _post(Future<void> Function(CommunityFeed feed) action) async {
    if (_sending) return false;
    setState(() => _sending = true);
    final ok = await attempt(context, () => action(_feed!));
    if (mounted) setState(() => _sending = false);
    return ok;
  }

  @override
  void initState() {
    super.initState();
    _state = context.read<MaatramState>();
    _text.addListener(() => setState(() {}));
    _recorder.addListener(() => setState(() {}));
    if (widget.tab == 'action') {
      _tab = 'action';
    } else if (widget.tab == 'assigned' && isPV) {
      _tab = 'assigned';
    } else {
      _tab = 'chats';
    }
    if (Live.on) {
      _feed = CommunityFeed(widget.id, eventId: _eventId)
        ..addListener(_feedChanged);
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _state.resetAttendance(),
      );
    }
  }

  @override
  void dispose() {
    _feed?.dispose();
    _state.resetAttendance();
    _recorder.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _name => c['name'] as String;
  String get _eventName => _name.replaceAll(RegExp(r' Team$'), '');

  void _switchTab(String tab) {
    setState(() {
      _tab = tab;
      if (tab != 'action') {
        _fabOpen = false;
      }
      if (tab != 'assigned') _assignedBottomBar = null;
    });
    if (_feed != null && tab == 'chats') {
      _toBottom();
    } else if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _say(String msg) => setState(() => _notice = msg);

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    if (_feed != null) {
      if (await _post((f) => f.send('text', text: t)) && mounted) {
        _text.clear();
      }
      return;
    }
    _state.send(t);
    _text.clear();
  }

  // ------------------------------------------------------------ actions
  Future<void> _openAttendance() async {
    if (_feed != null && _feed!.desk == null) return; // still loading
    final toAction = await showGpsAttendanceModal(
      context,
      eventName: _feed == null ? _eventName : '${_event['name']}',
      initialAttended: _state.attended(_eventId),
      live: _feed?.desk,
      onConfirmed: (at) async {
        final r = await _state.markAttendance(
          _eventId,
          lat: at?.lat ?? 0,
          lng: at?.lng ?? 0,
          accuracy: at?.accuracy ?? 0,
        );
        await _feed?.load();
        return r;
      },
    );
    if (toAction == true && mounted) setState(() => _tab = 'action');
  }

  void _openProof() {
    final desk = _feed?.desk;
    if (_feed != null) {
      if (desk == null) return; // still loading
      if (desk['attendance'] == null) {
        _say('Mark your attendance at the event before uploading proof.');
        return;
      }
      final proof = desk['proof'] as Json?;
      if (proof != null && proof['status'] != 'rejected') {
        showProofStatus(context, proof, '${_event['name']}');
        return;
      }
    }
    showGeotagProofModal(
      context,
      target: desk == null
          ? null
          : ProofTarget(
              eventName: '${_event['name']}',
              place: '${_event['fullLocation']}',
              photosNeeded:
                  ((desk['proofRules'] as Json?)?['photos'] as num?)?.toInt() ??
                  1,
              submit: _submitProof,
            ),
      onSubmitSuccess: (n) => _say(
        '✅ $n geotagged photo proof(s) submitted successfully. Under review!',
      ),
    );
  }

  Future<String> _submitProof(List<GeotaggedPhoto> photos) async {
    final stored = <Json>[];
    for (final (i, ph) in photos.indexed) {
      stored.add({
        'path': await Live.I.upload(
          'proofs',
          'proof_${i + 1}.png',
          await readCaptured(ph.path),
        ),
        'lat': ph.lat,
        'lng': ph.lng,
        'accuracy': ph.accuracy,
        'place': ph.locationName,
        'takenAt': (ph.takenAt ?? DateTime.now()).toUtc().toIso8601String(),
      });
    }
    final reference = await Live.I.change('submit_proof', {
      'event_id': _eventId,
      'photos': stored,
    });
    await _feed!.load();
    return '$reference';
  }

  void _openFeedback() => showFeedbackModal(
    context,
    eventName: _feed == null ? 'Palm Seeds Plantation' : '${_event['name']}',
    onSubmit: (rating, tags, text) async {
      if (_feed != null) {
        await Live.I.call('submit_feedback', {
          'event_id': _eventId,
          'rating': rating,
          'tags': tags,
          'text': text,
        });
        await _feed!.load();
      }
      if (mounted) {
        _say('Thank you! Your feedback has been sent to the coordinators.');
      }
    },
  );

  void _openReport() => showReportIssueModal(
    context,
    onSubmit: (rep) async {
      if (_feed != null) {
        final id = await Live.I.call('report_issue', {
          'event_id': _eventId,
          'category': rep.category,
          'priority': rep.priority,
          'description': rep.description,
        });
        await _feed!.load();
        if (mounted) _say('✅ Issue report $id submitted to coordinator.');
        return '$id';
      }
      setState(
        () => _issues.insert(
          0,
          ReportedIssue(
            id: rep.id,
            category: rep.category,
            description: rep.description,
            priority: rep.priority,
            time: 'Just now',
          ),
        ),
      );
      _say('✅ Issue report ${rep.id} submitted to coordinator.');
      return null;
    },
  );

  Future<void> _openCamera() async {
    final shot = await showLiveCameraModal(
      context,
      title: 'Community Live Camera',
      withGeotag: true,
      eventDetails: GeotagEventDetails(
        communityName: _name,
        eventName: _feed == null
            ? 'Palm Seeds Plantation Drive'
            : '${_event['name']}',
        address: _feed == null
            ? 'Chembarambakkam Lake Bund, Chennai, Tamil Nadu'
            : '${_event['fullLocation']}',
        lat: _feed == null ? 13.0067 : (_event['lat'] as num? ?? 0).toDouble(),
        lng: _feed == null ? 80.0033 : (_event['lng'] as num? ?? 0).toDouble(),
      ),
    );
    if (shot == null || !mounted) return;
    if (_feed != null) {
      await _post(
        (f) async => f.sendFile(
          'media',
          'photo.png',
          await readCaptured(shot.path),
          text: shot.caption,
        ),
      );
      return;
    }
    _state.send(
      shot.caption.isNotEmpty ? shot.caption : '📷 Live camera capture',
      kind: MessageKind.image,
      photoPath: shot.path,
    );
    _say('Photo captured and sent to community chat');
  }

  /// `shareFile(accept)` → native file picker; selected names are sent as a file message.
  Future<List<String>> _pickFiles(String accept) async {
    try {
      final res = switch (accept) {
        'image/*' => await FilePicker.pickFiles(type: FileType.image),
        'video/*' => await FilePicker.pickFiles(type: FileType.video),
        '.pdf,.doc,.docx' => await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'doc', 'docx'],
        ),
        'image/*,video/*' => await FilePicker.pickFiles(type: FileType.media),
        _ => await FilePicker.pickFiles(),
      };
      return res.map((f) => f.name).toList();
    } on PlatformException catch (e) {
      _say('Could not open the file picker: ${e.message ?? e.code}');
      return const [];
    }
  }

  /// Picks files and posts each one with its contents.
  Future<void> _shareReal(String accept) async {
    final media = accept != '.pdf,.doc,.docx';
    final ok = await attempt(context, () async {
      final files = await pickFilesWithBytes(
        type: switch (accept) {
          'image/*' => FileType.image,
          'video/*' => FileType.video,
          _ => FileType.media,
        },
        extensions: media ? null : const ['pdf', 'doc', 'docx'],
      );
      if (files.isEmpty || !mounted) return;
      _say('Sending ${files.length} file(s)…');
      for (final (name, bytes) in files) {
        await _feed!.sendFile(media ? 'media' : 'file', name, bytes);
      }
      if (mounted) _say('Shared with the community.');
    });
    if (!ok && mounted) _say('');
  }

  Future<void> _shareEventLocation() => _post(
    (f) => f.send(
      'location',
      payload: {
        'name': _event['fullLocation'],
        'lat': _event['lat'],
        'lng': _event['lng'],
      },
    ),
  );

  Future<void> _shareMyLocation() => _post((f) async {
    final at = await fetchDeviceLocation();
    if (at == null) {
      throw const FormatException(
        'Your location could not be read. Allow location access and try again.',
      );
    }
    await f.send(
      'location',
      text: 'I am here',
      payload: {'name': at.locationName, 'lat': at.lat, 'lng': at.lng},
    );
  });

  Future<void> _quickShare(String accept) async {
    final names = await _pickFiles(accept);
    if (names.isEmpty || !mounted) return;
    _state.send(names.join(', '), kind: MessageKind.file);
    Navigator.of(context).maybePop();
  }

  void _openAttachments() {
    showMaModal<void>(
      context,
      title: 'Attachments',
      sheet: true,
      builder: (ctx) => _AttachmentsSheet(
        onMedia: () {
          Navigator.of(ctx).pop();
          _feed == null ? _openMediaPanel() : _shareReal('image/*,video/*');
        },
        onProof: () {
          Navigator.of(ctx).pop();
          _openProof();
        },
        onFund: () {
          Navigator.of(ctx).pop();
          navTo(context, _fundRoute);
        },
        onLocation: () {
          if (_feed != null) {
            Navigator.of(ctx).pop();
            _shareEventLocation();
            return;
          }
          _state.send(
            '📍 Event Location: Chembarambakkam Lake Bund · 13.0067° N, 80.0033° E',
          );
          Navigator.of(ctx).pop();
          _say('Event location shared to community chat');
        },
        onQuick: (type) {
          if (_feed != null) {
            Navigator.of(ctx).pop();
            type == 'location' ? _shareMyLocation() : _shareReal(type);
            return;
          }
          if (type == 'location') {
            _state.send('📍 Event Location: Chennai · Simulated location');
            Navigator.of(ctx).pop();
          } else {
            _quickShare(type);
          }
        },
      ),
    ).then((_) {
      // React's sheet onClose also resets the view to the chats tab.
      if (mounted && _tab != 'chats') setState(() => _tab = 'chats');
    });
  }

  String get _fundRoute =>
      _feed == null ? '/fund-request' : '/fund-request?event=$_eventId';

  void _openMediaPanel() {
    showMaModal<void>(
      context,
      title: 'Share Media',
      builder: (ctx) => _MediaPanel(
        pick: () => _pickFiles('image/*,video/*'),
        onShare: (files) =>
            _state.send(files.join(', '), kind: MessageKind.file),
      ),
    );
  }

  Future<void> _stopRecording() async {
    final res = await _recorder.stopRecording();
    if (_feed != null) {
      final path = res.audioPath;
      if (path == null) {
        _say('Nothing was recorded. Allow microphone access and try again.');
        return;
      }
      await _post(
        (f) async => f.sendFile(
          'voice',
          kIsWeb ? 'voice.webm' : 'voice.m4a',
          await readCaptured(path),
          extra: {'duration': res.durationStr},
        ),
      );
      return;
    }
    _state.send(
      '🎤 Voice note (${res.durationStr})',
      kind: MessageKind.voice,
      audioPath: res.audioPath,
      audioDuration: res.durationStr,
    );
    _say('Voice note sent (${res.durationStr})');
  }

  // ------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final state = context.watch<MaatramState>();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      resizeToAvoidBottomInset: true,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            decoration: BoxDecoration(
              color: _chatBg,
              boxShadow: [cssShadow(0, 0, 40, rgba(0, 0, 0, 0.08))],
            ),
            child: Stack(
              children: [
                Column(
                  children: [
                    _pinnedTop(state),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: _tab == 'assigned'
                            ? const EdgeInsets.fromLTRB(0, 10, 0, 100)
                            : const EdgeInsets.fromLTRB(14, 12, 14, 90),
                        child: switch (_tab) {
                          _ when _feed != null && !_feed!.loaded => _waiting(),
                          'action' => Enter(
                            dy: 6,
                            child: ActionCentreView(
                              onMarkAttendance: _openAttendance,
                              onUploadProof: _openProof,
                              desk: _feed?.desk,
                              reportedIssues: _feed?.desk == null
                                  ? _issues
                                  : [
                                      for (final i in jsonList(
                                        _feed!.desk!['issues'],
                                      ))
                                        ReportedIssue(
                                          id: '${i['id']}',
                                          category: '${i['category']}',
                                          description: '${i['description']}',
                                          priority: '${i['priority']}',
                                          time: '${i['time']}',
                                        ),
                                    ],
                            ),
                          ),
                          'assigned' => AssignedStudentsView(
                            eventId: _feed == null ? null : _eventId,
                            initialStudentId: widget.student,
                            onScrollTop: () =>
                                _scroll.hasClients ? _scroll.jumpTo(0) : null,
                            onBottomBarChanged: (w) =>
                                setState(() => _assignedBottomBar = w),
                          ),
                          _ => _timeline(state),
                        },
                      ),
                    ),
                  ],
                ),
                if (_tab == 'chats' && (_feed?.loaded ?? true))
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12 + bottomInset,
                    child: _composer(),
                  ),
                if (_tab == 'assigned' && _assignedBottomBar != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _assignedBottomBar!,
                  ),
                if (_tab == 'action' && (_feed?.loaded ?? true))
                  Positioned.fill(
                    child: ActionCentreFab(
                      open: _fabOpen,
                      onToggle: (v) => setState(() => _fabOpen = v),
                      onUploadProof: _openProof,
                      onReport: _openReport,
                      onFeedback: _openFeedback,
                      fundRoute: _fundRoute,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pinnedTop(MaatramState state) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(14, 12 + top, 14, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: rgba(0, 0, 0, 0.06))),
        boxShadow: [cssShadow(0, 4, 14, rgba(0, 0, 0, 0.03))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          if (_menu) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: MqColors.cream,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (label, action) in <(String, VoidCallback)>[
                    if (_feed != null) ...[
                      ('Refresh', _feed!.load),
                      (
                        'Event guide',
                        () => attempt(context, () => downloadGuide(_event)),
                      ),
                    ] else ...[
                      (
                        'Reset Attendance (Demo)',
                        () {
                          _state.resetAttendance();
                          _say('Attendance reset to fresh demo state!');
                        },
                      ),
                      (
                        'Mute notifications',
                        () => _say('Chat notifications muted.'),
                      ),
                      (
                        'Mark as read',
                        () => _say('You have no unread messages.'),
                      ),
                    ],
                  ])
                    MaAction(
                      background: Colors.white,
                      onTap: () {
                        action();
                        setState(() => _menu = false);
                      },
                      child: Text(label),
                    ),
                ],
              ),
            ),
          ],
          _tabs(),
          if (_notice.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MaFeedback(_notice),
            ),
          if (_tab == 'chats' && (_feed == null || _feed!.desk != null))
            _attendanceBanner(state),
        ],
      ),
    );
  }

  static const _walkieSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="#1F2937" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">'
      '<path d="M8.5 2v4.5"/><path d="M15.5 3.5v3"/>'
      '<rect x="5" y="6" width="14" height="16" rx="3" fill="#FEC802" fill-opacity="0.18" stroke="#1F2937"/>'
      '<rect x="7.5" y="8.5" width="9" height="4.5" rx="1" fill="#FEF3C7" stroke="#1F2937" stroke-width="1.4"/>'
      '<path d="M9.5 10.8h5" stroke="#1F2937" stroke-width="1.2"/>'
      '<circle cx="9.5" cy="16" r="1.1" fill="#1F2937" stroke="none"/><circle cx="14.5" cy="16" r="1.1" fill="#1F2937" stroke="none"/>'
      '<circle cx="9.5" cy="19" r="1.1" fill="#1F2937" stroke="none"/><circle cx="14.5" cy="19" r="1.1" fill="#1F2937" stroke="none"/></svg>';

  Widget _header() {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          MaIconAction(
            icon: 'ArrowLeft',
            label: 'Back to my communities',
            size: 30,
            onTap: () {
              _state.resetAttendance();
              navReplace(context, '/community');
            },
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Open community overview',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _state.resetAttendance();
                  navTo(context, '/community/${widget.id}');
                },
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: MqColors.yellow,
                        shape: BoxShape.circle,
                      ),
                      child: Image.asset(
                        a('brand/maatram-foundation-logo.png'),
                        fit: BoxFit.contain,
                        semanticLabel: 'Maatram',
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _t(
                              MediaQuery.sizeOf(context).width <= 370 ? 13 : 15,
                              weight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Together for a Better Tomorrow',
                            style: _t(8, color: MqColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_feed == null) ...[
            const SizedBox(width: 7),
            Semantics(
              button: true,
              label: 'Voice channel',
              child: PressScale(
                scale: 0.96,
                child: GestureDetector(
                  onTap: () => _say(
                    'Voice channel is ready. No live call is connected.',
                  ),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFDE68A),
                        width: 1.5,
                      ),
                      boxShadow: [cssShadow(0, 2, 6, rgba(245, 158, 11, 0.15))],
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
          ],
          const SizedBox(width: 7),
          Semantics(
            button: true,
            label: 'Chat options',
            child: InkResponse(
              onTap: () => setState(() => _menu = !_menu),
              radius: 18,
              child: const Padding(
                padding: EdgeInsets.all(3),
                child: Lucide('MoreVertical', size: 18, color: MqColors.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int get _due => _feed == null
      ? 3 + _issues.length
      : _feed!.desk == null
      ? 0
      : actionsDue(_feed!.desk!);

  /// Loading, or why the community can't be opened.
  Widget _waiting() {
    final error = _feed!.error;
    if (error == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 120),
        child: Center(child: CircularProgressIndicator(color: MqColors.gold)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          const Lucide('MessageSquare', size: 40, color: MqColors.gold),
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: _t(13, weight: FontWeight.w600, height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MaAction(
                background: Colors.white,
                onTap: _feed!.load,
                child: const Text('Try again'),
              ),
              const SizedBox(width: 10),
              MaAction(
                background: MqColors.yellow,
                onTap: () => navTo(context, '/opportunities/$_eventId'),
                child: const Text('View the event'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _liveTimeline() {
    final children = <Widget>[];
    String? day;
    for (final m in _feed!.messages) {
      if (m['date'] != day) {
        day = '${m['date']}';
        children.add(_dayChip(day));
      }
      final body = LiveMessageBody(
        m,
        onVote: (o) => attempt(context, () => _feed!.vote('${m['id']}', o)),
      );
      children.add(
        m['mine'] == true
            ? _Outgoing(time: '${m['time']}', child: body)
            : _Incoming(
                sender: '${m['sender']}',
                role: m['role'] == 'Admin' ? 'Admin' : null,
                avatar: '${m['avatar']}',
                time: '${m['time']}',
                child: body,
              ),
      );
    }
    if (children.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: Text(
            'No messages yet. Say hello to your team! 👋',
            textAlign: TextAlign.center,
            style: _t(12, color: MqColors.muted),
          ),
        ),
      );
    }
    return CustomPaint(
      painter: _DiagonalStripes(),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _dayChip(String text) => Center(
    child: Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: MqShadows.xs,
      ),
      child: Text(text, style: _t(10)),
    ),
  );

  Widget _tabs() {
    final three = isPV;
    Widget tab(String key, String icon, String label, {Widget? badge}) {
      final on = _tab == key;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: GestureDetector(
            onTap: () => _switchTab(key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.ease,
              height: 38,
              padding: EdgeInsets.symmetric(horizontal: three ? 6 : 12),
              decoration: BoxDecoration(
                color: on ? MqColors.yellow : Colors.transparent,
                borderRadius: BorderRadius.circular(9999),
                boxShadow: on
                    ? [cssShadow(0, 2, 6, rgba(0, 0, 0, three ? 0.08 : 0.06))]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lucide(
                    icon,
                    size: three ? 14 : 16,
                    strokeWidth: key == 'chats' ? 2.4 : 2.2,
                    color: on
                        ? const Color(0xFF111827)
                        : const Color(0xFF374151),
                  ),
                  SizedBox(width: three ? 4 : 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(
                        three ? 11.5 : 13,
                        weight: on ? FontWeight.w700 : FontWeight.w600,
                        color: on
                            ? const Color(0xFF111827)
                            : const Color(0xFF374151),
                      ).copyWith(letterSpacing: three ? -0.15 : null),
                    ),
                  ),
                  if (badge != null) ...[SizedBox(width: three ? 5 : 7), badge],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final s = three ? 16.0 : 18.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(three ? 3 : 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        children: [
          tab('chats', 'MessageSquare', 'Chats'),
          if (three) ...[
            const SizedBox(width: 3),
            tab('assigned', 'Users', 'Assigned Students'),
          ],
          SizedBox(width: three ? 3 : 4),
          tab(
            'action',
            'LayoutGrid',
            'Action Centre',
            badge: _due == 0
                ? null
                : Container(
                    width: s,
                    height: s,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '$_due',
                        style: _t(
                          three ? 10 : 11,
                          weight: FontWeight.w700,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  bool get _opensLater =>
      _feed != null && _feed!.desk?['attendanceOpen'] != true;

  Widget _attendanceBanner(MaatramState state) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: _openAttendance,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          border: Border.all(color: const Color(0xFFFEF3C7)),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.03))],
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
                  color: Color(0xFFD97706),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.attended(_eventId)
                        ? 'Attendance Confirmed ✓'
                        : _opensLater
                        ? 'Attendance'
                        : 'Mark Your Attendance!',
                    style: _t(
                      13.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFFD97706),
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    state.attended(_eventId)
                        ? 'You have successfully marked GPS attendance for this event.'
                        : _opensLater
                        ? 'Opens ${_feed!.desk!['attendanceFrom']} at the event location.'
                        : 'Attendance for $_eventName Event is now open.',
                    style: _t(
                      11.5,
                      weight: FontWeight.w500,
                      color: const Color(0xFF1F2937),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    state.attended(_eventId)
                        ? 'View verified GPS coordinates'
                        : _opensLater
                        ? 'See the location and radius'
                        : 'Click to confirm your attendance.',
                    style: _t(
                      11.5,
                      weight: FontWeight.w600,
                      color: const Color(0xFF2563EB),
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
  );

  // ------------------------------------------------------------ timeline
  Widget _timeline(MaatramState state) {
    if (_feed != null) return _liveTimeline();
    final children = <Widget>[
      _dayChip('Today'),
      if (isPV) ..._pvMessages() else ..._palmMessages(),
      for (final m in state.messages)
        _Outgoing(time: 'Now', child: _messageBody(m)),
    ];
    return CustomPaint(
      painter: _DiagonalStripes(),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _p(String text, {bool last = false}) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 10),
    child: Text(text),
  );

  Widget _rich(List<InlineSpan> spans, {bool last = false}) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 10),
    child: Text.rich(TextSpan(children: spans)),
  );

  List<Widget> _pvMessages() => [
    _Incoming(
      sender: 'Aravind K',
      role: 'Coordinator',
      avatar: 'coordinator',
      time: '9:45 AM',
      child: _rich(const [
        TextSpan(
          text:
              'Good morning Physical Verification Team! 👋\nWelcome to the Coimbatore District Candidate Background Verification drive.\nPlease open the ',
        ),
        TextSpan(
          text: 'Assigned Students',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        TextSpan(
          text:
              ' tab to review your assigned candidates and contact details. 📋',
        ),
      ]),
    ),
    _Incoming(
      sender: 'Sujith Kumar',
      role: 'Admin',
      avatar: 'coordinator',
      time: '9:50 AM',
      child: _p(
        "Volunteers, please verify the candidate's 10th and 12th original marksheets, check the family income certificate, and capture a geotagged photo of the residence. Your ground check ensures scholarships reach the truly deserving students! 🎓✨",
      ),
    ),
    const _Outgoing(
      time: '9:58 AM',
      child: Text(
        'Understood! Heading to Pollachi Rural for the first candidate visit now. 👍',
      ),
    ),
    _Incoming(
      sender: 'Aravind K',
      role: 'Coordinator',
      avatar: 'coordinator',
      time: '10:02 AM',
      child: _rich(const [
        TextSpan(
          text:
              'Excellent Sanjai! You can submit the verification checklist and geotag proof directly inside each candidate card in the ',
        ),
        TextSpan(
          text: 'Assigned Students',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        TextSpan(text: ' tab. 🚀'),
      ]),
    ),
    _Incoming(
      sender: 'Aravind K',
      role: 'Admin',
      avatar: 'coordinator',
      time: '10:05 AM',
      child: _AttendanceCard(onMark: _openAttendance),
    ),
  ];

  List<Widget> _palmMessages() => [
    _Incoming(
      sender: 'Aravind K',
      role: 'Coordinator',
      avatar: 'coordinator',
      time: '10:24 AM',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _p(
            'Hi team! 👋\nQuick reminder – our Palm Seeds Plantation event is on Nov 02 (Sat),\n9:00 AM – 12:00 PM at Chennai.',
          ),
          _p('Please confirm your availability. ✅'),
        ],
      ),
    ),
    const _Outgoing(time: '10:26 AM', child: Text('I’ll be there! 👍')),
    const _Incoming(
      sender: 'Kaviya S',
      avatar: 'kaviya',
      time: '10:28 AM',
      child: Text('I’m in! Do we need to bring any\nspecific items? 🤔'),
    ),
    _Incoming(
      sender: 'Aravind K',
      role: 'Coordinator',
      avatar: 'coordinator',
      time: '10:31 AM',
      child: Semantics(
        button: true,
        child: GestureDetector(
          onTap: () async {
            try {
              await downloadGuide(getOpportunity('palm-seeds'));
            } catch (e) {
              _say('Could not prepare the event guide: $e');
            }
          },
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: MqColors.yellowPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 26,
                  height: 34,
                  child: Lucide('FileText', size: 30, color: MqColors.error),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Event_Guide.pdf',
                        style: _t(10, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '1.2 MB · Event details, what to bring…',
                        style: _t(7),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Lucide('ArrowRight', size: 17, color: MqColors.ink),
              ],
            ),
          ),
        ),
      ),
    ),
    Padding(
      padding: const EdgeInsets.only(left: 36),
      child: FractionallySizedBox(
        widthFactor: 0.82,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            boxShadow: MqShadows.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Here’s the event guide. Please check\nthe “Preparation Requirements” section. 📄',
                style: _t(11),
              ),
              Text(
                '10:31 AM',
                textAlign: TextAlign.right,
                style: _t(8, color: MqColors.muted),
              ),
            ],
          ),
        ),
      ),
    ),
    const _Outgoing(time: '10:33 AM', child: Text('Got it! 🙌')),
    _Incoming(
      sender: 'Aravind K',
      role: 'Admin',
      avatar: 'coordinator',
      time: '9:01 AM',
      child: _AttendanceCard(onMark: _openAttendance),
    ),
    const _Incoming(
      sender: 'Kaviya S',
      avatar: 'kaviya',
      time: '9:02 AM',
      child: Text('Marked my attendance! ✅'),
    ),
  ];

  Widget _messageBody(ChatMessage m) {
    if (m.kind == MessageKind.voice) {
      return PlayableVoiceMessage(
        audioPath: m.audioPath,
        duration: m.audioDuration ?? '0:06',
      );
    }
    if (m.kind == MessageKind.image || m.photoPath != null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: Image(
                  image: localImageProvider(m.photoPath!),
                  width: double.infinity,
                  fit: BoxFit.cover,
                  semanticLabel: 'Photo',
                ),
              ),
            ),
            if (m.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(m.text, style: _t(13)),
              ),
          ],
        ),
      );
    }
    if (m.kind == MessageKind.poll) {
      final lines = m.text.split('\n');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(lines.first, style: _t(12, weight: FontWeight.w700)),
          for (final option in lines.skip(1)) ...[
            const SizedBox(height: 6),
            MaAction(
              background: _votes['${m.id}'] == option
                  ? MqColors.yellow
                  : Colors.white,
              border: Border.all(
                color: _votes['${m.id}'] == option
                    ? MqColors.yellow
                    : MqColors.border,
              ),
              onTap: () => setState(() => _votes['${m.id}'] = option),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(option),
                  if (_votes['${m.id}'] == option) ...[
                    const SizedBox(width: 8),
                    const Lucide('Check', size: 17),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }
    if (m.kind == MessageKind.file) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Lucide('FileText', size: 16, color: MqColors.ink),
          const SizedBox(width: 4),
          Flexible(child: Text(m.text)),
        ],
      );
    }
    return Text(m.text);
  }

  // ------------------------------------------------------------ composer
  Widget _composer() {
    if (_recorder.isRecording) {
      final secs = _recorder.seconds;
      return Row(
        children: [
          _circleBtn(),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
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
                      boxShadow: [
                        BoxShadow(color: Color(0xFFDC2626), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Recording… ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                      style: _t(
                        13,
                        weight: FontWeight.w800,
                        color: const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Cancel recording',
                    child: GestureDetector(
                      onTap: () async {
                        await _recorder.cancelRecording();
                        _say('Voice recording cancelled');
                      },
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: const Center(
                          child: Lucide(
                            'X',
                            size: 16,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Send voice recording',
                    child: GestureDetector(
                      onTap: _stopRecording,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A),
                          shape: BoxShape.circle,
                          boxShadow: [
                            cssShadow(0, 2, 6, rgba(22, 163, 74, 0.4)),
                          ],
                        ),
                        child: const Center(
                          child: Lucide('Send', size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    final hasText = _text.text.trim().isNotEmpty;
    return Row(
      children: [
        _circleBtn(),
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
                  child: TextField(
                    controller: _text,
                    style: _t(13, color: const Color(0xFF1F2937)),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Type a message...',
                      hintStyle: _t(13, color: MqColors.subtle),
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
                  button: true,
                  label: 'Camera',
                  child: PressScale(
                    scale: 0.94,
                    child: GestureDetector(
                      onTap: _openCamera,
                      child: const Lucide(
                        'Camera',
                        size: 20,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: hasText ? 'Send message' : 'Record voice note',
          child: PressScale(
            scale: 0.95,
            child: GestureDetector(
              onTap: _sending
                  ? null
                  : hasText
                  ? _send
                  : _recorder.startRecording,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  shape: BoxShape.circle,
                  boxShadow: [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.45))],
                ),
                child: Center(
                  child: Lucide(
                    hasText ? 'Send' : 'Mic',
                    size: hasText ? 20 : 22,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _circleBtn() => Semantics(
    button: true,
    label: 'Attachments',
    child: PressScale(
      scale: 0.96,
      child: GestureDetector(
        onTap: _openAttachments,
        child: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            color: Color(0xFFF1F3F5),
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Lucide('Paperclip', size: 20, color: Color(0xFF1F2937)),
          ),
        ),
      ),
    ),
  );
}

class _DiagonalStripes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // repeating-linear-gradient(45deg, transparent 0 35px, surface-warm 35px 36px)
    final p = Paint()
      ..color = _warm
      ..strokeWidth = 1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    const step = 36 * 1.41421356;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Incoming extends StatelessWidget {
  const _Incoming({
    required this.sender,
    this.role,
    required this.avatar,
    required this.time,
    required this.child,
  });
  final String sender, avatar, time;
  final String? role;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipOval(
          child: EventPhoto(
            avatar,
            width: 29,
            height: 29,
            fit: BoxFit.cover,
            semanticLabel: sender,
          ),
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
                      TextSpan(text: sender),
                      if (role != null)
                        TextSpan(
                          text: ' ($role)',
                          style: const TextStyle(
                            fontWeight: FontWeight.w400,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                    ],
                  ),
                  style: _t(10, weight: FontWeight.w700, color: MqColors.gold),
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
                child: DefaultTextStyle.merge(
                  style: _t(12, height: 1.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      child,
                      const SizedBox(height: 4),
                      Text(
                        time,
                        textAlign: TextAlign.right,
                        style: _t(8, color: MqColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    ),
  );
}

class _Outgoing extends StatelessWidget {
  const _Outgoing({required this.time, required this.child});
  final String time;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: 0.86,
        alignment: Alignment.centerRight,
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _outgoingBg,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(15),
                topRight: Radius.circular(3),
                bottomLeft: Radius.circular(15),
                bottomRight: Radius.circular(15),
              ),
              boxShadow: MqShadows.xs,
            ),
            child: DefaultTextStyle.merge(
              style: _t(12),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                alignment: WrapAlignment.end,
                children: [
                  child,
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(time, style: _t(8, color: MqColors.muted)),
                        const SizedBox(width: 3),
                        const Lucide(
                          'CheckCheck',
                          size: 14,
                          color: MqColors.info,
                        ),
                      ],
                    ),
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

/// `AttendanceCard`
class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({required this.onMark});
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context) {
    final attended = context.watch<MaatramState>().attendedEvents.isNotEmpty;
    final m = MockData.I.attendanceMock;
    final marked =
        (m['markedCount'] as num? ?? 28).toInt() + (attended ? 1 : 0);
    final within = isWithinAttendanceRadius(
      m['distanceMeters'] as num,
      m['allowedRadiusMeters'] as num,
    );
    Widget info(String icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Lucide(icon, size: 14, color: MqColors.gold),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: _t(10.5, color: MqColors.navy)),
          ),
        ],
      ),
    );
    return Container(
      constraints: const BoxConstraints(minWidth: 280),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: MqColors.yellowSoft),
        borderRadius: BorderRadius.circular(18),
        boxShadow: MqShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Lucide(
                  'ShieldCheck',
                  size: 20,
                  color: MqColors.ink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GPS Attendance',
                      style: _t(14, weight: FontWeight.w800),
                    ),
                    Text(
                      'Palm Seeds Plantation',
                      style: _t(10, color: MqColors.muted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: MqColors.successSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '● Live',
                  style: _t(
                    10,
                    weight: FontWeight.w700,
                    color: MqColors.successDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  height: 112,
                  decoration: BoxDecoration(
                    color: _map,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MqColors.borderSoft),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _MapPainter()),
                      ),
                      Positioned.fill(
                        left: 30,
                        right: 30,
                        top: 18,
                        bottom: 18,
                        child: CustomPaint(
                          painter: _DashedOval(),
                          child: Container(
                            decoration: const BoxDecoration(
                              color: MqColors.yellowPale,
                              shape: BoxShape.rectangle,
                              borderRadius: BorderRadius.all(
                                Radius.elliptical(999, 999),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Lucide(
                                  'MapPin',
                                  size: 24,
                                  color: MqColors.ink,
                                  fill: MqColors.yellow,
                                ),
                                Text(
                                  'Event Location',
                                  style: _t(8, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: MqShadows.xs,
                          ),
                          child: Text.rich(
                            const TextSpan(
                              children: [
                                TextSpan(text: 'Allowed Radius\n'),
                                TextSpan(
                                  text: '300 meters',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                            style: _t(7, height: 1.3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    info('CalendarDays', 'Nov 02, 2026'),
                    info('Clock3', '9:00 AM – 12:00 PM'),
                    info('MapPin', 'Chennai'),
                    info('Users', '42 Volunteers'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: MqColors.successSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Lucide('MapPin', size: 20, color: MqColors.successDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        within
                            ? 'You are within the event location!'
                            : 'Outside the event radius',
                        style: _t(
                          11,
                          weight: FontWeight.w700,
                          color: MqColors.successDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Distance: 72 meters (within 300 m) · Simulated',
                        style: _t(9, color: MqColors.successDark),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          MaPrimary(
            minHeight: 44,
            fontSize: 13,
            onTap: attended || !within ? null : onMark,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Lucide(
                  attended ? 'Check' : 'ShieldCheck',
                  size: 17,
                  color: MqColors.ink,
                ),
                const SizedBox(width: 8),
                Text(attended ? 'Attendance Marked' : 'Mark Attendance'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Lucide('Users', size: 14, color: MqColors.navy),
              const SizedBox(width: 4),
              Text(
                'Attendance Progress',
                style: _t(10, weight: FontWeight.w700, color: MqColors.navy),
              ),
              const Spacer(),
              Text('$marked / 42 Marked', style: _t(10, color: MqColors.navy)),
            ],
          ),
          const SizedBox(height: 6),
          MaProgress(value: marked, max: 42, height: 8),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    void stripes(double angleDeg, double period, double band, Color color) {
      final p = Paint()..color = color;
      canvas.save();
      canvas.translate(size.width / 2, size.height / 2);
      canvas.rotate(angleDeg * 3.1415926535 / 180);
      final r = size.width + size.height;
      for (double x = -r; x < r; x += period) {
        canvas.drawRect(Rect.fromLTWH(x, -r, band, 2 * r), p);
      }
      canvas.restore();
    }

    stripes(130 - 90, 22, 2, MqColors.borderSoft);
    stripes(40 - 90, 27, 5, Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _DashedOval extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = MqColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addOval(Offset.zero & size);
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _AttachmentsSheet extends StatelessWidget {
  const _AttachmentsSheet({
    required this.onMedia,
    required this.onProof,
    required this.onFund,
    required this.onLocation,
    required this.onQuick,
  });
  final VoidCallback onMedia, onProof, onFund, onLocation;
  final ValueChanged<String> onQuick;

  Widget _tile({
    required String icon,
    required Color iconColor,
    required Color bg,
    required String title,
    required Widget text,
    String? label,
    required VoidCallback onTap,
  }) => Material(
    color: bg,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: MqColors.borderSoft),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 132),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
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
                  const SizedBox(height: 2),
                  Text(title, style: _t(14, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  FractionallySizedBox(
                    widthFactor: 0.9,
                    alignment: Alignment.centerLeft,
                    child: DefaultTextStyle.merge(style: _t(10), child: text),
                  ),
                  if (label != null) ...[
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: MqColors.yellowPale,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(label, style: _t(8)),
                    ),
                  ],
                ],
              ),
            ),
            const Positioned(
              right: 8,
              top: 0,
              bottom: 0,
              child: Center(
                child: Lucide('ChevronRight', size: 16, color: MqColors.ink),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _tile(
        icon: 'Image',
        iconColor: _mediaInk,
        bg: _mediaBg,
        title: 'Media',
        text: const Text('Share photos, videos and other files'),
        onTap: onMedia,
      ),
      _tile(
        icon: 'MapPin',
        iconColor: MqColors.successDark,
        bg: MqColors.successSoft,
        title: 'Submit Proof',
        text: const Text('Upload your event proof with'),
        label: '📍 Geo Tag',
        onTap: onProof,
      ),
      _tile(
        icon: 'Wallet',
        iconColor: MqColors.gold,
        bg: MqColors.cream,
        title: 'Fund Request',
        text: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Raise a fund for\ncommunity activities'),
            Text('e.g. Travel allowance, Food', style: _t(8)),
          ],
        ),
        onTap: onFund,
      ),
      _tile(
        icon: 'MapPin',
        iconColor: _pollInk,
        bg: _pollBg,
        title: 'Location Share',
        text: const Text('Broadcast event or landmark coordinates'),
        onTap: onLocation,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: MqColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        Text(
          'Attachments',
          textAlign: TextAlign.center,
          style: _t(20, weight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 5),
        Text(
          'Share, collect and collaborate with your community',
          textAlign: TextAlign.center,
          style: _t(10),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: 11),
            Expanded(child: tiles[1]),
          ],
        ),
        const SizedBox(height: 11),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: tiles[2]),
            const SizedBox(width: 11),
            Expanded(child: tiles[3]),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.only(left: 6),
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: MqColors.successDark, width: 4),
            ),
          ),
          child: Text(
            'Quick Share',
            style: _t(14, weight: FontWeight.w800, height: 1.2),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, (icon, label, type)) in const [
              ('Image', 'Photo', 'image/*'),
              ('Video', 'Video', 'video/*'),
              ('FileText', 'Document', '.pdf,.doc,.docx'),
              ('MapPin', 'Location', 'location'),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 7),
              Expanded(
                child: Material(
                  color: MqColors.cream,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: MqColors.borderSoft),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onQuick(type),
                    child: SizedBox(
                      height: 63,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Lucide(icon, size: 17, color: MqColors.ink),
                          const SizedBox(height: 7),
                          Text(label, style: _t(9, weight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _MediaPanel extends StatefulWidget {
  const _MediaPanel({required this.pick, required this.onShare});
  final Future<List<String>> Function() pick;
  final ValueChanged<List<String>> onShare;

  @override
  State<_MediaPanel> createState() => _MediaPanelState();
}

class _MediaPanelState extends State<_MediaPanel> {
  List<String> _files = const [];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Share Media', style: _t(18, weight: FontWeight.w800, height: 1.2)),
      const SizedBox(height: 12),
      CustomPaint(
        foregroundPainter: _DashedBox(),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              final f = await widget.pick();
              if (mounted) setState(() => _files = f);
            },
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Lucide('Plus', size: 17),
                  const SizedBox(width: 8),
                  Text(
                    'Choose Media Files',
                    style: _t(11, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      for (final f in _files)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const Lucide('FileText', size: 16),
              const SizedBox(width: 8),
              Expanded(child: Text(f, style: _t(11))),
            ],
          ),
        ),
      MaPrimary(
        onTap: _files.isEmpty
            ? null
            : () {
                widget.onShare(_files);
                Navigator.of(context).pop();
              },
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Share'),
            SizedBox(width: 8),
            Lucide('Send', size: 17),
          ],
        ),
      ),
    ],
  );
}

class _DashedBox extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = MqColors.border
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          const Radius.circular(10),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

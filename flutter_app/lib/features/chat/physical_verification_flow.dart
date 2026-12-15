import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/live.dart';
import '../../shared/media/geotag_proof_flow.dart' show fetchDeviceLocation;
import '../../core/assets.dart';
import '../../core/data/candidate.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/media/chat_media_capture.dart';
import '../../shared/widgets/app_nav.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/mq.dart';
import 'student_verification_detail.dart';

const _pvInk = Color(0xFF0F172A);
const _pvNavy = Color(0xFF1E1B4B);
const _pvMuted = Color(0xFF64748B);
const _pvSlate = Color(0xFF475569);
const _pvBorder = Color(0xFFE5E7EB);
const _pvWarmHead = Color(0xFFFFFDF0);
const _pvGreen = Color(0xFF15803D);
const _pvGreenBg = Color(0xFFDCFCE7);

const _pvDocuments = <String>[
  '10th Original Marksheet',
  '11th Original Marksheet',
  '12th Original Marksheet',
  'Income Certificate / Salary Slip',
  'Community Certificate',
  'Aadhar Card',
  'School Recommendation Letter',
  'First Graduate Certificate',
  'Transfer Certificate (TC)',
];

const _pvSamplePhotos = <String>[
  '/assets/additional/verification-team.jpg',
  '/assets/additional/school.jpg',
  '/assets/additional/community-cover-clean.jpg',
  '/assets/additional/planting-clean.jpg',
  '/assets/additional/cleanup.jpg',
  '/assets/additional/interview.jpg',
];

const _pvMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

enum _PvStep { form, review, success, submittedReport }

/// 3-step student Physical Verification workflow opened by
/// "Proceed to Physical Verification":
/// 1. Physical Verification Form
/// 2. Review & Submit
/// 3. Physical Verification Submitted Successfully! (+ read-only report view)
class VisitReport {
  const VisitReport({
    required this.remarks,
    required this.details,
    required this.photos,
    this.voicePath,
  });
  final String remarks;

  /// Checklist, property, address, GPS, date and recommendation.
  final Map<String, dynamic> details;

  /// Captured files, not yet uploaded.
  final List<String> photos;
  final String? voicePath;
}

class PhysicalVerificationFlowScreen extends StatefulWidget {
  const PhysicalVerificationFlowScreen({
    super.key,
    required this.candidate,
    this.initialNotes = '',
    this.onSubmitted,
  });

  final Candidate candidate;
  final String initialNotes;

  /// Saves the visit. Throws if it could not be stored.
  final FutureOr<void> Function(VisitReport report)? onSubmitted;

  @override
  State<PhysicalVerificationFlowScreen> createState() =>
      _PhysicalVerificationFlowScreenState();
}

class _PhysicalVerificationFlowScreenState
    extends State<PhysicalVerificationFlowScreen> {
  final ScrollController _scroll = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final VoiceRecorder _recorder = VoiceRecorder();

  late final TextEditingController _otherThingCtrl = TextEditingController();
  late final TextEditingController _addressCtrl = TextEditingController();
  late final TextEditingController _remarksCtrl = TextEditingController(
    text: widget.initialNotes,
  );

  final GlobalKey _docsKey = GlobalKey();
  final GlobalKey _propertyKey = GlobalKey();
  final GlobalKey _thingsKey = GlobalKey();
  final GlobalKey _photosKey = GlobalKey();
  final GlobalKey _addressKey = GlobalKey();
  final GlobalKey _dateKey = GlobalKey();
  final GlobalKey _recommendKey = GlobalKey();
  final GlobalKey _remarksKey = GlobalKey();

  _PvStep _step = _PvStep.form;

  // Section 1: Checked documents (default 8 checked or interactively toggleable)
  late final List<bool> _docChecked = List<bool>.filled(
    _pvDocuments.length,
    false,
  );

  // Section 2: Property type
  String _propertyType = 'Own House';

  // Section 3: Things noticed
  bool _wellFurnished = false;
  bool _bikes = false;
  bool _newlyBought = false;
  bool _otherChecked = true;

  // Section 4: 6 photo slots (null = empty slot)
  final List<String?> _photos = List<String?>.filled(6, null);

  // Section 5 & 6: Address + live coords + verification date
  bool _locating = false;
  double? _lat;
  double? _lng;
  DateTime? _verificationDate;

  // Section 7: Recommendation
  String _recommendation = 'Selected';

  // Section 9: Voice recorder state
  bool _isPaused = false;
  bool _hasRecordedVoice = false;
  bool _voiceSaved = false;
  String? _savedAudioPath;
  int _recordedSeconds = 0;
  bool _playbackActive = false;
  double _playbackFraction = 0.0;
  Timer? _playTimer;

  DateTime? _submittedAt;
  bool _busy = false;

  Candidate get c => widget.candidate;

  @override
  void initState() {
    super.initState();
    _recorder.addListener(_onRecorderTick);
  }

  void _onRecorderTick() {
    if (!mounted) return;
    setState(() {
      if (_recorder.isRecording) {
        _recordedSeconds = _recorder.seconds;
        _hasRecordedVoice = true;
        _voiceSaved = false;
      }
    });
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _recorder.removeListener(_onRecorderTick);
    _recorder.dispose();
    _scroll.dispose();
    _otherThingCtrl.dispose();
    _addressCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  void _scrollTop() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  void _toast(String msg) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: mqText(
            size: 12.5,
            weight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    return '$day ${_pvMonths[d.month - 1]} ${d.year}';
  }

  String _formatDateTime(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final mer = d.hour < 12 ? 'AM' : 'PM';
    return '${_formatDate(d)}, ${h.toString().padLeft(2, '0')}:$min $mer';
  }

  String _formatDuration(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  int get _checkedDocCount => _docChecked.where((v) => v).length;
  List<String> get _uploadedPhotos => _photos.whereType<String>().toList();

  String get _thingsNoticedSummary {
    final items = <String>[
      if (_wellFurnished) 'Well furnished house',
      if (_bikes) 'Bikes',
      if (_newlyBought) 'Newly bought goods',
      if (_otherChecked && _otherThingCtrl.text.trim().isNotEmpty)
        _otherThingCtrl.text.trim()
      else if (_otherChecked && !_wellFurnished && !_bikes && !_newlyBought)
        'None specified',
    ];
    return items.isEmpty ? 'None recorded' : items.join(', ');
  }

  String get _effectiveAddress => _addressCtrl.text.trim().isNotEmpty
      ? _addressCtrl.text.trim()
      : c.address;

  String get _effectiveDateLabel => _formatDate(
    _verificationDate ?? (Live.on ? DateTime.now() : DateTime(2026, 11, 2)),
  );

  String get _effectiveRemarks => _remarksCtrl.text.trim().isNotEmpty
      ? _remarksCtrl.text.trim()
      : 'The details provided in the application and tele verification were found correct.';

  Future<void> _pickPhotoSlot(int index) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add Residence Photo (${index + 1} / 6)',
                style: mqText(size: 15, weight: FontWeight.w800, color: _pvInk),
              ),
              const SizedBox(height: 4),
              Text(
                'Capture a live GPS-watermarked photo or pick from your device.',
                style: mqText(size: 12, color: _pvMuted),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFEF3C7),
                  child: Lucide('Camera', size: 18, color: _pvInk),
                ),
                title: Text(
                  'Take Geotagged Photo (Camera)',
                  style: mqText(size: 13.5, weight: FontWeight.w700),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final shot = await showLiveCameraModal(
                    context,
                    title: 'Residence Verification Photo',
                    withGeotag: true,
                    eventDetails: GeotagEventDetails(
                      communityName: 'Physical Verification Team',
                      eventName: 'Candidate Home Verification',
                      address: _effectiveAddress,
                      lat: _lat ?? 11.0168,
                      lng: _lng ?? 76.9558,
                    ),
                  );
                  if (shot != null && mounted) {
                    setState(() => _photos[index] = shot.path);
                  }
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFEFF6FF),
                  child: Lucide('Image', size: 18, color: Color(0xFF1D4ED8)),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: mqText(size: 13.5, weight: FontWeight.w700),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    final file = await _picker.pickImage(
                      source: ImageSource.gallery,
                    );
                    if (file != null && mounted) {
                      setState(() => _photos[index] = file.path);
                    }
                  } catch (e) {
                    if (mounted) _toast('Could not open the gallery: $e');
                  }
                },
              ),
              if (!Live.on)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFDCFCE7),
                    child: Lucide('CheckCircle2', size: 18, color: _pvGreen),
                  ),
                  title: Text(
                    'Fill All 6 Sample Field Photos (Demo)',
                    style: mqText(size: 13.5, weight: FontWeight.w700),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      for (var i = 0; i < 6; i++) {
                        _photos[i] ??=
                            _pvSamplePhotos[i % _pvSamplePhotos.length];
                      }
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _fetchLiveLocation() async {
    setState(() => _locating = true);
    if (Live.on) {
      final at = await fetchDeviceLocation();
      if (!mounted) return;
      setState(() {
        _locating = false;
        if (at == null) return;
        _lat = at.lat;
        _lng = at.lng;
        if (_addressCtrl.text.trim().isEmpty) _addressCtrl.text = at.address;
      });
      _toast(
        at == null
            ? 'Your location could not be read. Allow location access and try again.'
            : 'Live GPS pinned: ${at.lat}° N, ${at.lng}° E',
      );
      return;
    }
    double lat = 11.0168;
    double lng = 76.9558;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            timeLimit: Duration(seconds: 4),
          ),
        );
        lat = pos.latitude;
        lng = pos.longitude;
      }
    } catch (_) {
      // Fall back smoothly on simulators / web without GPS hardware.
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _lat = lat;
      _lng = lng;
      if (_addressCtrl.text.trim().isEmpty) {
        _addressCtrl.text = c.address;
      }
    });
    _toast(
      'Live GPS pinned: ${lat.toStringAsFixed(4)}° N, ${lng.toStringAsFixed(4)}° E',
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _verificationDate ?? now,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() => _verificationDate = picked);
    }
  }

  Future<void> _startVoice() async {
    if (_recorder.isRecording) return;
    setState(() {
      _isPaused = false;
      _voiceSaved = false;
      _hasRecordedVoice = true;
    });
    await _recorder.startRecording();
  }

  Future<void> _pauseVoice() async {
    if (!_recorder.isRecording) return;
    final res = await _recorder.stopRecording();
    if (!mounted) return;
    setState(() {
      _isPaused = true;
      _savedAudioPath = res.audioPath;
      _recordedSeconds = math.max(_recordedSeconds, res.totalSeconds);
    });
    _toast('Recording paused at ${_formatDuration(_recordedSeconds)}');
  }

  Future<void> _stopVoice() async {
    if (_recorder.isRecording) {
      final res = await _recorder.stopRecording();
      if (!mounted) return;
      setState(() {
        _isPaused = false;
        _savedAudioPath = res.audioPath;
        _recordedSeconds = math.max(1, res.totalSeconds);
      });
    } else {
      setState(() => _isPaused = false);
    }
  }

  Future<void> _saveVoice() async {
    if (_recorder.isRecording) {
      await _stopVoice();
    }
    if (!mounted) return;
    setState(() {
      if (_recordedSeconds == 0 && !Live.on) _recordedSeconds = 180;
      _hasRecordedVoice = true;
      _voiceSaved = true;
    });
    _toast('Voice note saved (${_formatDuration(_recordedSeconds)})');
  }

  void _toggleReviewPlayback() {
    if (_playbackActive) {
      _playTimer?.cancel();
      setState(() => _playbackActive = false);
      return;
    }
    setState(() => _playbackActive = true);
    _playTimer?.cancel();
    _playTimer = Timer.periodic(const Duration(milliseconds: 150), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _playbackFraction += 0.05;
        if (_playbackFraction >= 1.0) {
          _playbackFraction = 0.0;
          _playbackActive = false;
          t.cancel();
        }
      });
    });
  }

  void _goReview() {
    if (Live.on) {
      final missing = [
        if (_checkedDocCount == 0) 'tick the documents you checked',
        if (_uploadedPhotos.isEmpty) 'add at least one photo',
        if (_lat == null) 'pin your live location',
        if (_verificationDate == null) 'choose the visit date',
      ];
      if (missing.isNotEmpty) {
        _toast('Before you continue: ${missing.join(', ')}.');
        return;
      }
    }
    setState(() => _step = _PvStep.review);
    _scrollTop();
  }

  void _editFromSummary([GlobalKey? targetKey]) {
    setState(() => _step = _PvStep.form);
    if (targetKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = targetKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 280),
            alignment: 0.12,
          );
        }
      });
    } else {
      _scrollTop();
    }
  }

  Future<void> _submitReport() async {
    if (_busy) return;
    final now = DateTime.now();
    setState(() => _busy = true);
    try {
      await widget.onSubmitted?.call(
        VisitReport(
          remarks: _effectiveRemarks,
          photos: _uploadedPhotos,
          voicePath: _voiceSaved ? _savedAudioPath : null,
          details: {
            'documents': [
              for (final (i, d) in _pvDocuments.indexed)
                if (_docChecked[i]) d,
            ],
            'property': _propertyType,
            'thingsNoticed': _thingsNoticedSummary,
            'address': _effectiveAddress,
            'lat': _lat,
            'lng': _lng,
            'visitedOn': _effectiveDateLabel,
            'recommendation': _recommendation,
          },
        ),
      );
    } catch (e) {
      if (mounted) _toast(accountError(e));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    setState(() {
      _submittedAt = now;
      _step = _PvStep.success;
    });
    _scrollTop();
  }

  void _goHome() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
    try {
      navReplace(context, '/dashboard');
    } catch (_) {
      // Standalone test shell without GoRouter.
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomReserve = BottomNav.reserved(context) + 18;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: DecoratedBox(
                decoration: const BoxDecoration(color: Color(0xFFFCFCFD)),
                child: Column(
                  children: [
                    SizedBox(height: topPad + 6),
                    _topChrome(),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
                        child: switch (_step) {
                          _PvStep.form => Enter(
                            key: const ValueKey('pv-form'),
                            dy: 8,
                            child: _buildFormStep(),
                          ),
                          _PvStep.review => Enter(
                            key: const ValueKey('pv-review'),
                            dy: 8,
                            child: _buildReviewStep(readOnly: false),
                          ),
                          _PvStep.submittedReport => Enter(
                            key: const ValueKey('pv-report'),
                            dy: 8,
                            child: _buildReviewStep(readOnly: true),
                          ),
                          _PvStep.success => Enter(
                            key: const ValueKey('pv-success'),
                            dy: 8,
                            child: _buildSuccessStep(),
                          ),
                        },
                      ),
                    ),
                    SizedBox(height: bottomReserve),
                  ],
                ),
              ),
            ),
          ),
          const NavWave(),
          const BottomNav(active: 'Home'),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- chrome
  Widget _topChrome() {
    Widget circleBtn({
      required String label,
      required VoidCallback onTap,
      required Widget child,
    }) => Semantics(
      button: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: rgba(0, 0, 0, 0.14),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Center(child: child)),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          circleBtn(
            label: 'Back',
            onTap: () {
              if (_step == _PvStep.review) {
                setState(() => _step = _PvStep.form);
              } else if (_step == _PvStep.submittedReport) {
                setState(() => _step = _PvStep.success);
              } else {
                Navigator.of(context).maybePop(_step == _PvStep.success);
              }
            },
            child: Lucide(
              _step == _PvStep.form ? 'Menu' : 'ArrowLeft',
              size: 19,
              color: _pvInk,
            ),
          ),
          const Expanded(child: Logo(small: true)),
          circleBtn(
            label: 'Notifications',
            onTap: () =>
                _toast('Physical verification draft auto-saved for ${c.name}.'),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Lucide('Bell', size: 19, color: _pvInk),
                Positioned(
                  top: -1,
                  right: -1,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Volunteer Profile',
            onTap: () => navTo(context, '/profile'),
            child: GestureDetector(
              onTap: () => navTo(context, '/profile'),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.12))],
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  a('dashboard/student-avatar-clean.jpg'),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Lucide('User', size: 18, color: _pvInk),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroBanner({
    required String icon,
    required String title,
    required String subtitle,
    required String artAsset,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFDF0), Color(0xFFFEF9C3), Color(0xFFFEF3C7)],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFFDE68A)),
      boxShadow: [cssShadow(0, 3, 10, rgba(245, 158, 11, 0.08))],
    ),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: MqColors.yellow,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [cssShadow(0, 2, 6, rgba(0, 0, 0, 0.08))],
          ),
          child: Center(
            child: Lucide(icon, size: 22, color: _pvInk, strokeWidth: 2.3),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: mqText(
                  size: 16,
                  weight: FontWeight.w800,
                  color: _pvNavy,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: mqText(size: 11, color: _pvSlate, height: 1.32),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 84,
          height: 62,
          child: Image.asset(
            a(artAsset),
            fit: BoxFit.contain,
            alignment: Alignment.centerRight,
          ),
        ),
      ],
    ),
  );

  Widget _candidateCard({required bool submittedBadge}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _pvBorder),
      boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.04))],
    ),
    child: Row(
      children: [
        Container(
          width: 64,
          height: 70,
          decoration: BoxDecoration(
            color: const Color(0xFFDBEAFE),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: candidatePhoto(c.photoUrl, label: c.name),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.name,
                style: mqText(size: 16, weight: FontWeight.w800, color: _pvInk),
              ),
              const SizedBox(height: 2),
              Text(
                'App ID : ${c.applicationNo}',
                style: mqText(
                  size: 12,
                  weight: FontWeight.w500,
                  color: const Color(0xFF4B5563),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Lucide('MapPin', size: 13, color: _pvInk),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      c.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mqText(
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: _pvInk,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: submittedBadge ? _pvGreenBg : const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: submittedBadge
                  ? const Color(0xFFBBF7D0)
                  : const Color(0xFFFDE68A),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: Color(0xFF16A34A),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Lucide(
                    'Check',
                    size: 11,
                    color: Colors.white,
                    strokeWidth: 3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                submittedBadge
                    ? 'Report\nSubmitted'
                    : 'Tele Verification\nCompleted',
                style: mqText(
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: submittedBadge ? _pvGreen : _pvInk,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _sectionCard({
    Key? sectionKey,
    required String icon,
    required String title,
    String? subtitle,
    bool requiredField = false,
    Widget? trailing,
    required Widget child,
  }) => Container(
    key: sectionKey,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _pvBorder),
      boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.03))],
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: const BoxDecoration(
            color: _pvWarmHead,
            border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Center(
                  child: Lucide(
                    icon,
                    size: 15,
                    color: _pvInk,
                    strokeWidth: 2.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: title,
                    style: mqText(
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: _pvNavy,
                    ),
                    children: [
                      if (subtitle != null)
                        TextSpan(
                          text: ' $subtitle',
                          style: mqText(
                            size: 11.5,
                            weight: FontWeight.w500,
                            color: _pvSlate,
                          ),
                        ),
                      if (requiredField)
                        TextSpan(
                          text: ' *',
                          style: mqText(
                            size: 13.5,
                            weight: FontWeight.w800,
                            color: const Color(0xFFDC2626),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.all(12), child: child),
      ],
    ),
  );

  // ================================================================ STEP 1
  Widget _buildFormStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroBanner(
          icon: 'Home',
          title: 'Physical Verification Form',
          subtitle:
              "Verify the student's details by visiting the student's house and submit the physical verification report.",
          artAsset: 'communities/pv-banner-art.png',
        ),
        const SizedBox(height: 10),
        _candidateCard(submittedBadge: false),
        const SizedBox(height: 10),

        // 1. Document checklist
        _sectionCard(
          sectionKey: _docsKey,
          icon: 'ClipboardList',
          title: '1. Have you checked all the below data?',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _checkedDocCount > 0
                  ? _pvGreenBg
                  : const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$_checkedDocCount / ${_pvDocuments.length}',
              style: mqText(
                size: 11,
                weight: FontWeight.w700,
                color: _checkedDocCount > 0 ? _pvGreen : _pvSlate,
              ),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, cons) {
              if (cons.maxWidth < 330) {
                return Column(
                  children: [
                    for (var i = 0; i < _pvDocuments.length; i++)
                      _docCheckItem(i),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          for (var i = 0; i < 5; i++) _docCheckItem(i),
                        ],
                      ),
                    ),
                    const VerticalDivider(
                      width: 14,
                      thickness: 1,
                      color: Color(0xFFE5E7EB),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          for (var i = 5; i < 9; i++) _docCheckItem(i),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        // 2. Property Type & 3. Things noticed
        LayoutBuilder(
          builder: (context, cons) {
            final propCard = _sectionCard(
              sectionKey: _propertyKey,
              icon: 'Home',
              title: '2. Property Type',
              requiredField: true,
              child: Column(
                children: [
                  _radioRow(
                    label: 'Own House',
                    selected: _propertyType == 'Own House',
                    onTap: () => setState(() => _propertyType = 'Own House'),
                  ),
                  const SizedBox(height: 6),
                  _radioRow(
                    label: 'Rented House',
                    selected: _propertyType == 'Rented House',
                    onTap: () => setState(() => _propertyType = 'Rented House'),
                  ),
                ],
              ),
            );
            final thingsCard = _sectionCard(
              sectionKey: _thingsKey,
              icon: 'ClipboardList',
              title: '3. Things noticed in the house',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _thingCheck(
                    'Well furnished house',
                    _wellFurnished,
                    (v) => setState(() => _wellFurnished = v),
                  ),
                  _thingCheck(
                    'Bikes',
                    _bikes,
                    (v) => setState(() => _bikes = v),
                  ),
                  _thingCheck(
                    'Newly bought goods\n(e.g., Washing Machine, TV, Fridge, etc.)',
                    _newlyBought,
                    (v) => setState(() => _newlyBought = v),
                  ),
                  const SizedBox(height: 4),
                  _thingCheck(
                    'Other',
                    _otherChecked,
                    (v) => setState(() => _otherChecked = v),
                  ),
                  if (_otherChecked)
                    Padding(
                      padding: const EdgeInsets.only(left: 28, top: 4),
                      child: TextField(
                        controller: _otherThingCtrl,
                        style: mqText(size: 12, color: _pvInk),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Specify (e.g., Car, AC, etc.)',
                          hintStyle: mqText(
                            size: 11.5,
                            color: const Color(0xFF9CA3AF),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF9FAFB),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _pvBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _pvBorder),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
            if (cons.maxWidth < 340) {
              return Column(
                children: [propCard, const SizedBox(height: 10), thingsCard],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 10, child: propCard),
                  const SizedBox(width: 10),
                  Expanded(flex: 13, child: thingsCard),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),

        // 4. Upload Photos (6 slots cleanly arranged in 3x2 grid for mobile accessibility)
        _sectionCard(
          sectionKey: _photosKey,
          icon: 'Image',
          title: '4. Upload Photos',
          subtitle: '(Minimum 6 photos)',
          requiredField: true,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _uploadedPhotos.length >= 6
                  ? _pvGreenBg
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${_uploadedPhotos.length} / 6',
              style: mqText(
                size: 11,
                weight: FontWeight.w700,
                color: _uploadedPhotos.length >= 6
                    ? _pvGreen
                    : const Color(0xFF92400E),
              ),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, cons) {
              final cols = cons.maxWidth >= 440 ? 6 : 3;
              const spacing = 8.0;
              final itemW = (cons.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (var i = 0; i < 6; i++)
                    _photoSlot(i, itemW, cols == 6 ? 68 : 78),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        // 5. Address Verified & 6. Verification Date
        LayoutBuilder(
          builder: (context, cons) {
            final addrCard = _sectionCard(
              sectionKey: _addressKey,
              icon: 'MapPin',
              title: '5. Address Verified',
              requiredField: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _addressCtrl,
                    minLines: 2,
                    maxLines: 3,
                    style: mqText(size: 12, color: _pvInk),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          'Enter address verification details (e.g., House located, landmarks, etc.)',
                      hintStyle: mqText(
                        size: 11,
                        color: const Color(0xFF9CA3AF),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF9FAFB),
                      contentPadding: const EdgeInsets.all(10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _pvBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _pvBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Semantics(
                      button: true,
                      label: 'Use Live Location',
                      onTap: _locating ? null : _fetchLiveLocation,
                      child: InkWell(
                        onTap: _locating ? null : _fetchLiveLocation,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SvgPicture.string(
                                googleMapsPinSvg,
                                width: 15,
                                height: 15,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _locating
                                    ? 'Locating...'
                                    : _lat != null
                                    ? 'GPS Pinned ✓'
                                    : 'Live Location',
                                style: mqText(
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                  color: _pvInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
            final dateCard = _sectionCard(
              sectionKey: _dateKey,
              icon: 'Calendar',
              title: '6. Verification Date',
              requiredField: true,
              child: Semantics(
                button: true,
                label: 'Select Verification Date',
                onTap: _pickDate,
                child: InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _pvBorder),
                    ),
                    child: Row(
                      children: [
                        const Lucide('Calendar', size: 16, color: _pvSlate),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _verificationDate == null
                                ? 'Select Date'
                                : _formatDate(_verificationDate!),
                            style: mqText(
                              size: 12,
                              weight: _verificationDate == null
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: _verificationDate == null
                                  ? const Color(0xFF9CA3AF)
                                  : _pvInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            if (cons.maxWidth < 340) {
              return Column(
                children: [addrCard, const SizedBox(height: 10), dateCard],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 14, child: addrCard),
                  const SizedBox(width: 10),
                  Expanded(flex: 10, child: dateCard),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),

        // 7. Volunteer Recommendation
        _sectionCard(
          sectionKey: _recommendKey,
          icon: 'Award',
          title: '7. Volunteer Recommendation',
          requiredField: true,
          child: Row(
            children: [
              _radioRow(
                label: 'Selected',
                selected: _recommendation == 'Selected',
                onTap: () => setState(() => _recommendation = 'Selected'),
              ),
              const SizedBox(width: 24),
              _radioRow(
                label: 'Not Selected',
                selected: _recommendation == 'Not Selected',
                onTap: () => setState(() => _recommendation = 'Not Selected'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 8. Remarks
        _sectionCard(
          sectionKey: _remarksKey,
          icon: 'Pencil',
          title: '8. Remarks',
          requiredField: true,
          child: TextField(
            controller: _remarksCtrl,
            minLines: 2,
            maxLines: 4,
            style: mqText(size: 12.5, color: _pvInk),
            decoration: InputDecoration(
              hintText:
                  'Enter your remarks about the verification (e.g., family background, living conditions, etc.)',
              hintStyle: mqText(size: 11.5, color: const Color(0xFF9CA3AF)),
              filled: true,
              fillColor: const Color(0xFFF9FAFB),
              contentPadding: const EdgeInsets.all(11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _pvBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _pvBorder),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // 9. Voice Recorder
        _sectionCard(
          icon: 'Mic',
          title: '9. Voice Recorder',
          trailing: _voiceSaved
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _pvGreenBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Saved ✓',
                    style: mqText(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: _pvGreen,
                    ),
                  ),
                )
              : null,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _WaveformBars(
                      activeCount: _recorder.isRecording
                          ? ((_recordedSeconds * 3) % 28).clamp(4, 28)
                          : _hasRecordedVoice
                          ? 18
                          : 12,
                    ),
                  ),
                  Container(
                    height: 28,
                    width: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: _pvBorder,
                  ),
                  Text(
                    '${_formatDuration(_recordedSeconds)} / 03:00',
                    style:
                        mqText(
                          size: 12,
                          weight: FontWeight.w700,
                          color: _pvInk,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _recorderBtn(
                      label: _isPaused ? 'Resume' : 'Start',
                      icon: const Lucide('Play', size: 13, color: _pvInk),
                      bg: _recorder.isRecording
                          ? MqColors.yellow
                          : const Color(0xFFFDE68A),
                      fg: _pvInk,
                      onTap: _startVoice,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _recorderBtn(
                      label: 'Pause',
                      icon: const Lucide('Pause', size: 13, color: _pvSlate),
                      bg: const Color(0xFFF1F5F9),
                      fg: _pvInk,
                      onTap: _pauseVoice,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _recorderBtn(
                      label: 'Stop',
                      icon: const Lucide(
                        'Square',
                        size: 12,
                        color: Color(0xFFDC2626),
                        fill: Color(0xFFDC2626),
                      ),
                      bg: const Color(0xFFFEE2E2),
                      fg: const Color(0xFF991B1B),
                      borderColor: const Color(0xFFFECACA),
                      onTap: _stopVoice,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _recorderBtn(
                      label: 'Save',
                      icon: const Icon(
                        Icons.save_outlined,
                        size: 14,
                        color: _pvInk,
                      ),
                      bg: const Color(0xFFFEF08A),
                      fg: _pvInk,
                      onTap: _saveVoice,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Bottom Form Buttons
        Row(
          children: [
            Expanded(
              child: _outlinePillBtn(
                label: 'Previous (Tele Verification)',
                leading: const Lucide('ArrowLeft', size: 15, color: _pvInk),
                onTap: () => Navigator.of(context).maybePop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _yellowPillBtn(
                label: 'Review & Submit',
                trailing: const Lucide('ArrowRight', size: 16, color: _pvInk),
                onTap: _goReview,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _docCheckItem(int index) {
    final checked = _docChecked[index];
    return Semantics(
      checked: checked,
      label: _pvDocuments[index],
      onTap: () => setState(() => _docChecked[index] = !checked),
      child: InkWell(
        onTap: () => setState(() => _docChecked[index] = !checked),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _yellowCheckbox(checked),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _pvDocuments[index],
                  style: mqText(
                    size: 11.5,
                    weight: FontWeight.w500,
                    color: _pvInk,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thingCheck(String label, bool value, ValueChanged<bool> onChanged) =>
      Semantics(
        checked: value,
        label: label.replaceAll('\n', ' '),
        onTap: () => onChanged(!value),
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _yellowCheckbox(value),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: mqText(
                      size: 11.5,
                      weight: FontWeight.w500,
                      color: _pvInk,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _yellowCheckbox(bool checked) => Container(
    width: 18,
    height: 18,
    margin: const EdgeInsets.only(top: 1),
    decoration: BoxDecoration(
      color: checked ? MqColors.yellow : Colors.white,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(
        color: checked ? const Color(0xFFD97706) : const Color(0xFFCBD5E1),
        width: 1.5,
      ),
    ),
    child: checked
        ? const Center(
            child: Lucide('Check', size: 12, color: _pvInk, strokeWidth: 3),
          )
        : null,
  );

  Widget _radioRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => Semantics(
    selected: selected,
    button: true,
    label: label,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? const Color(0xFFFEF9C3) : Colors.white,
                border: Border.all(
                  color: selected ? MqColors.yellow : const Color(0xFFCBD5E1),
                  width: 1.8,
                ),
              ),
              child: selected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: MqColors.gold,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: mqText(
                size: 12.5,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
                color: _pvInk,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _photoSlot(int index, double width, double height) {
    final path = _photos[index];
    if (path != null) {
      return SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: proofImage(path, label: 'Verification photo ${index + 1}'),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: Semantics(
                button: true,
                label: 'Remove photo ${index + 1}',
                onTap: () => setState(() => _photos[index] = null),
                child: GestureDetector(
                  onTap: () => setState(() => _photos[index] = null),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      color: Color(0xCC0F172A),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Lucide('X', size: 12, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      button: true,
      label: 'Add Photo ${index + 1}',
      onTap: () => _pickPhotoSlot(index),
      child: InkWell(
        onTap: () => _pickPhotoSlot(index),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: width,
          height: height,
          child: CustomPaint(
            painter: const _PvDashedBorderPainter(
              color: Color(0xFFCBD5E1),
              radius: 12,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 22,
                  color: _pvSlate,
                ),
                const SizedBox(height: 4),
                Text(
                  'Add Photo',
                  style: mqText(
                    size: 10.5,
                    weight: FontWeight.w600,
                    color: _pvSlate,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recorderBtn({
    required String label,
    required Widget icon,
    required Color bg,
    required Color fg,
    Color? borderColor,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: borderColor == null ? null : Border.all(color: borderColor),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 4),
                Text(
                  label,
                  style: mqText(size: 12, weight: FontWeight.w700, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  // ================================================================ STEP 2
  Widget _buildReviewStep({required bool readOnly}) {
    final docsCount = _checkedDocCount > 0 ? _checkedDocCount : 8;
    final thumbs = _uploadedPhotos.isNotEmpty
        ? _uploadedPhotos
        : _pvSamplePhotos.take(6).toList();
    final remainingCount = math.max(0, thumbs.length - 3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroBanner(
          icon: 'ClipboardCheck',
          title: readOnly ? 'Submitted Verification Report' : 'Review & Submit',
          subtitle: readOnly
              ? 'Read-only summary of the submitted physical verification report.'
              : 'Review all the collected details of the physical verification before final submission.',
          artAsset: 'admin/clipboard.png',
        ),
        const SizedBox(height: 10),
        _candidateCard(submittedBadge: readOnly),
        const SizedBox(height: 10),

        // Verification Summary header strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: _pvWarmHead,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: MqColors.yellow,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Center(
                  child: Lucide('ClipboardList', size: 15, color: _pvInk),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Verification Summary',
                  style: mqText(
                    size: 14,
                    weight: FontWeight.w800,
                    color: _pvNavy,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _pvGreenBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Text(
                  'All Details Verified ✓',
                  style: mqText(
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: _pvGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Row 1: Verified Documents & Property Type
        _summaryPair(
          _summaryTile(
            icon: 'ClipboardList',
            title: 'Verified Documents',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_docsKey),
            body: Text(
              '$docsCount Items',
              style: mqText(size: 12, color: _pvSlate),
            ),
          ),
          _summaryTile(
            icon: 'Home',
            title: 'Property Type',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_propertyKey),
            body: Text(_propertyType, style: mqText(size: 12, color: _pvSlate)),
          ),
        ),
        const SizedBox(height: 10),

        // Row 2: Things Noticed & Uploaded Photos
        _summaryPair(
          _summaryTile(
            icon: 'ClipboardList',
            title: 'Things Noticed',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_thingsKey),
            body: Text(
              _thingsNoticedSummary,
              style: mqText(size: 12, color: _pvSlate, height: 1.35),
            ),
          ),
          _summaryTile(
            icon: 'Image',
            title: 'Uploaded Photos',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_photosKey),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${thumbs.length} Photos',
                  style: mqText(size: 12, color: _pvSlate),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 0; i < math.min(3, thumbs.length); i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: proofImage(
                              thumbs[i],
                              label: 'Uploaded proof ${i + 1}',
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (remainingCount > 0) ...[
                      const SizedBox(width: 5),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: _pvBorder),
                            ),
                            child: Center(
                              child: Text(
                                '+$remainingCount',
                                style: mqText(
                                  size: 11.5,
                                  weight: FontWeight.w800,
                                  color: _pvInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Row 3: Address Verified & Verification Date
        _summaryPair(
          _summaryTile(
            icon: 'MapPin',
            title: 'Address Verified',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_addressKey),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _effectiveAddress,
                  style: mqText(size: 11.5, color: _pvSlate, height: 1.32),
                ),
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: 'View Location on Map',
                  onTap: () => openExternal(
                    context,
                    Uri.parse(
                      'https://maps.google.com/?q=${_lat ?? 11.0168},${_lng ?? 76.9558}',
                    ),
                  ),
                  child: InkWell(
                    onTap: () => openExternal(
                      context,
                      Uri.parse(
                        'https://maps.google.com/?q=${_lat ?? 11.0168},${_lng ?? 76.9558}',
                      ),
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SvgPicture.string(
                              googleMapsPinSvg,
                              width: 14,
                              height: 14,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'View Location',
                              style: mqText(
                                size: 11,
                                weight: FontWeight.w700,
                                color: _pvInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _summaryTile(
            icon: 'Calendar',
            title: 'Verification Date',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_dateKey),
            body: Text(
              _effectiveDateLabel,
              style: mqText(size: 12, color: _pvSlate),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Row 4: Volunteer Recommendation & Remarks
        _summaryPair(
          _summaryTile(
            icon: 'Award',
            title: 'Volunteer Recommendation',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_recommendKey),
            body: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: _recommendation == 'Selected'
                    ? _pvGreenBg
                    : const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                _recommendation,
                style: mqText(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: _recommendation == 'Selected'
                      ? _pvGreen
                      : const Color(0xFFB91C1C),
                ),
              ),
            ),
          ),
          _summaryTile(
            icon: 'Pencil',
            title: 'Remarks',
            showChevron: !readOnly,
            onTap: readOnly ? null : () => _editFromSummary(_remarksKey),
            body: Text(
              _effectiveRemarks,
              style: mqText(size: 11.5, color: _pvSlate, height: 1.32),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Voice Recorder playback summary card
        _sectionCard(
          icon: 'Mic',
          title: 'Voice Recorder',
          child: Row(
            children: [
              Semantics(
                button: true,
                label: _playbackActive
                    ? 'Pause recorded voice'
                    : 'Play recorded voice',
                onTap: _toggleReviewPlayback,
                child: GestureDetector(
                  onTap: _toggleReviewPlayback,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: MqColors.yellow,
                      shape: BoxShape.circle,
                      boxShadow: [cssShadow(0, 2, 6, rgba(254, 200, 2, 0.35))],
                    ),
                    child: Center(
                      child: Lucide(
                        _playbackActive ? 'Pause' : 'Play',
                        size: 16,
                        color: _pvInk,
                        fill: _pvInk,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WaveformBars(
                  activeCount: _playbackActive
                      ? (_playbackFraction * 28).round().clamp(2, 28)
                      : 12,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _formatDuration(_recordedSeconds > 0 ? _recordedSeconds : 180),
                style: mqText(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: _pvInk,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: 'Download Voice Recording',
                onTap: () => _toast(
                  _savedAudioPath != null
                      ? 'Voice recording exported.'
                      : 'Voice note (${_formatDuration(_recordedSeconds > 0 ? _recordedSeconds : 180)}) downloaded.',
                ),
                child: InkWell(
                  onTap: () => _toast(
                    'Voice note (${_formatDuration(_recordedSeconds > 0 ? _recordedSeconds : 180)}) downloaded.',
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 36,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Center(
                      child: Lucide('Download', size: 16, color: _pvInk),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (!readOnly) ...[
          // Ready to Submit banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              children: [
                const _ScallopedBadge(
                  bg: Color(0xFF22C55E),
                  iconColor: Colors.white,
                  size: 46,
                ),
                Container(
                  width: 1,
                  height: 44,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: const Color(0xFFBBF7D0),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ready to Submit?',
                        style: mqText(
                          size: 15,
                          weight: FontWeight.w800,
                          color: _pvNavy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Please ensure all the details are correct. Once submitted, changes cannot be made.',
                        style: mqText(
                          size: 11.5,
                          color: _pvSlate,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                flex: 10,
                child: _outlinePillBtn(
                  label: 'Edit Details',
                  leading: const Lucide('ArrowLeft', size: 15, color: _pvInk),
                  onTap: () => _editFromSummary(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 15,
                child: _yellowPillBtn(
                  label: _busy ? 'Submitting…' : 'Submit Physical Verification',
                  trailing: const Lucide(
                    'Check',
                    size: 16,
                    color: _pvInk,
                    strokeWidth: 2.8,
                  ),
                  onTap: _submitReport,
                ),
              ),
            ],
          ),
        ] else ...[
          _yellowPillBtn(
            label: 'Back to Confirmation',
            trailing: const Lucide('ArrowLeft', size: 16, color: _pvInk),
            onTap: () => setState(() => _step = _PvStep.success),
          ),
        ],
      ],
    );
  }

  Widget _summaryPair(Widget left, Widget right) => LayoutBuilder(
    builder: (context, cons) {
      if (cons.maxWidth < 330) {
        return Column(children: [left, const SizedBox(height: 10), right]);
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        ),
      );
    },
  );

  Widget _summaryTile({
    required String icon,
    required String title,
    required Widget body,
    bool showChevron = true,
    VoidCallback? onTap,
  }) => Semantics(
    button: onTap != null,
    label: 'Edit $title',
    onTap: onTap,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _pvBorder),
            boxShadow: [cssShadow(0, 2, 6, rgba(0, 0, 0, 0.03))],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(child: Lucide(icon, size: 15, color: _pvInk)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: mqText(
                              size: 12.5,
                              weight: FontWeight.w800,
                              color: _pvNavy,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (showChevron)
                          const Lucide(
                            'ChevronRight',
                            size: 14,
                            color: _pvSlate,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    body,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  // ================================================================ STEP 3
  Widget _buildSuccessStep() {
    final stamp = _formatDateTime(
      _submittedAt ?? DateTime(2026, 11, 2, 13, 28),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Celebratory Hero Header
        Stack(
          alignment: Alignment.topCenter,
          children: [
            Container(
              height: 138,
              decoration: BoxDecoration(
                gradient: const RadialGradient(
                  center: Alignment(0, -0.2),
                  radius: 0.9,
                  colors: [Color(0xFFFEF3C7), Color(0x00FFFBEB)],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Opacity(
                    opacity: 0.9,
                    child: SizedBox(
                      width: 112,
                      height: 82,
                      child: Image.asset(
                        a('communities/pv-banner-art.png'),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 18),
                    child: _ScallopedBadge(
                      bg: MqColors.yellow,
                      iconColor: Colors.white,
                      size: 76,
                      checkSize: 34,
                    ),
                  ),
                  Opacity(
                    opacity: 0.92,
                    child: SizedBox(
                      width: 102,
                      height: 82,
                      child: Image.asset(
                        a('admin/clipboard.png'),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Physical Verification\nSubmitted Successfully!',
          textAlign: TextAlign.center,
          style: mqText(
            size: 21,
            weight: FontWeight.w800,
            color: _pvInk,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'The physical verification report for the student has been submitted successfully.',
          textAlign: TextAlign.center,
          style: mqText(size: 12.5, color: _pvSlate, height: 1.38),
        ),
        const SizedBox(height: 16),

        _candidateCard(submittedBadge: true),
        const SizedBox(height: 12),

        // Submission Details card
        _sectionCard(
          icon: 'FileText',
          title: 'Submission Details',
          child: Column(
            children: [
              _detailRow(
                'Calendar',
                'Submitted On',
                Text(stamp, style: _rowVal()),
              ),
              _detailRow(
                'User',
                'Submitted By',
                Text('Volunteer', style: _rowVal()),
              ),
              _detailRow(
                'ClipboardList',
                'Verification Type',
                Text('Physical Verification', style: _rowVal()),
              ),
              _detailRow(
                'BadgeCheck',
                'Application Status',
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _pvGreenBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Physical Verification Completed',
                    style: mqText(
                      size: 11,
                      weight: FontWeight.w700,
                      color: _pvGreen,
                    ),
                  ),
                ),
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // What's Next? info card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF08A),
                  shape: BoxShape.circle,
                  border: Border.all(color: MqColors.yellow),
                ),
                child: const Center(
                  child: Lucide('Info', size: 18, color: _pvInk),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "What's Next?",
                      style: mqText(
                        size: 14.5,
                        weight: FontWeight.w800,
                        color: _pvNavy,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'The report will be reviewed by the Maatram team. You will be notified once the status is updated.',
                      style: mqText(size: 12, color: _pvSlate, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        _yellowPillBtn(
          label: 'Back to Home',
          leading: const Lucide('House', size: 18, color: _pvInk),
          onTap: _goHome,
        ),
        const SizedBox(height: 10),
        _outlinePillBtn(
          label: 'View Submitted Report',
          leading: const Lucide('FileText', size: 17, color: _pvInk),
          onTap: () {
            setState(() => _step = _PvStep.submittedReport);
            _scrollTop();
          },
        ),
      ],
    );
  }

  TextStyle _rowVal() =>
      mqText(size: 12.5, weight: FontWeight.w700, color: _pvInk);

  Widget _detailRow(
    String icon,
    String label,
    Widget value, {
    bool isLast = false,
  }) => Container(
    padding: const EdgeInsets.symmetric(vertical: 9),
    decoration: BoxDecoration(
      border: isLast
          ? null
          : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
    ),
    child: Row(
      children: [
        Lucide(icon, size: 16, color: _pvSlate),
        const SizedBox(width: 9),
        Expanded(
          flex: 5,
          child: Text(
            label,
            style: mqText(size: 12.5, weight: FontWeight.w500, color: _pvSlate),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 6,
          child: Align(alignment: Alignment.centerRight, child: value),
        ),
      ],
    ),
  );

  Widget _yellowPillBtn({
    required String label,
    Widget? leading,
    Widget? trailing,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        gradient: mqButtonGradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [cssShadow(0, 4, 12, rgba(254, 200, 2, 0.38))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 7)],
                  Text(
                    label,
                    style: mqText(
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: _pvInk,
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 7), trailing],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _outlinePillBtn({
    required String label,
    Widget? leading,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFD1D5DB), width: 1.4),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 7)],
                  Text(
                    label,
                    style: mqText(
                      size: 13,
                      weight: FontWeight.w700,
                      color: _pvInk,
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

class _PvDashedBorderPainter extends CustomPainter {
  const _PvDashedBorderPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 8) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 4.5, metric.length)),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PvDashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

class _WaveformBars extends StatelessWidget {
  const _WaveformBars({required this.activeCount});
  final int activeCount;

  static const _heights = <double>[
    0.25,
    0.4,
    0.7,
    0.45,
    0.9,
    0.65,
    1.0,
    0.8,
    0.55,
    0.85,
    0.95,
    0.6,
    0.45,
    0.75,
    0.5,
    0.35,
    0.65,
    0.8,
    0.55,
    0.4,
    0.7,
    0.5,
    0.35,
    0.55,
    0.4,
    0.3,
    0.45,
    0.25,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < _heights.length; i++)
            Container(
              width: 2.8,
              height: 6 + 22 * _heights[i],
              decoration: BoxDecoration(
                color: i < activeCount
                    ? MqColors.yellow
                    : const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScallopedBadge extends StatelessWidget {
  const _ScallopedBadge({
    required this.bg,
    required this.iconColor,
    required this.size,
    this.checkSize = 22,
  });

  final Color bg;
  final Color iconColor;
  final double size;
  final double checkSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ScallopPainter(color: bg),
        child: Center(
          child: Lucide(
            'Check',
            size: checkSize,
            color: iconColor,
            strokeWidth: 3.2,
          ),
        ),
      ),
    );
  }
}

class _ScallopPainter extends CustomPainter {
  const _ScallopPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outer = size.width / 2;
    final inner = outer * 0.82;
    const lobes = 12;
    final path = Path();
    for (var i = 0; i < lobes * 2; i++) {
      final a = (i * math.pi) / lobes;
      final r = i.isEven ? outer : inner;
      final pt = Offset(
        center.dx + math.cos(a) * r,
        center.dy + math.sin(a) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ScallopPainter old) => old.color != color;
}

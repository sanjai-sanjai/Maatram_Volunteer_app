import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/media/chat_media_capture.dart' show VoiceRecorder;
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';
import 'reg_widgets.dart';

/// Port of `routes/register.volunteer.tsx`.
class RegisterVolunteerScreen extends StatefulWidget {
  const RegisterVolunteerScreen({super.key});

  @override
  State<RegisterVolunteerScreen> createState() =>
      _RegisterVolunteerScreenState();
}

class _RegisterVolunteerScreenState extends State<RegisterVolunteerScreen> {
  static const _statuses = [
    ('Student', 'GraduationCap'),
    ('Employee', 'Briefcase'),
    ('Business', 'Store'),
    ('Other', 'MoreHorizontal'),
  ];
  static const _avail = [
    ('Weekdays', 'CalendarDays'),
    ('Weekends', 'CalendarDays'),
    ('Both', 'CalendarCheck'),
  ];

  String _status = 'Student';
  String _location = '';
  String _availability = 'Weekdays';
  String _mode = 'type';
  final _text = TextEditingController();
  final _recorder = VoiceRecorder();
  UploadFile? _idProof;
  UploadFile? _voice;
  int _voiceSecs = 0;
  bool _busy = false;
  String? _error;

  static const _maxVoiceSecs = 60;

  @override
  void initState() {
    super.initState();
    _recorder.addListener(_onRecorder);
  }

  @override
  void dispose() {
    _recorder.removeListener(_onRecorder);
    _recorder.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onRecorder() {
    if (!mounted) return;
    setState(() {});
    if (_recorder.isRecording && _recorder.seconds >= _maxVoiceSecs) {
      _toggleRec();
    }
  }

  Future<void> _toggleRec() async {
    if (!_recorder.isRecording) {
      setState(() => _error = null);
      await _recorder.startRecording();
      // Without a microphone the recorder only simulates, which must not be
      // sent as a real answer.
      if (_recorder.hasPermission != true) {
        await _recorder.cancelRecording();
        if (mounted) {
          setState(
            () => _error =
                'Microphone access is needed to record. You can type your response instead.',
          );
        }
      }
      return;
    }
    try {
      final r = await _recorder.stopRecording();
      final path = r.audioPath;
      if (path == null) throw const FormatException('Nothing was recorded.');
      final bytes = await XFile(path).readAsBytes();
      // Browsers without AAC record WebM, which starts with these bytes.
      final webm = bytes.length > 1 && bytes[0] == 0x1A && bytes[1] == 0x45;
      final file = UploadFile(webm ? 'voice.webm' : 'voice.m4a', bytes);
      if (file.problem != null) throw FormatException(file.problem!);
      if (!mounted) return;
      setState(() {
        _voice = file;
        _voiceSecs = r.totalSeconds;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is FormatException
            ? e.message
            : 'The voice note could not be saved: $e',
      );
    }
  }

  Future<void> _pickFile() async {
    try {
      final f = await pickIdProof();
      if (f != null && mounted) {
        setState(() {
          _idProof = f;
          _error = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) showMessage(context, 'Could not open files: $e');
    }
  }

  Future<void> _submit() async {
    final typed = _mode == 'type';
    final email = RegDraft.email, password = RegDraft.password;
    final error = email == null || password == null
        ? 'Please go back and complete Basic Details first.'
        : _recorder.isRecording
        ? 'Stop the recording first.'
        : _location.isEmpty
        ? 'Choose your location.'
        : _idProof == null
        ? 'Upload your ID proof.'
        : typed && _text.text.trim().isEmpty
        ? 'Tell us why you want to volunteer.'
        : !typed && _voice == null
        ? 'Record your voice note, or type your response.'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _busy = true);
    try {
      final result = await AuthStore.I.signUp(
        email: email!,
        password: password!,
        details: {
          'full_name': RegDraft.name ?? '',
          'phone': RegDraft.mobile ?? '',
          'working_status': _status,
          'location': _location,
          'availability': _availability,
          'motivation': typed ? _text.text.trim() : '',
        },
        files: {
          'id_doc_path': _idProof!,
          'photo_path': ?RegDraft.photo,
          if (!typed) 'voice_path': _voice!,
        },
      );
      RegDraft.password = null;
      RegDraft.confirmEmail = result == SignUpResult.confirmEmail;
      if (mounted) navReplace(context, '/register/submitted');
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String t, {double bottom = 3}) => Padding(
    padding: EdgeInsets.only(bottom: bottom),
    child: Text(t, style: regLabelStyle(context)),
  );

  Widget _chipGrid(
    List<(String, String)> items,
    String value,
    ValueChanged<String> onTap,
  ) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: RegChip(
              label: items[i].$1,
              icon: items[i].$2,
              pressed: value == items[i].$1,
              onTap: () => onTap(items[i].$1),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final locations = (MockData.I.mock['locations'] as List).cast<String>();
    final inputStyle = regInputStyle(context);
    final segFs = vw(context, 2.4, 9, 12);

    Widget segBtn(String mode, String icon, String label) {
      final on = _mode == mode;
      return Expanded(
        child: Semantics(
          button: true,
          toggled: on,
          child: GestureDetector(
            onTap: () => setState(() => _mode = mode),
            child: Container(
              constraints: const BoxConstraints(minHeight: 26),
              decoration: BoxDecoration(
                color: on ? null : Colors.white,
                gradient: on
                    ? cssGradient(100, const [
                        Color(0xFFFFF0B0),
                        Color(0xFFFFE07A),
                      ])
                    : null,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Lucide(icon, size: 13, color: MqColors.ink),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: mqText(
                        size: segFs,
                        weight: on ? FontWeight.w600 : FontWeight.w400,
                        color: MqColors.ink,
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

    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const RegHeader(step: 2, back: '/register/basic'),
        RegCard(
          children: [
            const SecHead(
              title: 'Know You Better',
              sub: 'Help us understand you and your volunteering interest.',
            ),
            FieldRow(
              icon: 'Briefcase',
              boxed: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Working Status'),
                  _chipGrid(
                    _statuses,
                    _status,
                    (v) => setState(() => _status = v),
                  ),
                ],
              ),
            ),
            FieldRow(
              icon: 'MapPin',
              boxed: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Location'),
                  Container(
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: const Color(0xFFC5C8CF)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 9),
                        const Lucide(
                          'MapPin',
                          size: 12,
                          color: Color(0xFF3A3F4B),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _location,
                              isExpanded: true,
                              isDense: true,
                              icon: const Padding(
                                padding: EdgeInsets.only(right: 10),
                                child: Lucide(
                                  'ChevronDown',
                                  size: 15,
                                  color: Color(0xFF3A3F4B),
                                ),
                              ),
                              style: inputStyle,
                              hint: Text(
                                'Enter your city / district',
                                style: inputStyle.copyWith(
                                  color: const Color(0xFF6B707C),
                                ),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(
                                    'Enter your city / district',
                                    style: inputStyle.copyWith(
                                      color: const Color(0xFF6B707C),
                                    ),
                                  ),
                                ),
                                for (final l in locations)
                                  DropdownMenuItem(value: l, child: Text(l)),
                              ],
                              onChanged: (v) =>
                                  setState(() => _location = v ?? ''),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FieldRow(
              icon: 'CalendarDays',
              boxed: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Availability'),
                  _chipGrid(
                    _avail,
                    _availability,
                    (v) => setState(() => _availability = v),
                  ),
                ],
              ),
            ),
            FieldRow(
              icon: 'IdCard',
              boxed: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Personal ID Card', bottom: 0),
                  Text(
                    'Upload a valid ID proof (Aadhaar / PAN / Voter ID / College ID, etc.)',
                    style: mqText(
                      size: vw(context, 2.2, 8, 11),
                      color: const Color(0xFF3A3F4B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      onTap: _pickFile,
                      child: CustomPaint(
                        painter: DashedRRectPainter(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Lucide(
                                'CloudUpload',
                                size: 26,
                                strokeWidth: 1.5,
                                color: MqColors.text,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _idProof != null
                                          ? 'ID Card Selected'
                                          : 'Upload ID Card',
                                      style: mqText(
                                        size: 11.5,
                                        weight: FontWeight.w700,
                                        color: MqColors.text,
                                      ),
                                    ),
                                    Text(
                                      _idProof != null
                                          ? _idProof!.name
                                          : 'PDF / JPG / PNG (Max 10 MB)',
                                      style: mqText(
                                        size: 9,
                                        color: const Color(0xFF3A3F4B),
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
                  ),
                ],
              ),
            ),
            FieldRow(
              icon: 'HandHeart',
              boxed: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Why do you want to volunteer with Maatram?'),
                  Container(
                    margin: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: const Color(0xFFCDD0D6)),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Row(
                        children: [
                          segBtn('type', 'Pencil', 'Type Your Response'),
                          segBtn('voice', 'Mic', 'Record a Voice Note'),
                        ],
                      ),
                    ),
                  ),
                  if (_mode == 'type')
                    Stack(
                      children: [
                        SizedBox(
                          height: 66,
                          child: TextField(
                            controller: _text,
                            maxLength: 300,
                            maxLines: null,
                            expands: true,
                            onChanged: (_) => setState(() {}),
                            style: inputStyle,
                            cursorColor: MqColors.ink,
                            decoration:
                                regInputDecoration(
                                  context,
                                  hint:
                                      'Share your interest, motivation, or how you want to contribute...',
                                ).copyWith(
                                  counterText: '',
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    10,
                                    8,
                                    10,
                                    18,
                                  ),
                                ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 5,
                          child: Text(
                            '${_text.text.length} / 300',
                            style: mqText(
                              size: 8.5,
                              color: const Color(0xFF555B68),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    _VoiceBox(
                      rec: _recorder.isRecording,
                      secs: _recorder.isRecording
                          ? _recorder.seconds
                          : _voiceSecs,
                      onToggle: _toggleRec,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormError(_error!),
              const SizedBox(height: 12),
            ],
            PrimaryButton(
              label: _busy ? 'Creating your account…' : 'Create Account',
              showArrow: !_busy,
              onPressed: _busy ? null : _submit,
            ),
          ],
        ),
      ],
    );
  }
}

class _VoiceBox extends StatefulWidget {
  const _VoiceBox({
    required this.rec,
    required this.secs,
    required this.onToggle,
  });
  final bool rec;
  final int secs;
  final VoidCallback onToggle;

  @override
  State<_VoiceBox> createState() => _VoiceBoxState();
}

class _VoiceBoxState extends State<_VoiceBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.rec;
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFFC5C8CF), width: 1.5),
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: rec ? 'Stop recording' : 'Start recording',
            child: GestureDetector(
              onTap: widget.onToggle,
              child: AnimatedBuilder(
                animation: _blink,
                builder: (context, child) {
                  final t = _blink.value;
                  final p = t < 0.5 ? t * 2 : (1 - t) * 2;
                  return Opacity(
                    opacity: rec ? 0.3 + 0.7 * Curves.ease.transform(p) : 1,
                    child: child,
                  );
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: rec ? MqColors.error : MqColors.yellow,
                  ),
                  child: Center(
                    child: rec
                        ? const Lucide(
                            'Square',
                            size: 20,
                            color: Colors.white,
                            fill: Colors.white,
                          )
                        : const Lucide('Mic', size: 24, color: MqColors.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rec
                    ? 'Recording...'
                    : widget.secs > 0
                    ? 'Voice note recorded'
                    : 'Tap to record',
                style: mqText(
                  size: 11,
                  weight: FontWeight.w700,
                  color: MqColors.text,
                ),
              ),
              Text(
                '${widget.secs ~/ 60}:${(widget.secs % 60).toString().padLeft(2, '0')} / 1:00',
                style: mqText(size: 13, color: const Color(0xFF3A3F4B)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

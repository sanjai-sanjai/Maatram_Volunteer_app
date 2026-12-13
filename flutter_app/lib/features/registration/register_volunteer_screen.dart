import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/responsive.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import 'reg_widgets.dart';

/// Port of `routes/register.volunteer.tsx`.
class RegisterVolunteerScreen extends StatefulWidget {
  const RegisterVolunteerScreen({super.key});

  @override
  State<RegisterVolunteerScreen> createState() =>
      _RegisterVolunteerScreenState();
}

class _RegisterVolunteerScreenState extends State<RegisterVolunteerScreen> {
  static const _defaultText =
      'Passionate about empowering underprivileged students through education and mentorship.';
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
  String _location = 'Chennai';
  String _availability = 'Weekdays';
  String _file = 'Aadhaar_Card_Proof.pdf';
  String _mode = 'type';
  final _text = TextEditingController(text: _defaultText);
  bool _rec = false;
  int _secs = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _toggleRec() {
    setState(() => _rec = !_rec);
    _timer?.cancel();
    if (_rec) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() => _secs++),
      );
    }
  }

  Future<void> _pickFile() async {
    try {
      final r = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      setState(() => _file = r?.name ?? '');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open files: $e')));
      }
    }
  }

  void _submit() {
    RegDraft.status = _status.isEmpty ? 'Student' : _status;
    RegDraft.location = _location.isEmpty ? 'Chennai' : _location;
    RegDraft.availability = _availability.isEmpty ? 'Weekdays' : _availability;
    RegDraft.file = _file.isEmpty ? 'Aadhaar_Card_Proof.pdf' : _file;
    RegDraft.response = _mode == 'type'
        ? (_text.text.trim().isEmpty ? _defaultText : _text.text.trim())
        : 'Voice note recorded (0:45)';
    navTo(context, '/register/submitted');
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
                                      _file.isNotEmpty
                                          ? 'ID Card Selected'
                                          : 'Upload ID Card',
                                      style: mqText(
                                        size: 11.5,
                                        weight: FontWeight.w700,
                                        color: MqColors.text,
                                      ),
                                    ),
                                    Text(
                                      _file.isNotEmpty
                                          ? _file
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
                    _VoiceBox(rec: _rec, secs: _secs, onToggle: _toggleRec),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(label: 'Create Account', onPressed: _submit),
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
                '0:${widget.secs.toString().padLeft(2, '0')} / 1:00',
                style: mqText(size: 13, color: const Color(0xFF3A3F4B)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

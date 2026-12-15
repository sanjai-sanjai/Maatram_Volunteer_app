import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/assets.dart';
import '../../core/backend/auth_store.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/mq.dart';
import '../account/account_ui.dart';
import 'reg_widgets.dart';
import '../../core/platform/local_media.dart';

/// Port of `routes/register.basic.tsx`.
class RegisterBasicScreen extends StatefulWidget {
  const RegisterBasicScreen({super.key});

  @override
  State<RegisterBasicScreen> createState() => _RegisterBasicScreenState();
}

class _RegisterBasicScreenState extends State<RegisterBasicScreen> {
  late final Map<String, TextEditingController> _c = {
    'name': TextEditingController(text: RegDraft.name ?? ''),
    'mobile': TextEditingController(text: RegDraft.mobile ?? ''),
    'email': TextEditingController(text: RegDraft.email ?? ''),
    'password': TextEditingController(),
    'confirm': TextEditingController(),
  };
  final Map<String, bool> _show = {'password': false, 'confirm': false};
  String? _photo = RegDraft.photoPath;
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final file = UploadFile(f.name, await f.readAsBytes());
      if (!mounted) return;
      setState(() {
        _error = file.problem;
        if (_error == null) {
          _photo = f.path;
          RegDraft.photo = file;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open photos: $e')));
      }
    }
  }

  void _submit() {
    final name = _c['name']!.text.trim();
    final mobile = _c['mobile']!.text.trim();
    final email = _c['email']!.text.trim();
    final password = _c['password']!.text;
    final error = name.isEmpty
        ? 'Enter your full name.'
        : mobile.length != 10
        ? 'Enter your 10-digit mobile number.'
        : !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? 'Enter a valid email address.'
        : password.length < 8
        ? 'Your password needs at least 8 characters.'
        : password != _c['confirm']!.text
        ? 'The two passwords do not match.'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    RegDraft.name = name;
    RegDraft.mobile = mobile;
    RegDraft.email = email;
    RegDraft.password = password;
    RegDraft.photoPath = _photo;
    navTo(context, '/register/volunteer');
  }

  Widget _field(
    String k,
    String label,
    String icon,
    String hint, {
    TextInputType? type,
  }) {
    final pw = k == 'password' || k == 'confirm';
    final visible = pw && _show[k]!;
    return FieldRow(
      icon: icon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(label, style: regLabelStyle(context)),
          ),
          SizedBox(
            height: 28,
            child: TextField(
              controller: _c[k],
              obscureText: pw && !visible,
              obscuringCharacter: '•',
              keyboardType: k == 'mobile' ? TextInputType.number : type,
              inputFormatters: k == 'mobile'
                  ? [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ]
                  : null,
              style: regInputStyle(context),
              cursorColor: MqColors.ink,
              decoration: regInputDecoration(
                context,
                hint: hint,
                suffix: pw
                    ? Semantics(
                        button: true,
                        label: 'Toggle password visibility',
                        child: GestureDetector(
                          onTap: () => setState(() => _show[k] = !visible),
                          child: Lucide(
                            visible ? 'EyeOff' : 'Eye',
                            size: 15,
                            color: const Color(0xFF3A3F4B),
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MqScreen(
      deco: Deco.tr,
      footer: Footer.building,
      children: [
        const RegHeader(step: 1, back: '/welcome'),
        RegCard(
          children: [
            const SecHead(
              title: 'Basic Details',
              sub: "Let's start with your personal information.",
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LayoutBuilder(
                builder: (context, c) {
                  final colW = c.maxWidth * 0.38;
                  final ring = colW * 0.74;
                  return Row(
                    children: [
                      SizedBox(
                        width: colW,
                        child: Center(
                          child: SizedBox(
                            width: ring,
                            height: ring,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: DashedCirclePainter(),
                                  ),
                                ),
                                Positioned.fill(
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: ClipOval(
                                      child: ColoredBox(
                                        color: const Color(0xFF9EA2AA),
                                        child: _photo != null
                                            ? Image(
                                                image: localImageProvider(
                                                  _photo!,
                                                ),
                                                fit: BoxFit.cover,
                                                semanticLabel:
                                                    'Profile preview',
                                              )
                                            : Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: Lucide(
                                                  'UserRound',
                                                  size: (ring - 12) * 0.7,
                                                  strokeWidth: 1.2,
                                                  color: const Color(
                                                    0xFF4A4E57,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: ring * 0.02,
                                  bottom: ring * 0.04,
                                  child: Semantics(
                                    button: true,
                                    label: 'Upload photo',
                                    child: GestureDetector(
                                      onTap: _pickPhoto,
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: MqColors.yellow,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2,
                                          ),
                                        ),
                                        child: const Center(
                                          child: Lucide(
                                            'Camera',
                                            size: 12,
                                            color: MqColors.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: -26,
                                  top: -6,
                                  width: 34,
                                  child: IgnorePointer(
                                    child: Image.asset(
                                      a(
                                        'decorations/yellow-emphasis-strokes.png',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Upload Profile Photo',
                              style: mqText(
                                size: 12,
                                weight: FontWeight.w700,
                                color: MqColors.text,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Add a clear photo of yourself',
                                style: mqText(size: 9.5, color: MqColors.navy),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Material(
                                color: const Color(0xFFFFF1C9),
                                borderRadius: BorderRadius.circular(999),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: _pickPhoto,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Lucide(
                                          'Upload',
                                          size: 13,
                                          color: MqColors.ink,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Choose Photo',
                                          style: mqText(
                                            size: 11,
                                            weight: FontWeight.w700,
                                            color: MqColors.ink,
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
                    ],
                  );
                },
              ),
            ),
            _field('name', 'Full Name', 'User', 'Enter your full name'),
            _field(
              'mobile',
              'Mobile Number',
              'Phone',
              'Enter your 10-digit mobile number',
              type: TextInputType.phone,
            ),
            _field(
              'email',
              'Email ID',
              'Mail',
              'Enter your email address',
              type: TextInputType.emailAddress,
            ),
            _field(
              'password',
              'Create Password',
              'Lock',
              'At least 8 characters',
            ),
            _field(
              'confirm',
              'Confirm Password',
              'Lock',
              'Re-enter your password',
            ),
            if (_error != null) FormError(_error!),
            const SizedBox(height: 18),
            PrimaryButton(label: 'Continue', onPressed: _submit),
          ],
        ),
      ],
    );
  }
}

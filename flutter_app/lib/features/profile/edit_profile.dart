import 'package:material_ui/material_ui.dart';

import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../shared/widgets/additional_shared.dart';
import '../account/account_ui.dart';
import '../onboarding/otp_screen.dart' show CodeBoxes;

/// Personal information. Everything comes from the Maatram records and is
/// read-only, except the phone number and the email address.
Future<void> showEditProfile(BuildContext context) => showMaModal<void>(
  context,
  title: 'Personal Information',
  builder: (_) => const EditProfile(),
);

class EditProfile extends StatefulWidget {
  const EditProfile({super.key});

  @override
  State<EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<EditProfile> {
  final Json _s = MockData.I.student;
  late final _phone = TextEditingController(
    text: '${_s['phone'] ?? ''}'.replaceFirst('+91', ''),
  );
  late final _email = TextEditingController(text: '${_s['email'] ?? ''}');
  final _code = TextEditingController();

  /// The address the code being entered was sent to, while changing the email.
  String? _sentTo;
  bool _busy = false;
  String? _error, _done;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _newEmail => _email.text.trim().toLowerCase();
  String get _oldEmail =>
      '${MockData.I.student['email'] ?? ''}'.trim().toLowerCase();

  Future<void> _save() async {
    if (!Live.on) {
      setState(
        () => _error = 'This is the demo. Log in with your Maatram ID to edit.',
      );
      return;
    }
    await _run(() async {
      final phone = _phone.text.replaceAll(RegExp(r'\D'), '');
      final saved = '${MockData.I.student['phone'] ?? ''}'.replaceAll(
        '+91',
        '',
      );
      final emailChanged = _newEmail != _oldEmail;
      if (phone == saved && !emailChanged) {
        setState(() => _done = 'Nothing to change.');
        return;
      }
      if (emailChanged &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_newEmail)) {
        throw const FormatException('Enter a valid email address.');
      }
      if (phone != saved) await AuthStore.I.updatePhone(_phone.text);
      if (emailChanged) await AuthStore.I.startEmailChange(_newEmail);
      if (!mounted) return;
      setState(() {
        if (emailChanged) {
          _code.clear();
          _sentTo = _newEmail;
        } else {
          _done = 'Saved.';
        }
      });
    });
  }

  Future<void> _confirm() => _run(() async {
    final complete = await AuthStore.I.confirmEmailChange(
      newEmail: _newEmail,
      sentTo: _sentTo!,
      code: _code.text,
    );
    if (!mounted) return;
    setState(() {
      _code.clear();
      if (complete) {
        _sentTo = null;
        _done = 'Your email is updated.';
      } else {
        // The project also asks the current address to agree.
        _sentTo = _sentTo == _oldEmail ? _newEmail : _oldEmail;
      }
    });
  });

  TextStyle _t(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = MqColors.ink,
    double? height,
  }) => mqText(size: size, weight: weight, color: color, height: height);

  Widget _locked(String icon, String label, Object? value) {
    final text = '${value ?? ''}'.trim();
    return Semantics(
      label: '$label: ${text.isEmpty ? 'not recorded' : text}, read only',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: MqColors.borderSoft)),
        ),
        child: Row(
          children: [
            Lucide(icon, size: 17, color: MqColors.gold),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: _t(10, color: MqColors.muted)),
                  const SizedBox(height: 1),
                  Text(
                    text.isEmpty ? 'Not recorded' : text,
                    style: _t(
                      12.5,
                      weight: FontWeight.w600,
                      color: text.isEmpty ? MqColors.subtle : MqColors.ink,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Lucide('Lock', size: 13, color: MqColors.subtle),
          ],
        ),
      ),
    );
  }

  Widget _editable(
    String icon,
    String label,
    TextEditingController c,
    TextInputType type,
    String hint, {
    String? prefix,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Lucide(icon, size: 14, color: MqColors.gold),
            const SizedBox(width: 6),
            Text(label, style: _t(11, weight: FontWeight.w700)),
            const SizedBox(width: 6),
            const Lucide('Pencil', size: 11, color: MqColors.muted),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: c,
          keyboardType: type,
          enabled: !_busy && _sentTo == null,
          autocorrect: false,
          style: _t(13),
          cursorColor: MqColors.ink,
          decoration: InputDecoration(
            isDense: true,
            prefixText: prefix,
            hintText: hint,
            hintStyle: _t(12, color: MqColors.subtle),
            filled: true,
            fillColor: MqColors.surfaceWarm,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: MqColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: MqColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: MqColors.gold, width: 1.5),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final sentTo = _sentTo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Personal Information',
          style: _t(20, weight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 5),
        Text(
          'Only your phone number and email can be changed. For anything else, contact the Maatram team.',
          style: _t(11, color: MqColors.muted, height: 1.45),
        ),
        _editable(
          'Phone',
          'Phone Number',
          _phone,
          TextInputType.phone,
          '10-digit mobile number',
          prefix: '+91 ',
        ),
        _editable(
          'Mail',
          'Email ID',
          _email,
          TextInputType.emailAddress,
          'you@example.com',
        ),
        if (sentTo != null) ...[
          const SizedBox(height: 16),
          Text(
            'Enter the code we sent to $sentTo',
            style: _t(12, weight: FontWeight.w700, height: 1.4),
          ),
          const SizedBox(height: 10),
          CodeBoxes(
            key: ValueKey(sentTo),
            controller: _code,
            enabled: !_busy,
            onChanged: () => setState(() => _error = null),
            onSubmitted: _code.text.length >= 6 ? _confirm : null,
          ),
        ],
        if (_error != null) FormError(_error!),
        if (_done != null) MaFeedback(_done!),
        const SizedBox(height: 14),
        MaPrimary(
          minHeight: 44,
          onTap: _busy || (sentTo != null && _code.text.length < 6)
              ? null
              : sentTo == null
              ? _save
              : _confirm,
          child: Text(
            _busy
                ? 'Please wait…'
                : sentTo == null
                ? 'Save Changes'
                : 'Confirm Email',
          ),
        ),
        if (sentTo != null)
          TextLink(
            'Keep my current email',
            onTap: _busy
                ? null
                : () => setState(() {
                    _sentTo = null;
                    _error = null;
                    _email.text = _oldEmail;
                  }),
          ),
        const SizedBox(height: 14),
        Text('Maatram Records', style: _t(13, weight: FontWeight.w800)),
        _locked('User', 'Name', s['name']),
        _locked('QrCode', 'Maatram ID', s['maatramId']),
        _locked('Users', 'Category', s['category']),
        _locked('GraduationCap', 'College', s['college']),
        _locked('BookOpen', 'Department', s['department']),
        _locked('CalendarDays', 'Year', s['year']),
        _locked('MapPin', 'Location', s['nativeLocation']),
        if (s['activities'] case final List<dynamic> a when a.isNotEmpty)
          _locked('HandHeart', 'Activities', a.join(', ')),
        if ('${s['recognition'] ?? ''}'.isNotEmpty)
          _locked('Award', 'Recognition', s['recognition']),
      ],
    );
  }
}

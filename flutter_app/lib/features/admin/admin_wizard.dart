import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/backend/auth_store.dart' show accountError;
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart';
import '../../core/routing/nav.dart';
import '../../core/state/admin_state.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import '../../core/services/event_details.dart';
import '../../shared/media/geotag_proof_flow.dart' show fetchDeviceLocation;
import 'admin_ui.dart';

/// Ports of the Create Opportunity wizard:
/// `admin.opportunities.new.index.tsx`, `.guide.tsx`, `.review.tsx`.

const _voiceSample =
    'we plant palm seeds in school campus with students, water and protect saplings, make area green';

String _tagIcon(String t) => t == 'Environment'
    ? 'Leaf'
    : t == 'Sustainability'
    ? 'Sprout'
    : 'Users';

/// A text field bound to a draft value that may also change from outside
/// (AI generation, modal edits). Keeps the caret when the user types.
class AdBoundField extends StatefulWidget {
  const AdBoundField({
    super.key,
    required this.value,
    required this.onChanged,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.hint,
    this.keyboardType,
    this.style,
    this.decoration,
    this.onEditingComplete,
    this.semanticLabel,
    this.inputFormatters,
    this.focusNode,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final String? hint;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final InputDecoration? decoration;
  final VoidCallback? onEditingComplete;
  final String? semanticLabel;
  final List<TextInputFormatter>? inputFormatters;
  final FocusNode? focusNode;

  @override
  State<AdBoundField> createState() => _AdBoundFieldState();
}

class _AdBoundFieldState extends State<AdBoundField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant AdBoundField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _c.text) {
      _c.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticLabel,
    textField: true,
    child: TextField(
      controller: _c,
      focusNode: widget.focusNode,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      style: widget.style ?? adText(15),
      onChanged: widget.onChanged,
      onEditingComplete: widget.onEditingComplete,
      decoration: (widget.decoration ?? adInputDecoration(hint: widget.hint))
          .copyWith(counterText: ''),
    ),
  );
}

InputDecoration adInputDecoration({String? hint, Widget? suffix}) =>
    InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: adText(15, color: Ad.muted),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      suffixIcon: suffix,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Ad.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Ad.yellowDeep),
      ),
    );

const InputDecoration _bare = InputDecoration(
  isDense: true,
  border: InputBorder.none,
  contentPadding: EdgeInsets.symmetric(vertical: 8),
);

Widget _required(String label, {double size = 15}) => Text.rich(
  TextSpan(
    children: [
      TextSpan(text: '$label '),
      const TextSpan(
        text: '*',
        style: TextStyle(color: Ad.danger),
      ),
    ],
  ),
  style: adText(size, weight: FontWeight.w600),
);

Widget _error(String? e) => e == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          e,
          style: adText(13, weight: FontWeight.w500, color: Ad.danger),
        ),
      );

/// `.ad-sticky-actions`
Widget _actions(List<Widget> buttons, BuildContext context) {
  if (buttons.length == 1) return buttons.first;
  final narrow = MediaQuery.sizeOf(context).width <= 380;
  if (narrow) {
    return Column(
      children: [buttons[0], const SizedBox(height: 10), buttons[1]],
    );
  }
  return Row(
    children: [
      Expanded(flex: 10, child: buttons[0]),
      const SizedBox(width: 10),
      Expanded(flex: 13, child: buttons[1]),
    ],
  );
}

// ===================================================================== step 1

class EventDetailsScreen extends StatefulWidget {
  const EventDetailsScreen({super.key, this.focus});

  /// React navigated with `hash: "description"`; passed as `?focus=`.
  final String? focus;

  @override
  State<EventDetailsScreen> createState() => _EventDetailsScreenState();
}

class _EventDetailsScreenState extends State<EventDetailsScreen> {
  FieldErrors _errors = {};
  bool _listening = false;
  bool _generating = false;
  bool _pickingCity = false;
  String _locNote = '';
  Timer? _timer;
  final Map<String, GlobalKey> _keys = {
    for (final k in [
      'type',
      'name',
      'when',
      'location',
      'volunteers',
      'description',
      'image',
    ])
      k: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Live.on) _a.loadVolunteerCities();
      if (widget.focus != null) _scrollTo(widget.focus!);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  AdminState get _a => context.read<AdminState>();

  void _scrollTo(String field) {
    final ctx = _keys[field]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: const Duration(milliseconds: 350),
      );
    }
  }

  void _generate(String raw) {
    setState(() => _generating = true);
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final d = _a.draft;
      final out = simulateAiDescription(
        raw,
        type: d.type,
        name: d.name,
        location: d.location,
      );
      _a.update(
        (d) => d
          ..description = out.description
          ..tags = out.tags,
      );
      setState(() => _generating = false);
    });
  }

  void _applyLocation(String address) {
    _pickingCity = false;
    _a.setLocation(address);
  }

  Future<void> _useMyLocation() async {
    setState(() => _locNote = 'Finding your location…');
    final l = await fetchDeviceLocation();
    if (!mounted) return;
    if (l == null) {
      setState(
        () => _locNote =
            'Your location is not available. Allow location access, or type it.',
      );
      return;
    }
    _applyLocation(l.address);
    setState(() => _locNote = 'Location set from your device.');
  }

  /// Same simulated dictation as React (`speak`): fills a sample after 2.2 s.
  void _speak() {
    if (_listening) return;
    setState(() => _listening = true);
    _timer = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      setState(() => _listening = false);
      _a.update((d) => d.rawDescription = _voiceSample);
      _generate(_voiceSample);
    });
  }

  Future<void> _pickImage() async {
    final XFile? f;
    try {
      f = await ImagePicker().pickImage(source: ImageSource.gallery);
    } on PlatformException catch (e) {
      setState(
        () => _errors = {
          ..._errors,
          'image': 'Could not open the gallery: ${e.message ?? e.code}',
        },
      );
      return;
    }
    if (f == null) return;
    final name = f.name.toLowerCase();
    final mime = f.mimeType ?? '';
    final isImg =
        RegExp(r'image/(jpeg|png)').hasMatch(mime) ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png');
    if (!isImg) {
      setState(
        () => _errors = {
          ..._errors,
          'image': 'Only JPG or PNG images are allowed.',
        },
      );
      return;
    }
    if (await f.length() > 5 * 1024 * 1024) {
      setState(
        () => _errors = {..._errors, 'image': 'Image must be 5 MB or smaller.'},
      );
      return;
    }
    _a.update((d) => d.image = f!.path);
    setState(() => _errors = Map.of(_errors)..remove('image'));
  }

  void _next() {
    final e = validateDetails(_a.draft, requireTargetCity: Live.on);
    setState(() => _errors = e);
    if (e.isNotEmpty) {
      _scrollTo(e.keys.first);
      return;
    }
    navTo(context, '/admin/opportunities/new/guide');
  }

  Widget _field({
    required String fieldKey,
    required String icon,
    required String label,
    required Widget child,
    String? hint,
  }) => Row(
    key: _keys[fieldKey],
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AdIconTile(child: Lucide(icon, size: 22, color: Ad.ink)),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _required(label),
            const SizedBox(height: 6),
            child,
            if (_errors[fieldKey] != null)
              _error(_errors[fieldKey])
            else if (hint != null && hint.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(hint, style: adText(13, color: Ad.muted)),
              ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final d = admin.draft;
    const sliderMin = 5;
    final sliderMax =
        (200 > ((d.volunteers == 0 ? 50 : d.volunteers) / 50).ceil() * 50)
        ? 200
        : ((d.volunteers == 0 ? 50 : d.volunteers) / 50).ceil() * 50;
    final current = (d.volunteers == 0 ? sliderMin : d.volunteers).clamp(
      sliderMin,
      sliderMax,
    );
    final ticks = sliderMax <= 200
        ? const [5, 25, 50, 75, 100, 150, 200]
        : [5, 50, 100, 200, (sliderMax / 2).round(), sliderMax];

    return AdminFrame(
      children: [
        const WizardHeader(step: 1),
        AdCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHead(
                icon: Lucide('CalendarDays', size: 26, color: Ad.ink),
                title: 'Event Details',
                sub: 'Basic information about the volunteering opportunity.',
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Ad.border),
              const SizedBox(height: 16),
              _field(
                fieldKey: 'type',
                icon: 'Tag',
                label: 'Event Type',
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Ad.border),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: d.type,
                      style: adText(15),
                      icon: const Lucide(
                        'ChevronDown',
                        size: 18,
                        color: Ad.ink,
                      ),
                      items: [
                        for (final t
                            in (MockData.I.admin['eventTypes'] as List)
                                .cast<String>())
                          DropdownMenuItem(value: t, child: Text(t)),
                      ],
                      onChanged: (v) =>
                          admin.update((d) => d.type = v ?? d.type),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _field(
                fieldKey: 'name',
                icon: 'Pencil',
                label: 'Event Name',
                child: AdBoundField(
                  value: d.name,
                  maxLength: 60,
                  hint: 'e.g. Palm Seeds Plantation',
                  onChanged: (v) => admin.update((d) => d.name = v),
                ),
              ),
              const SizedBox(height: 16),
              _field(
                fieldKey: 'when',
                icon: 'CalendarDays',
                label: 'Date & Time',
                child: EventWhenPicker(
                  date: d.date,
                  time: d.time,
                  onChanged: (date, time) => admin.update(
                    (d) => d
                      ..date = date
                      ..time = time,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _field(
                fieldKey: 'location',
                icon: 'MapPin',
                label: 'Location',
                hint: _locNote,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AdBoundField(
                      value: d.location,
                      onChanged: _applyLocation,
                      decoration: adInputDecoration(
                        hint: 'City, State',
                        suffix: IconButton(
                          tooltip: 'Use current location',
                          icon: const Lucide(
                            'LocateFixed',
                            size: 20,
                            color: Ad.ink,
                          ),
                          onPressed: _useMyLocation,
                        ),
                      ),
                    ),
                    if (Live.on && d.location.trim().isNotEmpty)
                      _TargetingCityPicker(
                        admin: admin,
                        draft: d,
                        editing: _pickingCity,
                        onEdit: (v) => setState(() => _pickingCity = v),
                        onSelected: (city) {
                          setState(() => _pickingCity = false);
                          admin.update((draft) => draft.targetCity = city);
                          if (_errors.containsKey('location')) {
                            setState(
                              () => _errors = Map.of(_errors)..remove('location'),
                            );
                          }
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // volunteers
              Row(
                key: _keys['volunteers'],
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AdIconTile(
                    child: Lucide('Users', size: 22, color: Ad.ink),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Row(
                            children: [
                              Expanded(
                                child: _required('Number of Volunteers Needed'),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 84,
                                child: Focus(
                                  onFocusChange: (f) {
                                    if (!f && admin.draft.volunteers < 1) {
                                      admin.update((d) => d.volunteers = 5);
                                    }
                                  },
                                  child: AdBoundField(
                                    semanticLabel:
                                        'Number of Volunteers Needed',
                                    value: d.volunteers == 0
                                        ? ''
                                        : '${d.volunteers}',
                                    hint: 'e.g. 50',
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    style: adText(15, weight: FontWeight.w700),
                                    decoration:
                                        adInputDecoration(
                                          hint: 'e.g. 50',
                                        ).copyWith(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 14,
                                              ),
                                        ),
                                    onChanged: (raw) => admin.update(
                                      (d) => d.volunteers = raw.isEmpty
                                          ? 0
                                          : (int.tryParse(raw) ?? d.volunteers),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        _VolunteerSlider(
                          value: current,
                          min: sliderMin,
                          max: sliderMax,
                          display: d.volunteers,
                          onChanged: (v) =>
                              admin.update((d) => d.volunteers = v),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final t in ticks)
                              InkWell(
                                onTap: () =>
                                    admin.update((d) => d.volunteers = t),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Text(
                                    '$t',
                                    style: adText(11, color: Ad.muted),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _description(admin, d),
              const SizedBox(height: 16),
              _field(
                fieldKey: 'image',
                icon: 'Image',
                label: 'Event Image',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 10,
                      child: d.image != null && d.image!.isNotEmpty
                          ? Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: adImage(
                                    d.image!,
                                    width: double.infinity,
                                    height: 120,
                                    semanticLabel: 'Event preview',
                                  ),
                                ),
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: AdRoundBtn(
                                    icon: 'X',
                                    label: 'Remove image',
                                    size: 30,
                                    iconSize: 18,
                                    onTap: () =>
                                        admin.update((d) => d.image = null),
                                  ),
                                ),
                              ],
                            )
                          : Container(
                              height: 120,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF6F7F9),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Lucide(
                                    'Image',
                                    size: 20,
                                    color: Ad.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'No image',
                                    style: adText(13, color: Ad.muted),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 13,
                      child: Material(
                        color: Ad.cream,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _pickImage,
                          child: CustomPaint(
                            foregroundPainter: _DashedRRect(
                              color: const Color(0xFFEBCB6A),
                              radius: 14,
                              width: 1.5,
                            ),
                            child: SizedBox(
                              height: 120,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Lucide(
                                    'CloudUpload',
                                    size: 26,
                                    color: Ad.ink,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Upload Event Image',
                                    textAlign: TextAlign.center,
                                    style: adText(14, weight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'JPG, PNG (Max 5 MB)',
                                    style: adText(12, color: Ad.muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AdButton(
          label: 'Next: Event Guide',
          trailingIcon: 'ArrowRight',
          onTap: _next,
          minHeight: 54,
          fontSize: 15,
        ),
      ],
    );
  }

  Widget _description(AdminState admin, EventDraft d) {
    return Column(
      key: _keys['description'],
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const AdIconTile(
                  child: Lucide('FileText', size: 22, color: Ad.ink),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width - 140,
                    minWidth: 180,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        const TextSpan(
                          children: [
                            TextSpan(text: 'Event Description '),
                            TextSpan(
                              text: '*',
                              style: TextStyle(color: Ad.danger),
                            ),
                          ],
                        ),
                        style: adText(15, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Describe your event in your own words — even in broken English. Our AI will convert it into a clear and structured description.',
                        style: adText(13, color: Ad.navy),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Ad.yellowSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Lucide('Sparkles', size: 16, color: Ad.ink),
                  const SizedBox(width: 4),
                  Text(
                    'AI Assisted',
                    style: adText(12, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        // The sample dictation is only for the demo; phones have a mic key on
        // the keyboard.
        if (!Live.on) const SizedBox(height: 12),
        if (!Live.on)
          Semantics(
            button: true,
            label: 'Tap to speak',
            child: GestureDetector(
              onTap: _speak,
              child: CustomPaint(
                foregroundPainter: _DashedRRect(
                  color: const Color(0xFFEBCB6A),
                  radius: 18,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                  decoration: BoxDecoration(
                    color: Ad.cream,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: _Wave(active: _listening)),
                          const SizedBox(width: 8),
                          _MicButton(listening: _listening),
                          const SizedBox(width: 8),
                          Expanded(child: _Wave(active: _listening)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _listening ? 'Listening… speak now' : 'Tap to speak',
                        style: adText(14, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(child: Divider(color: Ad.border)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('or', style: adText(13, color: Ad.muted)),
            ),
            const Expanded(child: Divider(color: Ad.border)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: Ad.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Lucide('Pencil', size: 18, color: Ad.ink),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AdBoundField(
                      semanticLabel: 'Raw event description',
                      value: d.rawDescription,
                      maxLength: 500,
                      maxLines: null,
                      minLines: 3,
                      style: adText(14, height: 1.5),
                      decoration: _bare.copyWith(
                        hintText: 'Type or paste your description here…',
                        hintStyle: adText(14, color: Ad.muted),
                      ),
                      onChanged: (v) =>
                          admin.update((d) => d.rawDescription = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Opacity(
                    opacity: d.rawDescription.trim().isEmpty || _generating
                        ? 0.5
                        : 1,
                    child: Material(
                      color: Ad.yellowSoft,
                      shape: const StadiumBorder(
                        side: BorderSide(color: Ad.yellow),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: d.rawDescription.trim().isEmpty || _generating
                            ? null
                            : () => _generate(d.rawDescription),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Lucide('Sparkles', size: 14, color: Ad.ink),
                              const SizedBox(width: 4),
                              Text(
                                'Generate with AI',
                                style: adText(13, weight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${d.rawDescription.length} / 500',
                    style: adText(12, color: Ad.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Lucide('Sparkles', size: 22, color: Ad.yellowDeep),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'AI Generated Description',
                style: adText(15, weight: FontWeight.w700),
              ),
            ),
            _generating
                ? const AdChip('Generating…', tone: ChipTone.green)
                : const AdChip(
                    'Generated',
                    tone: ChipTone.green,
                    icon: 'CircleCheck',
                  ),
          ],
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: _generating ? 0.5 : 1,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5FDF6),
              border: Border.all(color: const Color(0xFFBFE9C4)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdBoundField(
                  semanticLabel: 'Generated description (editable)',
                  value: d.description,
                  maxLength: 500,
                  maxLines: null,
                  minLines: 4,
                  style: adText(14, height: 1.5),
                  decoration: _bare,
                  onChanged: (v) => admin.update((d) => d.description = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in d.tags)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFFBFE9C4)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Lucide(_tagIcon(t), size: 14, color: Ad.greenDark),
                            const SizedBox(width: 4),
                            Text(
                              t,
                              style: adText(
                                12,
                                weight: FontWeight.w600,
                                color: Ad.greenDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _error(_errors['description']),
      ],
    );
  }
}

class _MicButton extends StatefulWidget {
  const _MicButton({required this.listening});
  final bool listening;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(covariant _MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.listening ? _c.repeat(reverse: true) : _c.reset();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        color: Ad.yellow,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Ad.yellowSoft, spreadRadius: 8 + 4 * _c.value),
        ],
      ),
      child: const Center(child: Lucide('Mic', size: 28, color: Ad.ink)),
    ),
  );
}

class _Wave extends StatefulWidget {
  const _Wave({required this.active});
  final bool active;

  @override
  State<_Wave> createState() => _WaveState();
}

class _WaveState extends State<_Wave> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didUpdateWidget(covariant _Wave oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.active ? _c.repeat(reverse: true) : _c.reset();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 30,
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 8; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Container(
              width: 3,
              height:
                  30 *
                  (i % 3 == 2
                      ? 0.7
                      : i % 3 == 0
                      ? 0.45
                      : 0.3) *
                  (widget.active
                      ? (0.6 + 0.7 * (i.isEven ? _c.value : 1 - _c.value))
                      : 1),
              decoration: BoxDecoration(
                color: Ad.yellowDeep,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _VolunteerSlider extends StatelessWidget {
  const _VolunteerSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
  });
  final int value, min, max, display;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final pos = ((value - min) / (max - min)).clamp(0.0, 1.0);
      final usable = c.maxWidth - 8;
      return SizedBox(
        height: 52,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 4 + usable * pos + 10 - pos * 100 * 0.2 - 20,
              top: 0,
              child: SizedBox(
                width: 40,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Ad.yellow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$display',
                      style: adText(13, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 24,
              child: Semantics(
                label: 'Volunteers needed',
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 8,
                    activeTrackColor: Ad.yellow,
                    inactiveTrackColor: const Color(0xFFEDEEF2),
                    thumbColor: Colors.white,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 11,
                      elevation: 2,
                    ),
                    trackShape: const RoundedRectSliderTrackShape(),
                  ),
                  child: Slider(
                    value: value.toDouble(),
                    min: min.toDouble(),
                    max: max.toDouble(),
                    divisions: max - min,
                    onChanged: (v) => onChanged(v.round()),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({required this.color, required this.radius, this.width = 1});
  final Color color;
  final double radius, width;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRect old) => old.color != color;
}

// ===================================================================== step 2

class EventGuideScreen extends StatefulWidget {
  const EventGuideScreen({super.key});

  @override
  State<EventGuideScreen> createState() => _EventGuideScreenState();
}

class _EventGuideScreenState extends State<EventGuideScreen> {
  FieldErrors _errors = {};

  void _next() {
    final e = validateGuide(context.read<AdminState>().draft);
    setState(() => _errors = e);
    if (e.isNotEmpty) return;
    navTo(context, '/admin/opportunities/new/review');
  }

  Widget _gfield(String icon, String label, Widget child, String? error) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Ad.yellowSoft,
          shape: BoxShape.circle,
        ),
        child: Center(child: Lucide(icon, size: 21, color: Ad.ink)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _required(label),
            const SizedBox(height: 6),
            child,
            _error(error),
          ],
        ),
      ),
    ],
  );

  Widget _area(
    String icon,
    String label,
    String value,
    ValueChanged<String> onChanged,
    String? error,
  ) => _gfield(
    icon,
    label,
    Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Ad.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdBoundField(
            semanticLabel: label,
            value: value,
            maxLength: 200,
            maxLines: null,
            minLines: 3,
            style: adText(14, height: 1.5),
            decoration: _bare.copyWith(contentPadding: EdgeInsets.zero),
            onChanged: onChanged,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${value.length} / 200',
              style: adText(12, color: Ad.muted),
            ),
          ),
        ],
      ),
    ),
    error,
  );

  Widget _contactRow(
    String icon,
    String label,
    String value,
    ValueChanged<String> onChanged, {
    bool strong = false,
    TextInputType? type,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      border: Border.all(color: Ad.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Lucide(icon, size: 18, color: Ad.ink),
        const SizedBox(width: 8),
        Expanded(
          child: AdBoundField(
            semanticLabel: label,
            value: value,
            keyboardType: type,
            style: adText(
              14,
              weight: strong ? FontWeight.w700 : FontWeight.w400,
              color: strong ? Ad.ink : Ad.navy,
            ),
            decoration: _bare,
            onChanged: onChanged,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final d = admin.draft;
    final narrow = MediaQuery.sizeOf(context).width <= 420;
    final phone = _contactRow(
      'Phone',
      'Phone',
      d.phone,
      (v) => admin.update((d) => d.phone = v),
      type: TextInputType.phone,
    );
    final email = _contactRow(
      'Mail',
      'Email',
      d.email,
      (v) => admin.update((d) => d.email = v),
      type: TextInputType.emailAddress,
    );
    return AdminFrame(
      children: [
        WizardHeader(step: 2, onStep: (to) => navReplace(context, to)),
        AdCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHead(
                icon: const Lucide('BookOpen', size: 26, color: Ad.ink),
                title: 'Event Guide',
                sub:
                    'Provide complete details so volunteers are well prepared.',
                art: ExcludeSemantics(
                  child: Image.asset(
                    'assets/src/admin/clipboard.png',
                    width: 76,
                    height: 76,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Ad.border),
              const SizedBox(height: 16),
              _area(
                'Target',
                'Purpose of the Event',
                d.purpose,
                (v) => admin.update((d) => d.purpose = v),
                _errors['purpose'],
              ),
              const SizedBox(height: 16),
              _area(
                'UsersRound',
                'Volunteer Responsibilities',
                d.responsibilities,
                (v) => admin.update((d) => d.responsibilities = v),
                _errors['responsibilities'],
              ),
              const SizedBox(height: 16),
              _area(
                'ClipboardList',
                'Preparation Requirements',
                d.preparation,
                (v) => admin.update((d) => d.preparation = v),
                _errors['preparation'],
              ),
              const SizedBox(height: 16),
              _gfield(
                'Phone',
                'Contact Details',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Ad.border),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Lucide('UserRound', size: 18, color: Ad.ink),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AdBoundField(
                              semanticLabel: 'Coordinator name',
                              value: d.contactName,
                              style: adText(14, weight: FontWeight.w700),
                              decoration: _bare,
                              onChanged: (v) =>
                                  admin.update((d) => d.contactName = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AdBoundField(
                              semanticLabel: 'Role',
                              value: d.contactRole,
                              style: adText(14, color: Ad.navy),
                              decoration: _bare,
                              onChanged: (v) =>
                                  admin.update((d) => d.contactRole = v),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (narrow) ...[
                      phone,
                      const SizedBox(height: 8),
                      email,
                    ] else
                      Row(
                        children: [
                          Expanded(child: phone),
                          const SizedBox(width: 8),
                          Expanded(child: email),
                        ],
                      ),
                  ],
                ),
                _errors['contact'],
              ),
            ],
          ),
        ),
        _actions([
          AdButton(
            label: 'Back: Event Details',
            icon: 'ArrowLeft',
            primary: false,
            minHeight: 54,
            fontSize: 15,
            onTap: () => navReplace(context, '/admin/opportunities/new'),
          ),
          AdButton(
            label: 'Next: Review & Publish',
            trailingIcon: 'ArrowRight',
            minHeight: 54,
            fontSize: 15,
            onTap: _next,
          ),
        ], context),
      ],
    );
  }
}

// ===================================================================== step 3

String _firstLine(String t) => t
    .split('\n')
    .map(
      (l) =>
          l.replaceFirst(RegExp(r'^•\s*'), '').replaceFirst(RegExp(r'\.$'), ''),
    )
    .join(', ');

class ReviewPublishScreen extends StatefulWidget {
  const ReviewPublishScreen({super.key});

  @override
  State<ReviewPublishScreen> createState() => _ReviewPublishScreenState();
}

class _ReviewPublishScreenState extends State<ReviewPublishScreen> {
  String _community =
      'A dedicated group for communication, updates, attendance, proofs and coordination of this event.';
  String _problem = '';

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (Live.on) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? context.read<AdminState>().loadVolunteerCities() : null,
      );
    }
  }

  Future<void> _publish() async {
    if (_busy) return;
    final admin = context.read<AdminState>();
    final missing = {
      ...validateDetails(admin.draft, requireTargetCity: Live.on),
      ...validateGuide(admin.draft),
    };
    if (missing.isNotEmpty) {
      setState(() => _problem = missing.values.first);
      return;
    }
    setState(() {
      _busy = true;
      _problem = '';
    });
    try {
      await admin.publish();
    } catch (e) {
      if (mounted) setState(() => _problem = accountError(e));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) navReplace(context, '/admin/opportunities/published');
  }

  Future<void> _edit(String which) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: rgba(16, 17, 22, 0.4),
      builder: (ctx) => _EditSheet(
        which: which,
        community: _community,
        onCommunity: (v) => setState(() => _community = v),
      ),
    );
  }

  Widget _rsec(
    String icon,
    String title,
    VoidCallback onEdit,
    List<Widget> body,
  ) => AdCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Ad.yellowSoft,
                shape: BoxShape.circle,
              ),
              child: Center(child: Lucide(icon, size: 21, color: Ad.ink)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, style: adText(17, weight: FontWeight.w700)),
            ),
            EditBtn(onTap: onEdit),
          ],
        ),
        const SizedBox(height: 10),
        ...body,
      ],
    ),
  );

  Widget _guideCell(String icon, String title, String text) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFDF8),
      border: Border.all(color: Ad.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Lucide(icon, size: 18, color: Ad.yellowDeep),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: adText(13, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(text, style: adText(13, color: Ad.navy, height: 1.4)),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = context.watch<AdminState>().draft;
    final city = d.location.split(',').first;
    final sched = d.schedule.isNotEmpty
        ? '${d.schedule.first.time.replaceFirst(RegExp('^0'), '')} – ${d.schedule.last.time.replaceFirst(RegExp('^0'), '')}'
        : d.time;
    final schedLabels = d.schedule.isNotEmpty
        ? d.schedule.take(3).map((s) => s.label.split(' ').first).join(', ')
        : d.date;
    return AdminFrame(
      children: [
        WizardHeader(step: 3, onStep: (to) => navReplace(context, to)),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: SectionHead(
            icon: Lucide('SquareCheckBig', size: 26, color: Ad.ink),
            title: 'Review & Publish',
            sub:
                'Please review all the details before publishing the opportunity.',
          ),
        ),
        EventSummaryCard(
          name: d.name,
          category: d.type,
          fullLocation: d.location,
          date: d.date,
          time: d.time,
          needed: d.volunteers,
          image: d.image ?? '',
          onEdit: () => _edit('summary'),
        ),
        if (Live.on && d.targetCity.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                AdChip(
                  'Targeting city: ${d.targetCity}',
                  tone: ChipTone.green,
                  icon: 'MapPin',
                ),
              ],
            ),
          ),
        _rsec(
          'FileText',
          'Event Description',
          () =>
              navReplace(context, '/admin/opportunities/new?focus=description'),
          [Text(d.description, style: adText(14, height: 1.55))],
        ),
        _rsec(
          'BookOpen',
          'Event Guide',
          () => navReplace(context, '/admin/opportunities/new/guide'),
          [
            LayoutBuilder(
              builder: (context, c) {
                final half = (c.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: half,
                      child: _guideCell('Target', 'Purpose', d.purpose),
                    ),
                    SizedBox(
                      width: half,
                      child: _guideCell(
                        'UsersRound',
                        'Responsibilities',
                        _firstLine(d.responsibilities),
                      ),
                    ),
                    SizedBox(
                      width: half,
                      child: _guideCell(
                        'ClipboardList',
                        'Preparation Requirements',
                        _firstLine(d.preparation),
                      ),
                    ),
                    SizedBox(
                      width: half,
                      child: _guideCell(
                        'CalendarDays',
                        'Schedule',
                        '$sched\n($schedLabels)',
                      ),
                    ),
                    SizedBox(
                      width: c.maxWidth,
                      child: _guideCell(
                        'Phone',
                        'Contact Details',
                        '${d.contactName} (${d.contactRole})  |  ${d.phone}  |  ${d.email}',
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        _rsec('UsersRound', 'Community', () => _edit('community'), [
          Text('${d.name} – $city', style: adText(15, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(_community, style: adText(14, color: Ad.navy, height: 1.55)),
        ]),
        if (_problem.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0F0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _problem,
                style: adText(13, weight: FontWeight.w500, color: Ad.danger),
              ),
            ),
          ),
        _actions([
          AdButton(
            label: 'Edit Details',
            icon: 'Pencil',
            primary: false,
            minHeight: 54,
            fontSize: 15,
            onTap: () => navReplace(context, '/admin/opportunities/new'),
          ),
          AdButton(
            label: _busy ? 'Publishing…' : 'Publish Opportunity',
            icon: 'Megaphone',
            minHeight: 54,
            fontSize: 15,
            onTap: _busy ? null : _publish,
          ),
        ], context),
      ],
    );
  }
}

/// Date, start and end time, kept as the text the event cards show
/// ("Nov 02, 2026" and "9:00 AM – 12:00 PM").
class EventWhenPicker extends StatelessWidget {
  const EventWhenPicker({
    super.key,
    required this.date,
    required this.time,
    required this.onChanged,
  });
  final String date, time;
  final void Function(String date, String time) onChanged;

  @override
  Widget build(BuildContext context) {
    final parts = time.split(RegExp(r'\s*–\s*'));
    final from = parts.first;
    final to = parts.length > 1 ? parts[1] : '';

    Future<void> pickDate() async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final current = parseEventDate(date);
      final d = await showDatePicker(
        context: context,
        initialDate: current == null || current.isBefore(today)
            ? today
            : current,
        firstDate: today,
        lastDate: DateTime(now.year + 2, 12, 31),
      );
      if (d != null) onChanged(formatEventDate(d), time);
    }

    Future<void> pickTime(bool start) async {
      final current = parseEventTime(start ? from : to);
      final t = await showTimePicker(
        context: context,
        helpText: start ? 'Start time' : 'End time',
        initialTime: current == null
            ? TimeOfDay(hour: start ? 9 : 12, minute: 0)
            : TimeOfDay(hour: current.$1, minute: current.$2),
      );
      if (t == null) return;
      final s = formatEventTime(t.hour, t.minute);
      onChanged(date, start ? '$s – $to' : '$from – $s');
    }

    Widget box(String value, String hint, VoidCallback onTap) => Semantics(
      button: true,
      label: value.isEmpty ? hint : '$hint: $value',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Ad.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            height: 50,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              value.isEmpty ? hint : value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: adText(15, color: value.isEmpty ? Ad.muted : Ad.ink),
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box(date, 'Event date', pickDate),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: box(from, 'Starts', () => pickTime(true))),
            const SizedBox(width: 8),
            Expanded(child: box(to, 'Ends', () => pickTime(false))),
          ],
        ),
      ],
    );
  }
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({
    required this.which,
    required this.community,
    required this.onCommunity,
  });
  final String which;
  final String community;
  final ValueChanged<String> onCommunity;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late String _community = widget.community;
  bool _pickingCity = false;

  Widget _label(String text, Widget field) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: adText(14, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        field,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminState>();
    final d = admin.draft;
    final summary = widget.which == 'summary';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: Semantics(
            label: 'Edit',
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
                  20 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            summary ? 'Edit Event Summary' : 'Edit Community',
                            style: adText(20, weight: FontWeight.w700),
                          ),
                        ),
                        AdRoundBtn(
                          icon: 'X',
                          label: 'Close',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (summary) ...[
                      _label(
                        'Event Name',
                        AdBoundField(
                          value: d.name,
                          onChanged: (v) => admin.update((d) => d.name = v),
                        ),
                      ),
                      _label(
                        'Location',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AdBoundField(
                              value: d.location,
                              onChanged: (v) {
                                _pickingCity = false;
                                admin.setLocation(v);
                              },
                            ),
                            if (Live.on && d.location.trim().isNotEmpty)
                              _TargetingCityPicker(
                                admin: admin,
                                draft: d,
                                editing: _pickingCity,
                                onEdit: (v) => setState(() => _pickingCity = v),
                                onSelected: (city) {
                                  setState(() => _pickingCity = false);
                                  admin.update(
                                    (draft) => draft.targetCity = city,
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      _label(
                        'Date & Time',
                        EventWhenPicker(
                          date: d.date,
                          time: d.time,
                          onChanged: (date, time) => admin.update(
                            (d) => d
                              ..date = date
                              ..time = time,
                          ),
                        ),
                      ),
                      _label(
                        'Volunteers Needed',
                        Focus(
                          onFocusChange: (f) {
                            if (!f && admin.draft.volunteers < 1) {
                              admin.update((d) => d.volunteers = 5);
                            }
                          },
                          child: AdBoundField(
                            value: d.volunteers == 0 ? '' : '${d.volunteers}',
                            hint: 'e.g. 50',
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: (raw) => admin.update(
                              (d) => d.volunteers = raw.isEmpty
                                  ? 0
                                  : (int.tryParse(raw) ?? d.volunteers),
                            ),
                          ),
                        ),
                      ),
                    ] else
                      _label(
                        'Community description',
                        AdBoundField(
                          value: _community,
                          maxLines: 4,
                          minLines: 4,
                          onChanged: (v) {
                            setState(() => _community = v);
                            widget.onCommunity(v);
                          },
                        ),
                      ),
                    AdButton(
                      label: 'Save changes',
                      minHeight: 54,
                      fontSize: 15,
                      onTap: () {
                        if (admin.draft.volunteers < 1) {
                          admin.update((d) => d.volunteers = 5);
                        }
                        Navigator.of(context).pop();
                      },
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
}

class _TargetingCityPicker extends StatelessWidget {
  const _TargetingCityPicker({
    required this.admin,
    required this.draft,
    required this.editing,
    required this.onEdit,
    required this.onSelected,
  });

  final AdminState admin;
  final EventDraft draft;
  final bool editing;
  final ValueChanged<bool> onEdit;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (admin.citiesLoading) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Loading volunteer cities…',
          style: adText(12, color: Ad.muted),
        ),
      );
    }
    if (!admin.citiesLoaded || admin.volunteerCities.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5F5),
            border: Border.all(color: Ad.danger.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  admin.citiesError ??
                      'Volunteer cities could not be loaded from Supabase.',
                  style: adText(12, color: Ad.danger, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => admin.loadVolunteerCities(force: true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Text(
                    'Retry',
                    style: adText(12, weight: FontWeight.w700, color: Ad.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final match = admin.matchTargetingCity(draft.location);
    final selected = draft.targetCity.trim();
    if (selected.isNotEmpty && !editing) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            AdChip(
              'Targeting city: $selected',
              tone: ChipTone.green,
              icon: 'MapPin',
            ),
            InkWell(
              onTap: () => onEdit(true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Change',
                  style: adText(12, weight: FontWeight.w600, color: Ad.gold),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final prompt = switch (match.status) {
      CityMatchStatus.ambiguous =>
        'Multiple cities matched (${match.candidates.join(', ')}). Confirm targeting city:',
      CityMatchStatus.unmatched =>
        'City not matched automatically. Select targeting city:',
      CityMatchStatus.matched => 'Confirm targeting city:',
    };

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Ad.cream,
          border: Border.all(color: const Color(0xFFF2E6C4)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              prompt,
              style: adText(12, weight: FontWeight.w600, color: Ad.navy),
            ),
            if (match.candidates.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in match.candidates)
                    InkWell(
                      onTap: () => onSelected(c),
                      child: AdChip(c, tone: ChipTone.yellow, icon: 'MapPin'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Ad.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: admin.volunteerCities.contains(selected)
                      ? selected
                      : null,
                  hint: Text(
                    'Choose targeting city',
                    style: adText(14, color: Ad.muted),
                  ),
                  style: adText(14),
                  icon: const Lucide('ChevronDown', size: 18, color: Ad.ink),
                  items: [
                    for (final c in admin.volunteerCities)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) {
                    if (v != null && v.isNotEmpty) onSelected(v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

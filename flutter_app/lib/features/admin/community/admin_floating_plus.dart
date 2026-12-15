import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/icons/lucide.dart';
import 'adc_ui.dart';
import 'admin_community_chat.dart' show meetingLinkProblem;
import '../../../shared/widgets/motion.dart';

/// Port of `AdminFloatingPlusModal.tsx` — FAB with four publishing forms.
/// Form values persist while the dashboard is open (React component state).
class AdminFloatingPlus extends StatefulWidget {
  const AdminFloatingPlus({super.key});

  @override
  State<AdminFloatingPlus> createState() => _AdminFloatingPlusState();
}

class _AdminFloatingPlusState extends State<AdminFloatingPlus> {
  bool _open = false;
  final Map<String, TextEditingController> _c = {};
  String _radius = '300 meters';
  int _photos = 2;
  bool _geotag = true;
  bool _seeded = false;

  TextEditingController _t(String k) => _c[k]!;

  void _seed(Json c) {
    if (_seeded) return;
    _seeded = true;
    final init = {
      'attEvent': c['eventName'] as String,
      'attLocation': c['eventLocation'] as String,
      'attDate': 'Nov 02, 2026',
      'attStart': '09:00 AM',
      'attEnd': '01:00 PM',
      'attInstr':
          'Mark attendance within 300m radius of event entrance upon arrival.',
      'proofTitle': '${c['eventName']} Proof Guidelines',
      'proofDesc':
          'Submit your on-field activity photos with verified GPS geotags.',
      'proofDeadline': 'Today, 04:00 PM',
      'proofInstr':
          'Ensure your volunteer badge and active work are clearly captured in daylight.',
      'meetTitle': 'Pre-Event Volunteer Briefing: ${c['name']}',
      'meetDesc':
          'Reviewing role assignments, logistical guidelines, and emergency protocols.',
      'meetDate': 'Tomorrow',
      'meetStart': '07:00 PM',
      'meetEnd': '08:00 PM',
      'recRole': 'Crowd Coordination & Seed Bag Handling',
      'recCount': '15',
      'recSkills': 'Active physical agility & enthusiasm',
      'recLocation': c['eventLocation'] as String,
      'recDate': 'Nov 02, 2026',
      'recDesc':
          'Due to increased community turnout, we need additional hands to help manage distribution!',
    };
    if (context.read<AdminCommunityState>().live) {
      final times = '${c['eventTime']}'.split(' – ');
      final date = '${c['eventDate']}';
      init.addAll({
        'attDate': date,
        'attStart': times.first,
        'attEnd': times.last,
        'attInstr': 'Mark your attendance when you reach the event location.',
        'proofDeadline': '$date, ${times.last}',
        'proofDesc': 'Submit photos of your work, taken at the event location.',
        'proofInstr': 'Make sure you and your activity are clearly visible.',
        'meetDate': date,
        'meetStart': '',
        'meetEnd': '',
        'recRole': '',
        'recCount': '5',
        'recSkills': 'Anyone can help',
        'recDate': date,
        'recDesc': '',
      });
    }
    init['meetLink'] = '';
    for (final e in init.entries) {
      _c[e.key] = TextEditingController(text: e.value);
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _input(
    String key, {
    bool required = true,
    bool multiline = false,
    String? hint,
    bool number = false,
  }) => TextFormField(
    controller: _t(key),
    minLines: multiline ? 3 : 1,
    maxLines: multiline ? 6 : 1,
    keyboardType: number ? TextInputType.number : null,
    inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
    style: adcText(13.5),
    decoration: adcInput(hint: hint),
    validator: (v) {
      final s = (v ?? '').trim();
      if (required && s.isEmpty) return 'This field is required';
      if (number) {
        final n = int.tryParse(s);
        if (n == null || n < 1 || n > 100) {
          return 'Enter a number from 1 to 100';
        }
      }
      return null;
    },
  );

  Widget _two(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  Widget _dropdown<T>(
    T value,
    List<(T, String)> items,
    ValueChanged<T> onChanged,
  ) => DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    decoration: adcInput(),
    style: adcText(13.5),
    items: [
      for (final (v, l) in items)
        DropdownMenuItem(
          value: v,
          child: Text(l, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );

  Future<void> _form({
    required String title,
    required String submit,
    required List<Widget> Function(StateSetter set) fields,
    required Future<bool> Function() onSubmit,
  }) {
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
              const SizedBox(height: 2),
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

  void _openOption(AdminCommunityState st, String opt) {
    setState(() => _open = false);
    switch (opt) {
      case 'attendance':
        _form(
          title: 'Configure Attendance Marking',
          submit: 'Publish to Chat',
          fields: (set) => [
            AdcField(label: 'Event Name', child: _input('attEvent')),
            AdcField(
              label: 'Designated Location',
              child: _input('attLocation'),
            ),
            _two(
              AdcField(
                label: 'Geofence Radius',
                child: _dropdown<String>(_radius, const [
                  ('150 meters', '150 meters'),
                  ('300 meters', '300 meters (Default)'),
                  ('500 meters', '500 meters'),
                  ('1 kilometer', '1 kilometer'),
                ], (v) => set(() => _radius = v)),
              ),
              AdcField(label: 'Event Date', child: _input('attDate')),
            ),
            _two(
              AdcField(label: 'Start Time', child: _input('attStart')),
              AdcField(label: 'End Time', child: _input('attEnd')),
            ),
            AdcField(
              label: 'Instructions for Scholars',
              child: _input('attInstr', required: false, multiline: true),
            ),
          ],
          onSubmit: () => st.postAttendanceAnnouncement(
            eventName: _t('attEvent').text.trim(),
            location: _t('attLocation').text.trim(),
            radius: _radius,
            date: _t('attDate').text.trim(),
            startTime: _t('attStart').text.trim(),
            endTime: _t('attEnd').text.trim(),
            instructions: _t('attInstr').text.trim(),
          ),
        );
      case 'proof':
        _form(
          title: 'Configure Proof Instructions',
          submit: 'Publish Guidelines',
          fields: (set) => [
            AdcField(label: 'Guideline Title', child: _input('proofTitle')),
            AdcField(label: 'Description', child: _input('proofDesc')),
            _two(
              AdcField(
                label: 'Min Photos Required',
                child: _dropdown<int>(_photos, const [
                  (1, '1 Photo'),
                  (2, '2 Photos (Recommended)'),
                  (3, '3 Photos'),
                  (5, '5 Photos'),
                ], (v) => set(() => _photos = v)),
              ),
              AdcField(
                label: 'Submission Deadline',
                child: _input('proofDeadline'),
              ),
            ),
            // Real proof photos always carry a GPS position.
            if (!st.live)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: InkWell(
                  onTap: () => set(() => _geotag = !_geotag),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: Checkbox(
                          value: _geotag,
                          activeColor: adcYellow,
                          checkColor: adcInk,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (v) => set(() => _geotag = v ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Enforce live GPS Geotag watermark on camera capture',
                          style: adcText(
                            12.5,
                            weight: FontWeight.w700,
                            color: adcGray7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            AdcField(
              label: 'Photo Instructions for Scholars',
              child: _input('proofInstr', required: false, multiline: true),
            ),
          ],
          onSubmit: () => st.postProofInstructionAnnouncement(
            title: _t('proofTitle').text.trim(),
            description: _t('proofDesc').text.trim(),
            photosRequired: _photos,
            geotagRequired: _geotag,
            instructions: _t('proofInstr').text.trim(),
            deadline: _t('proofDeadline').text.trim(),
          ),
        );
      case 'meeting':
        _form(
          title: 'Schedule Volunteer Meeting',
          submit: 'Schedule & Broadcast',
          fields: (set) => [
            AdcField(label: 'Meeting Title', child: _input('meetTitle')),
            AdcField(
              label: 'Agenda / Description',
              child: _input('meetDesc', required: false, multiline: true),
            ),
            AdcField(
              label: 'Date',
              child: _input('meetDate', hint: 'e.g. Tomorrow or Nov 01, 2026'),
            ),
            _two(
              AdcField(label: 'Start Time', child: _input('meetStart')),
              AdcField(label: 'End Time', child: _input('meetEnd')),
            ),
            if (st.live)
              AdcField(
                label: 'Meeting Link (Google Meet, Zoom…)',
                child: TextFormField(
                  controller: _t('meetLink'),
                  keyboardType: TextInputType.url,
                  style: adcText(13.5),
                  decoration: adcInput(hint: 'https://'),
                  validator: meetingLinkProblem,
                ),
              ),
          ],
          onSubmit: () => st.scheduleMeeting(
            link: _t('meetLink').text.trim(),
            title: _t('meetTitle').text.trim(),
            description: _t('meetDesc').text.trim(),
            date: _t('meetDate').text.trim(),
            startTime: _t('meetStart').text.trim(),
            endTime: _t('meetEnd').text.trim(),
          ),
        );
      case 'recruit':
        _form(
          title: 'Recruit Extra Volunteers',
          submit: 'Broadcast Call',
          fields: (set) => [
            AdcField(
              label: 'Role / Task Requirement',
              child: _input('recRole'),
            ),
            _two(
              AdcField(
                label: 'Extra Volunteers Needed',
                child: _input('recCount', number: true),
              ),
              AdcField(label: 'Event Date', child: _input('recDate')),
            ),
            AdcField(label: 'Location', child: _input('recLocation')),
            AdcField(
              label: 'Preferred Skills / Traits',
              child: _input('recSkills'),
            ),
            AdcField(
              label: 'Announcement Description',
              child: _input('recDesc', required: false, multiline: true),
            ),
          ],
          onSubmit: () => st.postExtraVolunteersAnnouncement(
            requirement: _t('recRole').text.trim(),
            count: int.parse(_t('recCount').text.trim()),
            skills: _t('recSkills').text.trim(),
            location: _t('recLocation').text.trim(),
            date: _t('recDate').text.trim(),
            description: _t('recDesc').text.trim(),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.read<AdminCommunityState>();
    _seed(st.selectedCommunity);
    Widget item(
      String opt,
      String icon,
      Color color,
      String title,
      String sub,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: adcFaint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openOption(st, opt),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.06))],
                  ),
                  child: Center(child: Lucide(icon, size: 18, color: color)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: adcText(13, weight: FontWeight.w700)),
                      Text(sub, style: adcText(11, color: adcGray)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        if (_open)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => _open = false),
              child: Enter(
                ms: 180,
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: ColoredBox(color: rgba(0, 0, 0, 0.25)),
                ),
              ),
            ),
          ),
        Positioned(
          right: 20,
          bottom: 24 + bottom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_open)
                Enter(
                  dy: 12,
                  ms: 200,
                  curve: easeOutExpo,
                  child: Container(
                    width: 250,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [cssShadow(0, 15, 35, rgba(0, 0, 0, 0.2))],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        item(
                          'attendance',
                          'CheckSquare',
                          const Color(0xFF15803D),
                          'Attendance Marking',
                          'Broadcast attendance rules',
                        ),
                        item(
                          'proof',
                          'Camera',
                          const Color(0xFFB45309),
                          'Proof Instructions',
                          'Post guidelines & rules',
                        ),
                        item(
                          'meeting',
                          'Video',
                          const Color(0xFF1D4ED8),
                          'Schedule Meeting',
                          'Plan virtual volunteer call',
                        ),
                        item(
                          'recruit',
                          'UserPlus',
                          const Color(0xFF7E22CE),
                          'Recruit Extra Volunteers',
                          'Request emergency hands',
                        ),
                      ],
                    ),
                  ),
                ),
              Semantics(
                onTap: () => setState(() => _open = !_open),
                button: true,
                expanded: _open,
                label: 'Admin Community Quick Actions',
                excludeSemantics: true,
                child: AnimatedRotation(
                  turns: _open ? 0.125 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        cssShadow(0, 6, 20, rgba(254, 200, 2, 0.6)),
                        cssShadow(0, 2, 6, rgba(0, 0, 0, 0.1)),
                      ],
                    ),
                    child: Material(
                      color: _open ? const Color(0xFF1F2937) : adcYellow,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _open = !_open),
                        child: SizedBox(
                          width: 58,
                          height: 58,
                          child: Center(
                            child: Lucide(
                              'Plus',
                              size: 26,
                              color: _open ? Colors.white : adcInk,
                            ),
                          ),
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
    );
  }
}

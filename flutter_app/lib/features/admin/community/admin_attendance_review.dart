import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/data/mock_data.dart';
import '../../../core/state/admin_community_state.dart';
import '../../../shared/icons/lucide.dart';
import 'adc_ui.dart';

/// Port of `AdminAttendanceReview.tsx`.
class AdminAttendanceReview extends StatefulWidget {
  const AdminAttendanceReview({super.key});

  @override
  State<AdminAttendanceReview> createState() => _AdminAttendanceReviewState();
}

class _AdminAttendanceReviewState extends State<AdminAttendanceReview> {
  String _tab = 'marked', _q = '';

  static Future<bool> _saveCsv(String name, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save attendance sheet',
      fileName: name,
      bytes: bytes,
      mimeType: 'text/csv',
    );
    return uri != null;
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AdminCommunityState>();
    final c = st.selectedCommunity;
    final marked = st.attendanceList
        .where((a) => a['status'] == 'Marked')
        .toList();
    final notMarked = st.attendanceList
        .where((a) => a['status'] == 'Not Marked')
        .toList();
    final q = _q.trim().toLowerCase();
    final shown = (_tab == 'marked' ? marked : notMarked)
        .where(
          (a) =>
              q.isEmpty ||
              [
                'studentName',
                'maatramId',
                'college',
              ].any((k) => (a[k] as String).toLowerCase().contains(q)),
        )
        .toList();
    final total = st.attendanceList.length;
    final rate = total > 0 ? (marked.length / total * 100).round() : 0;

    return AdcPane(
      bottomBar: AdcButton(
        st.isExportingCsv
            ? 'Generating Spreadsheet...'
            : 'Download Attendance G-Sheet (${marked.length} marked)',
        icon: 'Download',
        busy: st.isExportingCsv,
        onTap: () => st.exportAttendanceCsv(_saveCsv),
      ),
      children: [
        AdcSubHeader(
          title: 'Attendance Review',
          sub: '${c['eventName']} • ${c['name']}',
          onBack: () => st.setActiveMgmtView('overview'),
        ),
        adcSummaryGrid([
          AdcSummaryCard(
            title: 'Registered',
            icon: 'Users',
            iconColor: adcGray,
            value: '$total',
            sub: 'Total enrolled scholars',
          ),
          AdcSummaryCard(
            title: 'Marked',
            icon: 'CheckCircle2',
            iconColor: const Color(0xFF15803D),
            value: '${marked.length}',
            valueColor: const Color(0xFF15803D),
            sub: 'Verified on-site',
          ),
          AdcSummaryCard(
            title: 'Not Marked',
            icon: 'XCircle',
            iconColor: const Color(0xFFDC2626),
            value: '${notMarked.length}',
            valueColor: const Color(0xFFDC2626),
            sub: 'Absent / Out of zone',
          ),
          AdcSummaryCard(
            title: 'Turnout Rate',
            icon: 'Award',
            iconColor: adcAmber,
            value: '$rate%',
            valueColor: adcAmber,
            sub: 'Target: 80%+',
          ),
        ]),
        AdcSearch(
          hint: 'Search by student name or Maatram ID...',
          onChanged: (v) => setState(() => _q = v),
        ),
        AdcSubTabs(
          tabs: [
            ('marked', 'CheckCircle2', 'Marked', marked.length),
            ('not-marked', 'XCircle', 'Not Marked', notMarked.length),
          ],
          value: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        if (shown.isEmpty)
          adcEmpty('No scholars found', 'Try adjusting your search criteria.')
        else
          for (final item in shown) _record(item),
      ],
    );
  }

  Widget _record(Json item) {
    final ok = item['status'] == 'Marked';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: adcLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          adcAvatar(
            item['avatar'] as String,
            label: item['studentName'] as String,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item['studentName'] as String,
                        style: adcText(14, weight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ok ? adcGreenSoft : adcRedSoft,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        item['status'] as String,
                        style: adcText(
                          10.5,
                          weight: FontWeight.w800,
                          color: ok
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: item['maatramId'] as String,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: adcGray6,
                          ),
                        ),
                        TextSpan(text: ' • ${item['college']}'),
                      ],
                    ),
                    style: adcText(11.5, color: adcGray),
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Lucide('Phone', size: 11, color: adcGray),
                        const SizedBox(width: 4),
                        Text(
                          item['phone'] as String,
                          style: adcText(11, color: adcGray),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Lucide(
                          ok ? 'Clock' : 'XCircle',
                          size: 11,
                          color: ok
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          ok
                              ? '${item['markedAt']} • ${item['hoursContributed']} hrs'
                              : 'Absent / Out of range',
                          style: adcText(
                            11,
                            weight: FontWeight.w600,
                            color: ok
                                ? const Color(0xFF15803D)
                                : const Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

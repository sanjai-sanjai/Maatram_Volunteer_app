// Real file exports: volunteer XLSX (export-volunteers.ts) and the 8-page
// report PDF (report-pdf.ts).
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/services/report_pdf.dart';
import 'package:maatram_volunteer_quest/core/services/volunteer_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => MockData.load());

  test('volunteer sheet rows match the React seeded generator', () {
    // Reference values produced by running src/lib/export-volunteers.ts rows() with seed 42.
    final d = volunteerSheetData();
    expect(d.map((t) => t.length), [3240, 980, 120]);
    expect(d[0][0], [
      'Aravind B',
      'Coordinator',
      'MQ-2026-00001',
      'Dindigul',
      'Thiagarajar College of Engineering',
      'Awareness Campaign, Health Camp Support, Food Distribution',
      83,
      'Not Recognized',
    ]);
    expect(d[0][3239], [
      'Keerthana T',
      'Student',
      'MQ-2026-03240',
      'Tirunelveli',
      'Madras Christian College',
      'Fundraising Event',
      105,
      'Recognized',
    ]);
    expect(d[1][0], [
      'Priya T',
      'Student',
      'MQ-2026-03241',
      'Tirunelveli',
      'Bharathiar University',
      '—',
      0,
      'Verify Pending',
    ]);
    expect(d[2][0], [
      'Murugan L',
      'Admin',
      'MQ-2026-04284',
      'Salem',
      'Thiagarajar College of Engineering',
      'Beach Clean-up, Career Guidance Session, Food Distribution',
      399,
      'Recognized',
    ]);
    expect(d[2][119], [
      'Bharath C',
      'Alumni Volunteer',
      'MQ-2026-04301',
      'Coimbatore',
      'Loyola College',
      'Blood Donation Drive, Tree Plantation, Mentoring Juniors',
      125,
      'Recognized',
    ]);
  });

  test(
    'volunteer workbook is a valid 3-sheet XLSX with validation and filters',
    () {
      final zip = ZipDecoder().decodeBytes(buildVolunteersSheet());
      String file(String n) =>
          utf8.decode(zip.findFile(n)!.content as List<int>);
      final wb = file('xl/workbook.xml');
      for (final n in ['Volunteered', 'Non-Volunteered', 'Top Volunteers']) {
        expect(wb, contains('name="$n"'));
      }
      final s1 = file('xl/worksheets/sheet1.xml');
      expect(s1, contains('state="frozen"'));
      expect(s1, contains('<autoFilter ref="A1:H1"/>'));
      expect(s1, contains('type="list"'));
      expect(s1, contains('sqref="H2:H3241"'));
      expect(file('xl/styles.xml'), contains('FF1F3A93'));
    },
  );

  test('report PDF builds 8 A4 pages for every period', () async {
    for (final p in reportPeriods) {
      final bytes = await ReportPdf.build(p, now: DateTime(2026, 11, 30));
      final head = latin1.decode(bytes.sublist(0, 5));
      expect(head, '%PDF-');
      final text = latin1.decode(bytes, allowInvalid: true);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, 8, reason: p);
    }
    expect(
      ReportPdf.fileName('Last 3 Months'),
      'Maatram-Report-Analytics-last-3-months.pdf',
    );
  });
}

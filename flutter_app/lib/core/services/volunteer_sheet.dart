import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';

import '../backend/live.dart';
import '../data/mock_data.dart';

/// Port of `src/lib/export-volunteers.ts`: a 3-tab XLSX (Volunteered,
/// Non-Volunteered, Top Volunteers) with a frozen styled header row, a Status
/// dropdown (data validation), status colouring (conditional formatting) and
/// an autofilter. Uses the same seeded generator (seed 42) so the rows match
/// the React export exactly. Written as raw SpreadsheetML.

const _first = [
  'Karthik',
  'Nandhini',
  'Aravind',
  'Keerthana',
  'Vignesh',
  'Sanjai',
  'Divya',
  'Prakash',
  'Kavya',
  'Saravanan', //
  'Meena',
  'Surya',
  'Lakshmi',
  'Arun',
  'Priya',
  'Bharath',
  'Gayathri',
  'Dinesh',
  'Janani',
  'Harish', //
  'Abinaya',
  'Manikandan',
  'Swetha',
  'Ramesh',
  'Pavithra',
  'Gokul',
  'Deepika',
  'Sathish',
  'Revathi',
  'Vijay', //
  'Anitha',
  'Murugan',
  'Sowmya',
  'Balaji',
  'Ishwarya',
  'Naveen',
  'Yamini',
  'Senthil',
  'Kowsalya',
  'Ajith',
];
const _last = [
  'R',
  'S',
  'K',
  'M',
  'P',
  'V',
  'A',
  'N',
  'T',
  'G',
  'B',
  'J',
  'L',
  'C',
  'D',
];
const _cities = [
  'Chennai',
  'Coimbatore',
  'Madurai',
  'Tiruchirappalli',
  'Salem',
  'Tirunelveli',
  'Erode',
  'Vellore',
  'Thoothukudi',
  'Thanjavur',
  'Dindigul',
  'Kanchipuram',
  'Karur',
  'Nagercoil',
  'Cuddalore',
];
const _colleges = [
  'Anna University',
  'PSG College of Technology',
  'Loyola College',
  'Madras Christian College',
  'Thiagarajar College of Engineering', //
  'SSN College of Engineering',
  'Presidency College',
  'Stella Maris College',
  'Bharathiar University',
  'NIT Tiruchirappalli', //
  'Coimbatore Institute of Technology',
  'Madurai Kamaraj University',
  'Sri Krishna College',
  'VIT Vellore',
  'Kumaraguru College',
];
const _activities = [
  'Tutoring',
  'Blood Donation Drive',
  'Tree Plantation',
  'Mentoring Juniors',
  'Career Guidance Session',
  'Beach Clean-up', //
  'Food Distribution',
  'Digital Literacy Class',
  'Fundraising Event',
  'Health Camp Support',
  'Library Setup',
  'Awareness Campaign',
];
const _roles = [
  'Student',
  'Student',
  'Student',
  'Student',
  'Alumni Volunteer',
  'Admin',
  'Coordinator',
  'Mentor',
];
const _status = ['Recognized', 'Not Recognized', 'Verify Pending'];
const _header = [
  'Name',
  'Role',
  'Maatram ID',
  'Location',
  'College Name',
  'Activities Done',
  'Hours Contributed',
  'Status',
];
const _widths = [28, 18, 18, 18, 34, 48, 18, 18];

class _Rng {
  int seed = 42;
  double next() => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  T pick<T>(List<T> a) => a[(next() * a.length).floor()];
}

List<List<Object>> _rows(_Rng r, int count, String kind, int start) =>
    List.generate(count, (i) {
      final n = r.next() < 0.5 ? 1 : (r.next() < 0.7 ? 2 : 3);
      final acts = kind == 'non'
          ? '—'
          : {
              for (var k = 0; k < (kind == 'top' ? n + 2 : n); k++)
                r.pick(_activities),
            }.join(', ');
      final hours = kind == 'non'
          ? 0
          : (kind == 'top'
                ? 120 + (r.next() * 280).floor()
                : 4 + (r.next() * 110).floor());
      final status = kind == 'top'
          ? (r.next() < 0.85 ? _status[0] : _status[2])
          : kind == 'non'
          ? (r.next() < 0.6 ? _status[1] : _status[2])
          : r.pick(_status);
      return <Object>[
        '${r.pick(_first)} ${r.pick(_last)}',
        r.pick(_roles),
        'MQ-2026-${'${start + i}'.padLeft(5, '0')}',
        r.pick(_cities),
        r.pick(_colleges),
        acts,
        hours,
        status,
      ];
    });

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
String _col(int i) => String.fromCharCode(65 + i);

String _sheetXml(List<List<Object>> data) {
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    )
    ..write(
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>',
    )
    ..write('<cols>');
  for (final (i, w) in _widths.indexed) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  void row(int r, List<Object> cells, {bool head = false}) {
    b.write('<row r="$r">');
    for (final (c, v) in cells.indexed) {
      final ref = '${_col(c)}$r';
      if (v is num) {
        b.write('<c r="$ref"><v>$v</v></c>');
      } else {
        b.write(
          '<c r="$ref" t="inlineStr"${head ? ' s="1"' : ''}><is><t>${_esc('$v')}</t></is></c>',
        );
      }
    }
    b.write('</row>');
  }

  row(1, _header, head: true);
  for (final (i, d) in data.indexed) {
    row(i + 2, d);
  }
  final last = data.length + 1;
  b
    ..write('</sheetData>')
    ..write('<autoFilter ref="A1:H1"/>')
    ..write('<conditionalFormatting sqref="H2:H$last">');
  for (final (i, t) in _status.indexed) {
    b.write(
      '<cfRule type="expression" dxfId="$i" priority="${i + 1}"><formula>\$H2="$t"</formula></cfRule>',
    );
  }
  b
    ..write('</conditionalFormatting>')
    ..write(
      '<dataValidations count="1"><dataValidation type="list" allowBlank="0" showErrorMessage="1" sqref="H2:H$last"><formula1>"${_status.join(',')}"</formula1></dataValidation></dataValidations>',
    )
    ..write('</worksheet>');
  return b.toString();
}

const _styles =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF1F3A93"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/></cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '<dxfs count="3">'
    '<dxf><font><b/><color rgb="FF0B6B3A"/></font><fill><patternFill patternType="solid"><bgColor rgb="FFB7E1CD"/></patternFill></fill></dxf>'
    '<dxf><font><b/><color rgb="FFA50E0E"/></font><fill><patternFill patternType="solid"><bgColor rgb="FFF4C7C3"/></patternFill></fill></dxf>'
    '<dxf><font><b/><color rgb="FF555555"/></font><fill><patternFill patternType="solid"><bgColor rgb="FFE0E0E0"/></patternFill></fill></dxf>'
    '</dxfs></styleSheet>';

const _tabs = [
  ('Volunteered', 3240, 'vol'),
  ('Non-Volunteered', 980, 'non'),
  ('Top Volunteers', 120, 'top'),
];

/// The three tabs' rows, generated with the React seed (exposed for tests).
List<List<List<Object>>> volunteerSheetData() {
  final r = _Rng();
  var id = 1;
  final out = <List<List<Object>>>[];
  for (final (_, count, kind) in _tabs) {
    var data = _rows(r, count, kind, id);
    if (kind == 'top') {
      // JS Array.sort is stable — keep original order for equal hours.
      final idx = [for (var i = 0; i < data.length; i++) i]
        ..sort((a, b) {
          final c = (data[b][6] as int).compareTo(data[a][6] as int);
          return c != 0 ? c : a.compareTo(b);
        });
      data = [for (final i in idx) data[i]];
    }
    id += count;
    out.add(data);
  }
  return out;
}

/// The same three tabs from the real student list.
Future<List<List<List<Object>>>> _liveSheetData() async => [
  for (final filter in const ['volunteered', 'non', 'top'])
    [
      for (final s in jsonList(
        (await Live.I.call('admin_students', {
              'filter': filter,
              'page_size': 5000,
            })
            as Json)['rows'],
      ))
        <Object>[
          '${s['name']}',
          '${s['status']}',
          '${s['id']}',
          '${s['location']}',
          '${s['org']}',
          (s['activityNames'] as List).isEmpty
              ? '—'
              : (s['activityNames'] as List).join(', '),
          s['hours'] as num,
          '${s['recognition']}',
        ],
    ],
];

/// Builds the workbook bytes (exposed for tests).
Uint8List buildVolunteersSheet([List<List<List<Object>>>? data]) {
  const tabs = _tabs;
  final sheets = [for (final d in data ?? volunteerSheetData()) _sheetXml(d)];

  final arc = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    arc.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= tabs.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (final (i, t) in tabs.indexed) '<sheet name="${_esc(t.$1)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets><definedNames>${[for (var i = 0; i < tabs.length; i++) '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">\'${_esc(tabs[i].$1)}\'!\$A\$1:\$H\$1</definedName>'].join()}</definedNames></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= tabs.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${tabs.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
  );
  add('xl/styles.xml', _styles);
  for (final (i, s) in sheets.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', s);
  }
  return Uint8List.fromList(ZipEncoder().encode(arc));
}

/// Returns `true` when saved, `false` when the user cancelled the save dialog.
Future<bool> exportVolunteersSheet() async {
  final bytes = buildVolunteersSheet(Live.on ? await _liveSheetData() : null);
  final uri = await FilePicker.saveFile(
    dialogTitle: 'Save volunteer sheet',
    fileName: 'Maatram_Volunteers_Data.xlsx',
    bytes: bytes,
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
  return uri != null;
}

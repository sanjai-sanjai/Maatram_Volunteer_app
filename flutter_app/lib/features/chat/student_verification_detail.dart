import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend/live.dart';
import '../../core/assets.dart';
import '../../core/data/candidate.dart';
import '../../core/theme/tokens.dart';
import '../../shared/icons/lucide.dart';
import 'chat_modals.dart';
import 'physical_verification_flow.dart';
import '../../core/platform/local_media.dart';

/// Port of `student-verification-detail.tsx`.

const _ink = Color(0xFF111827);
const _navy = Color(0xFF0F172A);
const _g500 = Color(0xFF6B7280);
const _g600 = Color(0xFF4B5563);
const _slate = Color(0xFF64748B);
const _border = Color(0xFFF1F5F9);

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _ink,
  double? height,
  double? ls,
  String? family,
  bool italic = false,
}) => mqText(
  size: size,
  weight: weight,
  color: color,
  height: height,
  italic: italic,
).copyWith(letterSpacing: ls, fontFamily: family);

/// Status pill colours shared by the assigned list and detail page.
({Color bg, Color fg, String icon}) candidateStatusStyle(String status) =>
    switch (status) {
      'Assigned' => (
        bg: const Color(0xFFFEF9C3),
        fg: const Color(0xFF854D0E),
        icon: 'Clock',
      ),
      'Visit Scheduled' => (
        bg: const Color(0xFFEFF6FF),
        fg: const Color(0xFF1D4ED8),
        icon: 'Calendar',
      ),
      'In Progress' => (
        bg: const Color(0xFFF0FDF4),
        fg: const Color(0xFF15803D),
        icon: 'PlayCircle',
      ),
      'Submitted' => (
        bg: const Color(0xFFF3F4F6),
        fg: const Color(0xFF374151),
        icon: 'CheckCircle2',
      ),
      _ => (
        bg: const Color(0xFFFEF2F2),
        fg: const Color(0xFFB91C1C),
        icon: 'AlertCircle',
      ),
    };

/// Candidate photo with the React `onError` fallback.
Widget candidatePhoto(String url, {BoxFit fit = BoxFit.cover, String? label}) =>
    Image.asset(
      asset(url),
      fit: fit,
      semanticLabel: label,
      errorBuilder: (_, _, _) =>
          Image.asset(a('photos/student-portrait.jpg'), fit: fit),
    );

/// A proof photo is either a bundled web asset or a captured file.
Widget proofImage(String src, {BoxFit fit = BoxFit.cover, String? label}) =>
    src.startsWith('/assets/') || src.startsWith('assets/')
    ? Image.asset(asset(src), fit: fit, semanticLabel: label)
    : Image(image: localImageProvider(src), fit: fit, semanticLabel: label);

/// Opens an external link (tel:, maps, WhatsApp). Reports failure instead of hiding it.
Future<void> openExternal(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('launchUrl failed: $e');
  }
  if (!ok) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          'No app available to open ${uri.scheme == 'tel' ? 'the phone dialer' : 'this link'}.',
        ),
      ),
    );
  }
}

String _digits(String s) => s.replaceAll(RegExp(r'\s+'), '');

const googleMapsPinSvg =
    '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M12 2C8.13 2 5 5.13 5 9C5 14.25 12 22 12 22C12 22 19 14.25 19 9C19 5.13 15.87 2 12 2Z" fill="#EA4335"/>'
    '<path d="M12 2C8.13 2 5 5.13 5 9C5 11.3 6.07 13.78 7.54 16.03L12 9V2Z" fill="#4285F4"/>'
    '<path d="M12 9L16.46 16.03C17.93 13.78 19 11.3 19 9C19 5.13 15.87 2 12 2V9Z" fill="#FBBC04"/>'
    '<path d="M12 22C12 22 13.2 20.67 14.47 18.8L12 15L9.53 18.8C10.8 20.67 12 22 12 22Z" fill="#34A853"/>'
    '<circle cx="12" cy="9" r="3.2" fill="#FFFFFF"/><circle cx="12" cy="9" r="2.2" fill="#4285F4"/></svg>';

/// `numberToEnglishWords()`
String numberToEnglishWords(int n) {
  const ones = [
    'ZERO',
    'ONE',
    'TWO',
    'THREE',
    'FOUR',
    'FIVE',
    'SIX',
    'SEVEN',
    'EIGHT',
    'NINE',
  ];
  const teens = [
    'TEN',
    'ELEVEN',
    'TWELVE',
    'THIRTEEN',
    'FOURTEEN',
    'FIFTEEN',
    'SIXTEEN',
    'SEVENTEEN',
    'EIGHTEEN',
    'NINETEEN',
  ];
  const tens = [
    '',
    '',
    'TWENTY',
    'THIRTY',
    'FORTY',
    'FIFTY',
    'SIXTY',
    'SEVENTY',
    'EIGHTY',
    'NINETY',
  ];
  if (n < 0) return '$n';
  if (n < 10) return ones[n];
  if (n < 20) return teens[n - 10];
  if (n < 100) {
    final o = n % 10;
    return o == 0 ? tens[n ~/ 10] : '${tens[n ~/ 10]} ${ones[o]}';
  }
  if (n < 1000) {
    final r = n % 100;
    return r == 0
        ? '${ones[n ~/ 100]} HUNDRED'
        : '${ones[n ~/ 100]} HUNDRED AND ${numberToEnglishWords(r)}';
  }
  return '$n';
}

class Subject {
  const Subject(this.name, this.obtained, [this.total = 100]);
  final String name;
  final int obtained, total;
}

class GradeInfo {
  const GradeInfo({
    required this.grade,
    required this.hallTicketNo,
    required this.schoolName,
    required this.schoolAddress,
    required this.totalMarks,
    required this.obtainedMarks,
    required this.passingYear,
    required this.percentage,
    required this.cutoffMark,
    required this.groupName,
    required this.appliedFoundations,
    required this.subjects,
  });
  final String grade,
      hallTicketNo,
      schoolName,
      schoolAddress,
      passingYear,
      percentage,
      cutoffMark,
      groupName;
  final int totalMarks, obtainedMarks;
  final List<String> appliedFoundations;
  final List<Subject> subjects;
  String get title => '$grade Academic Details';
  static const isGovtSchool = 'Yes',
      board = 'State Board',
      medium = 'Tamil',
      schoolType = 'Government',
      headMasterName = 'Geetha',
      headMasterPhone = '+91 97895 63843';
}

const gradeDataMap = <String, GradeInfo>{
  '12th': GradeInfo(
    grade: '12th',
    hallTicketNo: '432176',
    schoolName: 'Marimamal Govt. Hr. Sec. School',
    schoolAddress: 'Pollachi, Coimbatore - 642001',
    totalMarks: 600,
    obtainedMarks: 550,
    passingYear: '2026',
    percentage: '91.67%',
    cutoffMark: '94.00',
    groupName: 'Commerce',
    appliedFoundations: ['Agaram', 'Anbu'],
    subjects: [
      Subject('Tamil', 94),
      Subject('English', 88),
      Subject('Accountancy', 95),
      Subject('Commerce', 93),
      Subject('Economics', 92),
      Subject('Business Mathematics', 90),
    ],
  ),
  '11th': GradeInfo(
    grade: '11th',
    hallTicketNo: '789101',
    schoolName: 'Marimamal Govt. Hr. Sec. School',
    schoolAddress: 'Pollachi, Coimbatore - 642001',
    totalMarks: 600,
    obtainedMarks: 564,
    passingYear: '2024',
    percentage: '94.00%',
    cutoffMark: '95.50',
    groupName: 'Commerce',
    appliedFoundations: ['Agaram', 'Anbu'],
    subjects: [
      Subject('Tamil', 95),
      Subject('English', 90),
      Subject('Accountancy', 96),
      Subject('Commerce', 94),
      Subject('Economics', 95),
      Subject('Business Mathematics', 94),
    ],
  ),
  '10th': GradeInfo(
    grade: '10th',
    hallTicketNo: '123456',
    schoolName: 'Govt Girls High School, Triplicane',
    schoolAddress: 'Triplicane, Chennai - 600005',
    totalMarks: 500,
    obtainedMarks: 460,
    passingYear: '2023',
    percentage: '92.00%',
    cutoffMark: '92.00',
    groupName: 'General SSLC',
    appliedFoundations: ['Agaram'],
    subjects: [
      Subject('Tamil', 95),
      Subject('English', 91),
      Subject('Mathematics', 96),
      Subject('Science', 93),
      Subject('Social Science', 85),
    ],
  ),
};

class FamilyDoc {
  const FamilyDoc(
    this.title,
    this.docType,
    this.docNumber,
    this.issuedBy,
    this.issuedDate,
    this.holderName,
    this.details,
  );
  final String title, docType, docNumber, issuedBy, issuedDate, holderName;
  final List<(String, String)> details;
}

const _fatherAadhaar = FamilyDoc(
  "Father's Identity Document",
  'Aadhaar Card',
  'XXXX-XXXX-8921',
  'Unique Identification Authority of India (UIDAI)',
  '12-08-2014',
  'R. Kumar',
  [
    ('Father / Guardian', 'Ramasamy M'),
    ('Date of Birth', '14-06-1978 (48 Yrs)'),
    ('Gender', 'Male'),
    ('Address', 'Pollachi, Coimbatore, Tamil Nadu - 642001'),
    ('Verification Status', 'Biometrics & QR Authenticated'),
  ],
);
const _motherAadhaar = FamilyDoc(
  "Mother's Identity Document",
  'Aadhaar Card',
  'XXXX-XXXX-4530',
  'Unique Identification Authority of India (UIDAI)',
  '18-03-2015',
  'S. Lakshmi',
  [
    ('Spouse Name', 'R. Kumar'),
    ('Date of Birth', '05-11-1982 (44 Yrs)'),
    ('Gender', 'Female'),
    ('Address', 'Pollachi, Coimbatore, Tamil Nadu - 642001'),
    ('Verification Status', 'Biometrics & QR Authenticated'),
  ],
);

/// (icon, name, sub, document)
const _familyDocs = <(String, String, String, FamilyDoc)>[
  (
    'FileText',
    'Smart Ration Card',
    'PHH Rice Card · 33/PHH/1092847',
    FamilyDoc(
      'Tamil Nadu Smart Ration Card',
      'Digital Family Ration Card (PHH)',
      '33/PHH/1092847',
      'Civil Supplies & Consumer Protection Dept, Govt. of Tamil Nadu',
      '14-07-2018',
      'R. Kumar (Head of Family)',
      [
        ('Card Category', 'Priority Household (PHH) - Rice Card'),
        ('Head of Household', 'R. Kumar (Father)'),
        ('Spouse', 'S. Lakshmi (Mother)'),
        ('Beneficiary 1', 'Priya S (Daughter - Candidate)'),
        ('Beneficiary 2', 'K. Vignesh (Son)'),
        ('FPS Code', 'Coimbatore South Fair Price Shop #042'),
        ('Entitlement', 'Free Rice & Essential Subsidies'),
      ],
    ),
  ),
  (
    'Award',
    'Income Certificate',
    'Tahsildar Certified · ₹48,000/yr',
    FamilyDoc(
      'Official Government Income Certificate',
      'Revenue Dept. Annual Income Certificate',
      'REV/INC/2026/89410',
      'Office of the Tahsildar, Pollachi Taluk, Coimbatore',
      '10-06-2026',
      'R. Kumar (Father of Priya S)',
      [
        ('Applicant Name', 'Priya S'),
        ('Parent Name', 'R. Kumar'),
        (
          'Certified Annual Income',
          '₹48,000/- (Rupees Forty Eight Thousand Only)',
        ),
        ('Income Source', 'Agricultural Daily Wage Labor'),
        ('Economic Status', 'Verified Below Poverty Line (BPL)'),
        ('Digital Signature', 'Verified by Zonal Deputy Tahsildar'),
      ],
    ),
  ),
  (
    'GraduationCap',
    'First Graduate Certificate',
    'Revenue Dept. Certified · FG/2026',
    FamilyDoc(
      'First Generation Graduate Certificate',
      'Tamil Nadu Government Higher Education Certificate',
      'TN-FG/2026/04321',
      'Revenue Administration & Disaster Management, Tamil Nadu',
      '18-06-2026',
      'Priya S',
      [
        ('Candidate Name', 'Priya S'),
        ("Father's Name & Edn", 'R. Kumar (10th Std - Non Graduate)'),
        ("Mother's Name & Edn", 'S. Lakshmi (8th Std - Non Graduate)'),
        ('Sibling Name & Edn', 'K. Vignesh (10th Std - School Student)'),
        (
          'Eligibility Declaration',
          'First Member of Family to pursue Degree Course',
        ),
        ('Scholarship Scheme', 'Eligible for Full Tuition Fee Concession'),
      ],
    ),
  ),
  (
    'User',
    'Parent Aadhaar Proof',
    'R. Kumar (Father) · Verified',
    FamilyDoc(
      "Father's Verified Aadhaar Card",
      'Unique Identification Card',
      'XXXX-XXXX-8921',
      'Government of India (UIDAI)',
      '12-08-2014',
      'R. Kumar',
      [
        ('Full Name', 'R. Kumar'),
        ('Relation to Candidate', 'Father'),
        ('Date of Birth', '14-06-1978'),
        ('Address', 'Pollachi, Coimbatore - 642001, Tamil Nadu'),
        ('Biometric Authentication', 'Verified & Matched with Application'),
      ],
    ),
  ),
];

const _tabs = [
  ('overview', 'User', 'Overview', 14.0),
  ('personal', 'User', 'Personal', 14.0),
  ('family', 'Users', 'Family', 14.0),
  ('address', 'MapPin', 'Address', 14.0),
  ('education', 'GraduationCap', 'Education', 15.0),
  ('televerification', 'PhoneCall', 'Televerification Details', 14.0),
];

class StudentVerificationDetail extends StatefulWidget {
  const StudentVerificationDetail({
    super.key,
    required this.candidate,
    required this.onBack,
    this.onSubmitVisit,
    this.onScrollTop,
  });
  final Candidate candidate;
  final VoidCallback onBack;

  /// Stores the visit and updates the list. Throws if it could not be saved.
  final Future<void> Function(String candidateId, VisitReport report)?
  onSubmitVisit;

  /// Mirrors the React effect that scrolls `.ma-chat-scrollable-content` to the top.
  final VoidCallback? onScrollTop;

  @override
  State<StudentVerificationDetail> createState() =>
      StudentVerificationDetailState();
}

class StudentVerificationDetailState extends State<StudentVerificationDetail> {
  String _tab = 'overview';
  String? _grade;
  String? _toast;
  Timer? _toastTimer;
  late final TextEditingController notes = TextEditingController(
    text:
        widget.candidate.verifiedNotes ??
        (Live.on
            ? ''
            : 'Conducted physical verification for ${widget.candidate.name} in ${widget.candidate.location}. Verified original marksheets, authenticated family income, and documented house condition. Highly deserving scholar.'),
  );

  Candidate get c => widget.candidate;

  @override
  void didUpdateWidget(covariant StudentVerificationDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.candidate.id != c.id) widget.onScrollTop?.call();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    notes.dispose();
    super.dispose();
  }

  void _showToast(String msg) {
    _toastTimer?.cancel();
    setState(() => _toast = msg);
    _toastTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _setTab(String t) {
    setState(() {
      _tab = t;
      if (t != 'education') _grade = null;
    });
    widget.onScrollTop?.call();
  }

  void _selectGrade(String? g) {
    setState(() => _grade = g);
    widget.onScrollTop?.call();
  }

  /// "Proceed to Physical Verification" → 3-step Physical Verification Flow.
  Future<void> openAudit() async {
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhysicalVerificationFlowScreen(
          candidate: c,
          initialNotes: notes.text,
          onSubmitted: (report) async {
            await widget.onSubmitVisit?.call(c.id, report);
            notes.text = report.remarks;
          },
        ),
      ),
    );
    if (submitted == true && mounted) {
      _showToast('Physical verification for ${c.name} successfully submitted!');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_toast != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SuccessAlert(
                text: _toast!,
                onDismiss: () => setState(() => _toast = null),
              ),
            ),
          _banner(),
          const SizedBox(height: 12),
          _studentCard(),
          const SizedBox(height: 12),
          _stepper(),
          const SizedBox(height: 14),
          _tabBar(),
          const SizedBox(height: 14),
          ..._body(),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- header
  Widget _banner() {
    final (icon, title, sub) = switch (_tab) {
      'personal' => (
        'Users',
        'Personal & Identity Details',
        "Verify the student's personal identity and Aadhaar credentials.",
      ),
      'family' => (
        'Users',
        'Family & Socio-Economic Dossier',
        'Review parents, siblings, living conditions and income proofs.',
      ),
      'address' => (
        'MapPin',
        'Residential Address Verification',
        'Verify current and permanent residence locations & route.',
      ),
      'education' => (
        'GraduationCap',
        'Academic Record & Qualifications',
        'Inspect 10th, 11th & 12th standard marksheets and cutoffs.',
      ),
      'televerification' => (
        'PhoneCall',
        'Tele-Verification Records',
        'Review preliminary phone interview records & notes.',
      ),
      _ => (
        'ShieldCheck',
        'Physical Verification',
        'Review the student details and continue with verification.',
      ),
    };
    final art = _tab == 'personal' || _tab == 'family'
        ? 'communities/family-banner-art.png'
        : 'communities/pv-banner-art.png';
    return Container(
      margin: const EdgeInsets.only(top: 10),
      constraints: const BoxConstraints(minHeight: 82),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFDF0), Color(0xFFFEF9C3), Color(0xFFFEF08A)],
          stops: [0, 0.6, 1],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFDE68A)),
        boxShadow: [cssShadow(0, 3, 10, rgba(245, 158, 11, 0.08))],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: MqColors.yellow,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [cssShadow(0, 2, 6, rgba(0, 0, 0, 0.08))],
            ),
            child: Center(
              child: Lucide(
                icon,
                size: icon == 'ShieldCheck' ? 26 : 24,
                color: _navy,
                strokeWidth: 2.4,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _t(
                    16,
                    weight: FontWeight.w800,
                    color: const Color(0xFF1E1B4B),
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: _t(11.5, color: const Color(0xFF475569), height: 1.35),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 120,
            height: 75,
            child: Image.asset(
              a(art),
              fit: BoxFit.contain,
              alignment: Alignment.bottomRight,
              semanticLabel: 'Verification banner illustration',
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(
    String text,
    String icon,
    Color bg,
    Color fg, {
    double size = 11,
    double iconSize = 12,
    Color? border,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(9999),
      border: border == null ? null : Border.all(color: border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Lucide(icon, size: iconSize, color: fg, strokeWidth: 2.5),
        const SizedBox(width: 4),
        Text(
          text,
          style: _t(size, weight: FontWeight.w700, color: fg),
        ),
      ],
    ),
  );

  Widget _verifiedPill([double iconSize = 13]) => _pill(
    'Application Verified',
    'CheckCircle2',
    const Color(0xFFDCFCE7),
    const Color(0xFF15803D),
    iconSize: iconSize,
    border: const Color(0xFFBBF7D0),
  );

  Widget _studentCard() {
    final st = candidateStatusStyle(c.status);
    return _box(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      radius: 20,
      shadow: cssShadow(0, 2, 8, rgba(0, 0, 0, 0.04)),
      child: Row(
        children: [
          Container(
            width: 84,
            height: 102,
            decoration: BoxDecoration(
              color: const Color(0xFFBAE6FD),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.08))],
            ),
            clipBehavior: Clip.antiAlias,
            child: candidatePhoto(c.photoUrl, label: c.name),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.name,
                        style: _t(17, weight: FontWeight.w800, ls: -0.2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _tab == 'personal'
                        ? _verifiedPill()
                        : _pill(c.status, st.icon, st.bg, st.fg),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'App ID : ${c.applicationNo}',
                  style: _t(12, weight: FontWeight.w500, color: _g600),
                ),
                const SizedBox(height: 5),
                _contactRow(
                  'Phone',
                  c.phone,
                  () => openExternal(
                    context,
                    Uri(scheme: 'tel', path: _digits(c.phone)),
                  ),
                ),
                const SizedBox(height: 3),
                Semantics(
                  button: true,
                  label: 'Click to view address',
                  child: _contactRow(
                    'MapPin',
                    c.location,
                    () => _setTab('address'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(String icon, String text, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            Lucide(icon, size: 13, color: _ink),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text, style: _t(12, weight: FontWeight.w600)),
            ),
          ],
        ),
      );

  Widget _stepper() {
    final done = c.status == 'Submitted';
    Widget node(
      Widget icon, {
      Color bg = const Color(0xFF22C55E),
      Color? shadow,
      bool muted = false,
    }) => Container(
      width: 28,
      height: 28,
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: muted ? Colors.white : bg,
        shape: BoxShape.circle,
        border: muted
            ? Border.all(color: const Color(0xFFD1D5DB), width: 1.5)
            : null,
        boxShadow: muted
            ? null
            : [cssShadow(0, 2, 4, shadow ?? rgba(34, 197, 94, 0.25))],
      ),
      child: Center(child: icon),
    );
    Widget step(
      Widget n,
      String title,
      String sub, {
      bool bold = false,
      Widget? badge,
    }) => Expanded(
      child: Column(
        children: [
          n,
          Text(
            title,
            textAlign: TextAlign.center,
            style: _t(
              10,
              weight: bold ? FontWeight.w700 : FontWeight.w600,
              color: const Color(0xFF1F2937),
              height: 1.2,
            ),
          ),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: _t(
              9.5,
              weight: bold ? FontWeight.w700 : FontWeight.w400,
              color: _g600,
              height: 1.2,
            ),
          ),
          ?badge,
        ],
      ),
    );
    return _box(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      radius: 18,
      shadow: cssShadow(0, 1, 4, rgba(0, 0, 0, 0.03)),
      child: LayoutBuilder(
        builder: (context, cons) {
          final w = cons.maxWidth;
          Widget line(double left, Color color) => Positioned(
            top: 14,
            left: w * left,
            width: w * 0.18,
            height: 2,
            child: ColoredBox(color: color),
          );
          return Stack(
            children: [
              line(0.16, const Color(0xFF22C55E)),
              line(0.41, const Color(0xFF22C55E)),
              line(0.66, const Color(0xFFE5E7EB)),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  step(
                    node(
                      const Lucide(
                        'FileText',
                        size: 14,
                        color: Colors.white,
                        strokeWidth: 2.4,
                      ),
                    ),
                    'Application',
                    'Completed',
                  ),
                  step(
                    node(
                      const Lucide(
                        'Check',
                        size: 14,
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    ),
                    'Tele',
                    'Verification Completed',
                  ),
                  step(
                    node(
                      done
                          ? const Lucide(
                              'Check',
                              size: 14,
                              color: Colors.white,
                              strokeWidth: 3,
                            )
                          : const Lucide(
                              'Home',
                              size: 15,
                              color: _ink,
                              strokeWidth: 2.4,
                            ),
                      bg: MqColors.yellow,
                      shadow: rgba(254, 200, 2, 0.4),
                    ),
                    'Physical',
                    'Verification',
                    bold: true,
                    badge: Container(
                      margin: const EdgeInsets.only(top: 3),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: done
                            ? const Color(0xFFDCFCE7)
                            : const Color(0xFFFEF9C3),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        done ? 'Verified' : 'Pending',
                        style: _t(
                          9,
                          weight: FontWeight.w700,
                          color: done
                              ? const Color(0xFF15803D)
                              : const Color(0xFF854D0E),
                        ),
                      ),
                    ),
                  ),
                  step(
                    node(
                      const Lucide('Video', size: 14, color: Color(0xFF9CA3AF)),
                      muted: true,
                    ),
                    'Video Call',
                    'Pending',
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tabBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
    child: Row(
      children: [
        for (final (key, icon, label, size) in _tabs) ...[
          if (key != 'overview') const SizedBox(width: 8),
          Semantics(
            selected: _tab == key,
            button: true,
            child: GestureDetector(
              onTap: () => _setTab(key),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: _tab == key ? MqColors.yellow : Colors.white,
                  border: Border.all(
                    color: _tab == key
                        ? MqColors.yellow
                        : const Color(0xFFE5E7EB),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: _tab == key
                      ? [cssShadow(0, 1, 4, rgba(254, 200, 2, 0.3))]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Lucide(
                      icon,
                      size: size,
                      color: _tab == key ? _ink : const Color(0xFF374151),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: _t(
                        12,
                        weight: _tab == key ? FontWeight.w700 : FontWeight.w600,
                        color: _tab == key ? _ink : const Color(0xFF374151),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  // ---------------------------------------------------------------- shared
  Widget _box({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(14),
    double radius = 16,
    Color color = Colors.white,
    Color border = _border,
    BoxShadow? shadow,
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border),
      boxShadow: [shadow ?? cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
    ),
    child: child,
  );

  Widget _section(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: MqColors.yellow,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: _t(14, weight: FontWeight.w800)),
            ),
          ],
        ),
      ),
      child,
    ],
  );

  List<Widget> _gap(List<Widget> items, [double gap = 14]) => [
    for (var i = 0; i < items.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      items[i],
    ],
  ];

  Widget _gridCol(String l, String v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l,
        style: _t(11, weight: FontWeight.w500, color: _g500),
      ),
      const SizedBox(height: 2),
      Text(v, style: _t(12.5, weight: FontWeight.w700)),
    ],
  );

  Widget _gridRow(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  );

  Widget _smallBtn(
    String icon,
    String label,
    VoidCallback onTap, {
    String? trailing,
    Color bg = const Color(0xFFEFF6FF),
    Color border = const Color(0xFFBFDBFE),
    Color fg = const Color(0xFF1D4ED8),
    double radius = 6,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 4,
    ),
    double font = 11,
    double iconSize = 13,
  }) => Material(
    color: bg,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: border, width: radius > 100 ? 1.5 : 1),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon.isNotEmpty) ...[
              Lucide(icon, size: iconSize, color: fg, strokeWidth: 2.4),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: _t(font, weight: FontWeight.w700, color: fg),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              Lucide(trailing, size: iconSize - 1, color: fg),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _yellowPill(
    String icon,
    String label,
    VoidCallback onTap, {
    String? trailing,
    Color bg = const Color(0xFFFFFDF0),
    Color border = const Color(0xFFFCD34D),
  }) => _smallBtn(
    icon,
    label,
    onTap,
    trailing: trailing,
    bg: bg,
    border: border,
    fg: _navy,
    radius: 9999,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    font: 12,
    iconSize: 14,
  );

  // ---------------------------------------------------------------- tabs
  List<Widget> _body() => switch (_tab) {
    'personal' => _personal(),
    'family' => _family(),
    'address' => _address(),
    'education' =>
      _grade != null ? [_gradeDetail(gradeDataMap[_grade]!)] : _educationList(),
    'televerification' => _tele(),
    _ => _overview(),
  };

  String get _email =>
      '${c.name.toLowerCase().replaceAll(RegExp(r'\s+'), '')}@gmail.com';

  List<Widget> _overview() => _gap([
    _section(
      'Student Information',
      _box(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          children: _gap([
            _gridRow(_gridCol('Gender', c.gender), _gridCol('Community', 'BC')),
            _gridRow(
              _gridCol('Date of Birth', '30-03-2009'),
              _gridCol('First Graduate', c.firstGraduate ? 'Yes' : 'No'),
            ),
            _gridRow(
              _gridCol('Applying For', 'Under Graduate'),
              _gridCol('Referral Channel', 'Teachers'),
            ),
          ], 12),
        ),
      ),
    ),
    _section(
      'Contact Details',
      _box(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _contactItem(
              'Phone',
              const Color(0xFF4F46E5),
              'Mobile Number',
              c.phone,
              () => openExternal(
                context,
                Uri(scheme: 'tel', path: _digits(c.phone)),
              ),
            ),
            const SizedBox(width: 8),
            _contactItem(
              'MessageSquare',
              const Color(0xFF16A34A),
              'WhatsApp Number',
              c.phone,
              () => openExternal(
                context,
                Uri.parse(
                  'https://wa.me/${c.phone.replaceAll(RegExp(r'[^0-9]'), '')}',
                ),
              ),
            ),
            const SizedBox(width: 8),
            _contactItem(
              'Mail',
              const Color(0xFF2563EB),
              'Email ID',
              _email,
              null,
            ),
          ],
        ),
      ),
    ),
    _section(
      'Application Status',
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Lucide(
                          'Check',
                          size: 16,
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Application Approved',
                            style: _t(
                              12.5,
                              weight: FontWeight.w800,
                              color: const Color(0xFF14532D),
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Last Updated : 24 Jul 2026',
                            style: _t(
                              10,
                              weight: FontWeight.w500,
                              color: const Color(0xFF166534),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 10,
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _openFullApp,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Lucide('FileText', size: 15, color: _ink),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'View Full Application',
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            style: _t(11.5, weight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Lucide('ArrowRight', size: 13, color: _ink),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ]);

  Widget _contactItem(
    String icon,
    Color iconColor,
    String label,
    String value,
    VoidCallback? onTap,
  ) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Lucide(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: _t(10, color: _g500),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        GestureDetector(
          onTap: onTap,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _t(11.5, weight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  List<Widget> _personal() {
    Widget row(String l, Widget v, {bool last = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
      ),
      child: Row(
        children: [
          Text(
            l,
            style: _t(12, weight: FontWeight.w500, color: _g600),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: v),
          ),
        ],
      ),
    );
    Widget val(String s) => Text(
      s,
      textAlign: TextAlign.right,
      style: _t(12.5, weight: FontWeight.w700),
    );
    Widget famBox(String title, List<(String, String)> rows) => _box(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
            ),
            child: Row(
              children: [
                const Lucide('User', size: 14, color: _navy),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: _t(12, weight: FontWeight.w800, color: _navy),
                ),
              ],
            ),
          ),
          for (final (l, v) in rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Text(
                    l,
                    style: _t(12, weight: FontWeight.w500, color: _g500),
                  ),
                  const Spacer(),
                  Text(v, style: _t(12.5, weight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ),
    );
    return _gap([
      _section(
        'Personal Details',
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
            boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              row('Gender', val(c.gender)),
              row('Date of Birth', val('30-03-2009')),
              row('Mobile Number', val(c.phone)),
              row('WhatsApp Number', val(c.phone)),
              row('Email ID', val(_email)),
              row('Applying For', val('Under Graduate')),
              row('Community', val('BC')),
              row('First Graduate', val(c.firstGraduate ? 'Yes' : 'No')),
              row(
                'Aadhaar Document',
                _smallBtn(
                  'Image',
                  'View Document',
                  _openAadhaar,
                  trailing: 'ArrowRight',
                  iconSize: 13,
                ),
              ),
              row('Referral Channel', val('Teachers')),
              row('Referrer Name', val('Geetha')),
              row('Referrer Contact', val('+91 90011 22334'), last: true),
            ],
          ),
        ),
      ),
      _section(
        'Family Information',
        Column(
          children: _gap([
            famBox("Father's Details", [
              ('Name', 'R. Kumar'),
              (
                'Occupation',
                c.parentOccupation.isEmpty ? 'Farmer' : c.parentOccupation,
              ),
              (
                'Income',
                c.annualIncome.isEmpty ? '₹96,000 / year' : c.annualIncome,
              ),
              (
                'Phone Number',
                c.parentPhone.isEmpty ? '+91 97865 43211' : c.parentPhone,
              ),
            ]),
            famBox("Mother's Details", const [
              ('Name', 'S. Lakshmi'),
              ('Occupation', 'House Wife'),
              ('Income', '₹0'),
              ('Phone Number', '+91 87654 32109'),
            ]),
          ], 12),
        ),
      ),
      _section(
        'Sibling Information',
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFEF08A)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Lucide(
                'CheckCircle2',
                size: 16,
                color: Color(0xFF15803D),
                strokeWidth: 2.4,
              ),
              const SizedBox(width: 8),
              Text(
                'No Siblings Information Found',
                style: _t(
                  12,
                  weight: FontWeight.w700,
                  color: const Color(0xFF166534),
                ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _famCard(
    String icon,
    String title,
    String badge,
    ({Color bg, Color fg, Color border}) badgeStyle,
    List<Widget> rows,
  ) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
      boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF08A),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Lucide(icon, size: 18, strokeWidth: 2.4, color: _navy),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: _t(
                    13.5,
                    weight: FontWeight.w800,
                    color: _navy,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeStyle.bg,
                  border: Border.all(color: badgeStyle.border),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  badge,
                  style: _t(
                    10.5,
                    weight: FontWeight.w700,
                    color: badgeStyle.fg,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ..._gap(rows, 8),
      ],
    ),
  );

  static const _earner = (
    bg: Color(0xFFFEF3C7),
    fg: Color(0xFF92400E),
    border: Color(0xFFFDE68A),
  );
  static const _homemaker = (
    bg: Color(0xFFF3E8FF),
    fg: Color(0xFF6B21A8),
    border: Color(0xFFE9D5FF),
  );
  static const _sibling = (
    bg: Color(0xFFE0F2FE),
    fg: Color(0xFF0369A1),
    border: Color(0xFFBAE6FD),
  );

  Widget _famRow(String k, Widget v, {bool center = false}) => Row(
    crossAxisAlignment: center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 140,
        child: Text(
          k,
          style: _t(
            13,
            weight: FontWeight.w600,
            color: const Color(0xFF475569),
            height: 1.5,
          ),
        ),
      ),
      SizedBox(
        width: 16,
        child: Text(
          ':',
          style: _t(13, weight: FontWeight.w600, color: _g500, height: 1.5),
        ),
      ),
      Expanded(child: v),
    ],
  );

  Widget _famVal(String s, [Color color = _navy]) => Text(
    s,
    style: _t(13, weight: FontWeight.w700, color: color, height: 1.5),
  );

  Widget _famLink(String text, String tel) => GestureDetector(
    onTap: () => openExternal(context, Uri(scheme: 'tel', path: tel)),
    child: _famVal(text, const Color(0xFF2563EB)),
  );

  List<Widget> _family() {
    Widget parent(
      String title,
      String badge,
      ({Color bg, Color fg, Color border}) style,
      List<(String, String, Color?)> rows,
      String phone,
      String tel,
      FamilyDoc doc,
    ) => _famCard('User', title, badge, style, [
      for (final (k, v, col) in rows) _famRow(k, _famVal(v, col ?? _navy)),
      _famRow('Mobile Number', _famLink(phone, tel)),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _famRow(
          'Identity Proof',
          Align(
            alignment: Alignment.centerLeft,
            child: _smallBtn(
              'FileText',
              'View Aadhaar',
              () => _openFamilyDoc(doc),
              iconSize: 12,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            ),
          ),
          center: true,
        ),
      ),
    ]);
    return _gap([
      _section(
        'Parents Information',
        Column(
          children: _gap([
            parent(
              "Father's Details",
              'Primary Earner',
              _earner,
              const [
                ('Full Name', 'R. Kumar', null),
                ('Status & Age', 'Alive · 48 Years', null),
                ('Occupation', 'Farmer / Daily Wage Labor', null),
                ('Nature of Work', 'Seasonal Agricultural Laborer', null),
                ('Qualification', '10th Standard (Incomplete)', null),
                ('Monthly Income', '₹4,000 / month', null),
                ('Annual Income', '₹48,000 / year', Color(0xFFD97706)),
              ],
              '+91 97865 43211',
              '+919786543211',
              _fatherAadhaar,
            ),
            parent(
              "Mother's Details",
              'Homemaker',
              _homemaker,
              const [
                ('Full Name', 'S. Lakshmi', null),
                ('Status & Age', 'Alive · 44 Years', null),
                ('Occupation', 'Homemaker / Housewife', null),
                ('Nature of Work', 'Home Care & Household', null),
                ('Qualification', '8th Standard', null),
                ('Monthly Income', '₹0 (Nil)', null),
                ('Annual Income', '₹0 (Dependent)', _slate),
              ],
              '+91 87654 32109',
              '+918765432109',
              _motherAadhaar,
            ),
          ]),
        ),
      ),
      _section(
        'Sibling Information',
        _famCard(
          'Users',
          'Sibling Details (1 Dependent)',
          'Dependent Sibling',
          _sibling,
          [
            for (final (k, v) in const [
              ('Sibling Name', 'K. Vignesh'),
              ('Relationship', 'Younger Brother'),
              ('Age & Status', '15 Years · School Student'),
              ('Current Class', '10th Standard'),
              ('Institution', 'Government High School, Triplicane'),
              ('Financial Dependency', 'Fully Dependent on Parents'),
              (
                'Educational Expense',
                '₹0 (Govt. Free Education & Noon Meal Scheme)',
              ),
            ])
              _famRow(k, _famVal(v)),
          ],
        ),
      ),
      _section(
        'Household & Socio-Economic Status',
        _famCard(
          'Home',
          'Living Conditions & Economic Profile',
          'BPL Category',
          _earner,
          [
            for (final (k, v, col) in const [
              (
                'Total Family Members',
                '4 Members (2 Adults, 2 Dependent Children)',
                null,
              ),
              ('Earning Members', '1 Member (Father Only)', null),
              (
                'Total Annual Income',
                '₹48,000 / year (Verified Below Poverty Line)',
                Color(0xFFD97706),
              ),
              (
                'Smart Ration Card Type',
                'PHH (Priority Household - Green/Rice Card)',
                null,
              ),
              ('Ration Card Number', '33/PHH/1092847', null),
              (
                'House Ownership',
                'Rented House (No Ancestral Land / Property)',
                null,
              ),
              ('Monthly House Rent', '₹2,500 / month', null),
              (
                'House Construction',
                'Semi-Pucca / Thatched Single Room Dwelling',
                null,
              ),
              (
                'Electricity Connection',
                'Domestic Single Phase (Free 100 Units Scheme)',
                null,
              ),
              ('Drinking Water', 'Public Tap / Local Municipal Supply', null),
              (
                'First Generation Graduate',
                'Yes (Priya is the first in family to attend College)',
                Color(0xFF15803D),
              ),
            ])
              _famRow(k, _famVal(v, col ?? _navy)),
          ],
        ),
      ),
      _section(
        'Government Verified Family Documents',
        LayoutBuilder(
          builder: (context, cons) {
            final cols = cons.maxWidth >= 430 ? 2 : 1;
            final w = (cons.maxWidth - 10 * (cols - 1)) / cols;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (icon, name, sub, doc) in _familyDocs)
                  SizedBox(
                    width: w,
                    child: _box(
                      radius: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shadow: cssShadow(0, 1, 3, rgba(0, 0, 0, 0.02)),
                      child: Row(
                        children: [
                          Lucide(
                            icon,
                            size: 20,
                            color: _navy,
                            strokeWidth: 2.2,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: _t(
                                    12,
                                    weight: FontWeight.w800,
                                    color: _navy,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(sub, style: _t(10, color: _slate)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _smallBtn(
                            'Eye',
                            'View',
                            () => _openFamilyDoc(doc),
                            bg: const Color(0xFFFFFDF0),
                            border: const Color(0xFFFCD34D),
                            fg: _navy,
                            radius: 9999,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 5,
                            ),
                            iconSize: 13,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      _section(
        'Physical Verification Field Notes',
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            border: Border.all(color: const Color(0xFFFEF08A)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(top: 2),
                decoration: const BoxDecoration(
                  color: _navy,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Lucide(
                    'Info',
                    size: 16,
                    color: Colors.white,
                    strokeWidth: 2.6,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Volunteer On-Site Assessment & Recommendation',
                      style: _t(13, weight: FontWeight.w800, color: _navy),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Conducted on-site home inspection and personal interview with candidate Priya S and her parents (R. Kumar and S. Lakshmi) at their residence in Pollachi, Coimbatore. The family resides in a single-room rented semi-pucca home under severe economic constraint. The father is an agricultural daily wage worker with erratic seasonal income, and mother is a homemaker. The family owns no agricultural land or two-wheelers. The candidate is remarkably hardworking and academically brilliant (91.67% in 12th), and both parents wholeheartedly support her educational ambition to become an engineer.',
                      style: _t(
                        11.5,
                        color: const Color(0xFF334155),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '✔ Strongly recommended for 100% Maatram Higher Education Scholarship.',
                      style: _t(
                        11.5,
                        weight: FontWeight.w700,
                        color: const Color(0xFF15803D),
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }

  static const _defaultAddress =
      'No. 12, South Street, Near Government School, Coimbatore - 641001, Tamil Nadu';
  String get _addr => c.address.isEmpty ? _defaultAddress : c.address;

  List<Widget> _address() {
    Widget circle(String icon, {double size = 36, double iconSize = 18}) =>
        Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Color(0xFFFEF08A),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Lucide(
              icon,
              size: iconSize,
              strokeWidth: 2.4,
              color: const Color(0xFF1E293B),
            ),
          ),
        );
    Widget addrCard(
      String icon,
      String title, {
      bool same = false,
    }) => Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              circle(icon),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: _t(
                    15,
                    weight: FontWeight.w800,
                    color: _navy,
                    height: 1.2,
                  ),
                ),
              ),
              if (same)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF9C3),
                    border: Border.all(color: const Color(0xFFFEF08A)),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Lucide(
                        'CheckCircle2',
                        size: 12,
                        strokeWidth: 2.6,
                        color: Color(0xFF15803D),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Same as Permanent',
                        style: _t(
                          10.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: Lucide(
                    'MapPin',
                    size: 16,
                    color: _navy,
                    strokeWidth: 2.2,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No. 12, South Street,\nNear Government School,\nCoimbatore - 641001,\nTamil Nadu.',
                    style: _t(
                      13,
                      weight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9999),
                boxShadow: [cssShadow(0, 1, 4, rgba(254, 200, 2, 0.12))],
              ),
              child: Material(
                color: const Color(0xFFFFFDF0),
                shape: const StadiumBorder(
                  side: BorderSide(color: Color(0xFFFCD34D), width: 1.5),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => openExternal(
                    context,
                    Uri.parse(
                      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(_addr)}',
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Lucide(
                          'Map',
                          size: 16,
                          strokeWidth: 2.2,
                          color: _navy,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Open in Maps',
                          style: _t(13, weight: FontWeight.w700, color: _navy),
                        ),
                        const SizedBox(width: 8),
                        SvgPicture.string(
                          googleMapsPinSvg,
                          width: 18,
                          height: 18,
                          semanticsLabel: 'Google Maps',
                        ),
                        const SizedBox(width: 8),
                        const Lucide(
                          'ChevronRight',
                          size: 15,
                          strokeWidth: 2.5,
                          color: _navy,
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
    );
    return _gap([
      addrCard('Home', 'Current Address', same: true),
      addrCard('Building2', 'Permanent Address'),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          border: Border.all(color: const Color(0xFFFEF08A)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            circle('Scale', iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Address Comparison',
                    style: _t(
                      13.5,
                      weight: FontWeight.w800,
                      color: _navy,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    const TextSpan(
                      children: [
                        TextSpan(
                          text: 'Both current and permanent addresses are the ',
                        ),
                        TextSpan(
                          text: 'same',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: '.'),
                      ],
                    ),
                    style: _t(
                      11.5,
                      weight: FontWeight.w500,
                      color: const Color(0xFF374151),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Lucide(
              'CheckCircle2',
              size: 18,
              strokeWidth: 2.6,
              color: Color(0xFF16A34A),
            ),
          ],
        ),
      ),
      Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openExternal(
            context,
            Uri.parse(
              'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(_addr)}',
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEF08A),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Lucide(
                      'Zap',
                      size: 18,
                      strokeWidth: 2.4,
                      color: Color(0xFFF59E0B),
                      fill: Color(0xFFF59E0B),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quick Actions',
                        style: _t(
                          13.5,
                          weight: FontWeight.w800,
                          color: _navy,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'View location or get directions',
                        style: _t(11.5, color: _g500),
                      ),
                    ],
                  ),
                ),
                const Lucide(
                  'ChevronRight',
                  size: 18,
                  color: _g500,
                  strokeWidth: 2.4,
                ),
              ],
            ),
          ),
        ),
      ),
    ]);
  }

  List<Widget> _educationList() {
    Widget eduRow(String k, String v, {bool verified = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              k,
              style: _t(
                12.5,
                weight: FontWeight.w600,
                color: const Color(0xFF1F2937),
              ),
            ),
          ),
          SizedBox(
            width: 16,
            child: Text(
              ':',
              style: _t(12.5, weight: FontWeight.w600, color: _g500),
            ),
          ),
          Text(v, style: _t(12.5, weight: FontWeight.w700)),
          if (verified) ...[
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF9C3),
                border: Border.all(color: const Color(0xFFFEF08A)),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Lucide(
                    'CheckCircle2',
                    size: 12,
                    strokeWidth: 2.6,
                    color: Color(0xFF15803D),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Verified',
                    style: _t(
                      10.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    Widget card(
      String grade,
      String roll,
      String year,
      String pct,
    ) => Semantics(
      button: true,
      label: 'Click to view $grade detailed academic record',
      child: GestureDetector(
        onTap: () => _selectGrade(grade),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
            boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF08A),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Lucide(
                        'Award',
                        size: 20,
                        strokeWidth: 2.4,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$grade Details',
                    style: _t(
                      15,
                      weight: FontWeight.w800,
                      color: _navy,
                      height: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'View Details',
                    style: _t(
                      11.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Lucide(
                    'ChevronRight',
                    size: 14,
                    color: Color(0xFFD97706),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              eduRow('Board / State', 'State Board', verified: true),
              eduRow('Roll Number', roll),
              eduRow('Year of Passing', year),
              eduRow('Percentage', pct),
              const SizedBox(height: 10),
              GestureDetector(
                onTap:
                    () {}, // React stops propagation so the doc row never opens the grade page.
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.only(top: 10),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFFF3F4F6))),
                  ),
                  child: Row(
                    children: [
                      const Lucide(
                        'FileText',
                        size: 22,
                        color: _navy,
                        strokeWidth: 2.2,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Marksheet Document',
                              style: _t(
                                12.5,
                                weight: FontWeight.w800,
                                color: _navy,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'View uploaded document',
                              style: _t(10.5, color: _g500),
                            ),
                          ],
                        ),
                      ),
                      _yellowPill(
                        'Eye',
                        'View',
                        () => _openMarksheet(gradeDataMap[grade]!),
                      ),
                      const SizedBox(width: 8),
                      _yellowPill(
                        '',
                        'Full Details',
                        () => _selectGrade(grade),
                        trailing: 'ChevronRight',
                        bg: const Color(0xFFFEF08A),
                        border: const Color(0xFFF59E0B),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return _gap([
      card('10th', '123456', '2023', '92%'),
      card('11th', '789101', '2024', '94%'),
      card('12th', '432176', '2026', '91.67%'),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          border: Border.all(color: const Color(0xFFFEF08A)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                color: _navy,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Lucide(
                  'Info',
                  size: 16,
                  color: Colors.white,
                  strokeWidth: 2.6,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Information Note',
                    style: _t(
                      12.5,
                      weight: FontWeight.w800,
                      color: _navy,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Please cross-check the academic details with the original documents.',
                    style: _t(11, color: const Color(0xFF475569), height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _gradeCard({
    required String icon,
    required String title,
    required List<Widget> rows,
    bool compact = false,
  }) => Container(
    padding: compact
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 12)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
      boxShadow: [cssShadow(0, 1, 4, rgba(0, 0, 0, 0.02))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: compact ? 24 : 30,
              height: compact ? 24 : 30,
              decoration: const BoxDecoration(
                color: Color(0xFFFEF08A),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Lucide(
                  icon,
                  size: compact ? 14 : 18,
                  strokeWidth: 2.4,
                  color: _navy,
                ),
              ),
            ),
            SizedBox(width: compact ? 6 : 10),
            Expanded(
              child: Text(
                title,
                style: _t(
                  compact ? 11.5 : 13.5,
                  weight: FontWeight.w800,
                  color: _navy,
                  height: compact ? 1.2 : 1.25,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 8 : 12),
        ..._gap(rows, compact ? 6 : 7),
      ],
    ),
  );

  Widget _gradeRow(String k, Widget v, {bool compact = false}) => compact
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                k,
                style: _t(
                  10.5,
                  weight: FontWeight.w600,
                  color: const Color(0xFF475569),
                  height: 1.35,
                ),
              ),
            ),
            SizedBox(
              width: 8,
              child: Text(
                ':',
                textAlign: TextAlign.center,
                style: _t(10.5, color: const Color(0xFF94A3B8), height: 1.35),
              ),
            ),
            v,
          ],
        )
      : LayoutBuilder(
          builder: (context, cons) {
            final kw = cons.maxWidth * 0.48 < 170
                ? cons.maxWidth * 0.48
                : 170.0;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: kw,
                  child: Text(
                    k,
                    style: _t(
                      12,
                      weight: FontWeight.w600,
                      color: const Color(0xFF1E293B),
                      height: 1.45,
                    ),
                  ),
                ),
                SizedBox(
                  width: 14,
                  child: Text(
                    ':',
                    textAlign: TextAlign.center,
                    style: _t(
                      12,
                      weight: FontWeight.w600,
                      color: _g500,
                      height: 1.45,
                    ),
                  ),
                ),
                Expanded(child: v),
              ],
            );
          },
        );

  Widget _gv(String s, {bool compact = false}) => Text(
    s,
    textAlign: compact ? TextAlign.right : TextAlign.left,
    style: _t(
      compact ? 10.5 : 12,
      weight: FontWeight.w700,
      color: _navy,
      height: compact ? 1.35 : 1.45,
    ),
  );

  Widget _gradeDetail(GradeInfo g) {
    Widget tag(String s, Color bg, Color fg, Color b) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: b),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        s,
        style: _t(9.5, weight: FontWeight.w700, color: fg),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _smallBtn(
                'ArrowLeft',
                'Back to Education List',
                () => _selectGrade(null),
                bg: Colors.white,
                border: const Color(0xFFE2E8F0),
                fg: const Color(0xFF1E293B),
                radius: 9999,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                font: 11.5,
                iconSize: 14,
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final gr in const ['10th', '11th', '12th'])
                      GestureDetector(
                        onTap: () => _selectGrade(gr),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _grade == gr
                                ? MqColors.yellow
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9999),
                            boxShadow: _grade == gr
                                ? [cssShadow(0, 1, 3, rgba(0, 0, 0, 0.08))]
                                : null,
                          ),
                          child: Text(
                            '$gr Grade',
                            style: _t(
                              11,
                              weight: FontWeight.w700,
                              color: _grade == gr ? _navy : _slate,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _box(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFBFDBFE),
                      width: 2,
                    ),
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
                        style: _t(
                          15,
                          weight: FontWeight.w800,
                          color: _navy,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'App ID : ${c.applicationNo}',
                        style: _t(
                          11,
                          weight: FontWeight.w700,
                          color: const Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Lucide('MapPin', size: 12, color: _ink),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              c.location,
                              style: _t(11, color: _slate),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _pill(
                  'Application Verified',
                  'CheckCircle2',
                  const Color(0xFFFEF9C3),
                  const Color(0xFF15803D),
                  iconSize: 13,
                  border: const Color(0xFFFEF08A),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _gradeCard(
            icon: 'Award',
            title: g.title,
            rows: [
              for (final (k, v) in [
                ('Is studied in Govt. School?', GradeInfo.isGovtSchool),
                ('Hall Ticket Number', g.hallTicketNo),
                ('Board of Instruction', GradeInfo.board),
                ('Medium of Instruction', GradeInfo.medium),
                ('School Type', GradeInfo.schoolType),
                ('School Name', g.schoolName),
                ('School Address', g.schoolAddress),
                ('Total Marks', '${g.totalMarks}'),
                ('Obtained Marks', '${g.obtainedMarks}'),
                ('Year of Passing', g.passingYear),
              ])
                _gradeRow(k, _gv(v)),
            ],
          ),
          const SizedBox(height: 12),
          _gradeCard(
            icon: 'User',
            title: 'Head Master Details',
            rows: [
              _gradeRow('Head Master Name', _gv(GradeInfo.headMasterName)),
              _gradeRow(
                'Head Master Phone Number',
                _gv(GradeInfo.headMasterPhone),
              ),
            ],
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _gradeCard(
                    compact: true,
                    icon: 'BarChart3',
                    title:
                        '${g.grade} Subject-wise Marks (${g.subjects.length} Subjects)',
                    rows: [
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: _border),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFFBEB),
                                border: Border(
                                  bottom: BorderSide(color: Color(0xFFFDE68A)),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Subject',
                                      style: _t(
                                        9.5,
                                        weight: FontWeight.w700,
                                        color: _navy,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Marks (Obtained / Total)',
                                    style: _t(
                                      9.5,
                                      weight: FontWeight.w700,
                                      color: _navy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            for (var i = 0; i < g.subjects.length; i++)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5.5,
                                ),
                                decoration: BoxDecoration(
                                  border: i == g.subjects.length - 1
                                      ? null
                                      : const Border(
                                          bottom: BorderSide(
                                            color: Color(0xFFF8FAFC),
                                          ),
                                        ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        g.subjects[i].name,
                                        style: _t(
                                          10.5,
                                          weight: FontWeight.w500,
                                          color: const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${g.subjects[i].obtained} / ${g.subjects[i].total}',
                                      style: _t(
                                        10.5,
                                        weight: FontWeight.w700,
                                        color: _navy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _gradeCard(
                    compact: true,
                    icon: 'Trophy',
                    title: 'Cut-off & Group Details',
                    rows: [
                      _gradeRow(
                        '${g.grade} Cut-off Mark',
                        _gv(g.cutoffMark, compact: true),
                        compact: true,
                      ),
                      _gradeRow(
                        '${g.grade} Percentage',
                        _gv(g.percentage, compact: true),
                        compact: true,
                      ),
                      _gradeRow(
                        'HSC Group Name',
                        _gv(g.groupName, compact: true),
                        compact: true,
                      ),
                      _gradeRow(
                        'Applied Foundations',
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          alignment: WrapAlignment.end,
                          children: [
                            if (g.appliedFoundations.contains('Agaram'))
                              tag(
                                'Agaram',
                                const Color(0xFFEDE9FE),
                                const Color(0xFF6D28D9),
                                const Color(0xFFDDD6FE),
                              ),
                            if (g.appliedFoundations.contains('Anbu'))
                              tag(
                                'Anbu',
                                const Color(0xFFDCFCE7),
                                const Color(0xFF15803D),
                                const Color(0xFFBBF7D0),
                              ),
                          ],
                        ),
                        compact: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _box(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Lucide(
                  'FileText',
                  size: 22,
                  color: _navy,
                  strokeWidth: 2.2,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${g.grade} Marksheet Document',
                        style: _t(
                          12.5,
                          weight: FontWeight.w800,
                          color: _navy,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'View uploaded document',
                        style: _t(10.5, color: _g500),
                      ),
                    ],
                  ),
                ),
                _yellowPill(
                  'Eye',
                  'View',
                  () => _openMarksheet(g, fromDetail: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _tele() => [
    _section(
      'Tele-Verification Assessment',
      _box(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _gap([
            Container(
              padding: const EdgeInsets.only(bottom: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDCFCE7),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Lucide(
                        'PhoneCall',
                        size: 18,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Call Assessment Cleared',
                          style: _t(13.5, weight: FontWeight.w700),
                        ),
                        Text(
                          'Conducted on 20 Jul 2026 · 11:30 AM',
                          style: _t(11, color: _g500),
                        ),
                      ],
                    ),
                  ),
                  _pill(
                    'Verified',
                    'CheckCircle2',
                    const Color(0xFFDCFCE7),
                    const Color(0xFF15803D),
                    border: const Color(0xFFBBF7D0),
                  ),
                ],
              ),
            ),
            _gridRow(
              _gridCol('Tele-Caller Officer', 'Kavitha M (Maatram HQ)'),
              _gridCol('Call Duration', '12m 45s (Recorded)'),
            ),
            _gridRow(
              _gridCol('Parental Consent', 'Mother & Father Confirmed'),
              _gridCol('Marks Authentication', 'Matches 12th Board Score'),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tele-Desk Official Remarks:',
                    style: _t(11, weight: FontWeight.w500, color: _g500),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '"Candidate is extremely disciplined, polite, and motivated. Highly genuine case of financial hardship. Recommended with highest priority for the on-site physical residence audit."',
                    style: _t(
                      12.5,
                      color: const Color(0xFF334155),
                      height: 1.45,
                      italic: true,
                    ),
                  ),
                ],
              ),
            ),
          ], 12),
        ),
      ),
    ),
  ];

  // ---------------------------------------------------------------- modals
  Widget _closeBtn(BuildContext ctx) => Semantics(
    button: true,
    label: 'Close',
    child: GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: Color(0xFFF3F4F6),
          shape: BoxShape.circle,
        ),
        child: const Center(child: Lucide('X', size: 18, color: _g600)),
      ),
    ),
  );

  /// `.ma-assigned-modal-head` with plain h3 + small.
  Widget _plainHead(
    BuildContext ctx,
    String title,
    String sub, {
    Widget? leading,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    decoration: const BoxDecoration(
      color: Color(0xFFFAFAFA),
      border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leading != null) ...[leading, const SizedBox(width: 10)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: _t(leading != null ? 15 : 17, weight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(sub, style: _t(12, color: leading != null ? _slate : _ink)),
            ],
          ),
        ),
        _closeBtn(ctx),
      ],
    ),
  );

  Widget _cancelBtn(BuildContext ctx, String label) => Expanded(
    child: SizedBox(
      height: 42,
      child: OutlinedButton(
        onPressed: () => Navigator.of(ctx).pop(),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFE5E7EB)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          foregroundColor: _g600,
        ),
        child: Text(
          label,
          style: _t(13, weight: FontWeight.w600, color: _g600),
        ),
      ),
    ),
  );

  Widget _foot(List<Widget> children) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    decoration: const BoxDecoration(
      color: Color(0xFFFAFAFA),
      border: Border(top: BorderSide(color: Color(0xFFF3F4F6))),
    ),
    child: Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          children[i],
        ],
      ],
    ),
  );

  Widget _modalBody(
    List<Widget> children, {
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 20,
      vertical: 16,
    ),
    Color? color,
  }) => Flexible(
    child: Container(
      color: color,
      child: SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _gap(children, 16),
        ),
      ),
    ),
  );

  void _openAadhaar() {
    showAssignedModal<void>(
      context,
      label: 'Aadhaar Card Document',
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _plainHead(
              ctx,
              'Aadhaar Card Document',
              '${c.name} · Verified Government ID',
              leading: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Lucide('Image', size: 18, color: Color(0xFF1D4ED8)),
                ),
              ),
            ),
            _modalBody(padding: const EdgeInsets.all(16), [
              Center(
                child: CustomPaint(
                  foregroundPainter: _DashedRRect(
                    color: const Color(0xFFCBD5E1),
                    radius: 16,
                    width: 1.5,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _border,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 360),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [cssShadow(0, 2, 8, rgba(0, 0, 0, 0.06))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.only(bottom: 8),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: Color(0xFFDC2626),
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Government of India',
                                        style: _t(
                                          13,
                                          weight: FontWeight.w700,
                                          color: const Color(0xFF1E293B),
                                        ),
                                      ),
                                      Text(
                                        'Unique Identification Authority',
                                        style: _t(10, color: _slate),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  'आधार',
                                  style: _t(
                                    13,
                                    weight: FontWeight.w800,
                                    color: const Color(0xFFDC2626),
                                  ).copyWith(fontFamily: null),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 64,
                                height: 78,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: candidatePhoto(
                                  c.photoUrl,
                                  label: c.name,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: _t(
                                        14,
                                        weight: FontWeight.w700,
                                        color: _navy,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'DOB: 30/03/2009',
                                      style: _t(
                                        12,
                                        color: const Color(0xFF475569),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Gender: ${c.gender}',
                                      style: _t(
                                        12,
                                        color: const Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 14),
                            padding: const EdgeInsets.only(top: 8),
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                            ),
                            child: Text(
                              'XXXX XXXX 8921',
                              textAlign: TextAlign.center,
                              style: _t(
                                15,
                                weight: FontWeight.w800,
                                color: _navy,
                                ls: 2,
                                family: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ]),
            _foot([_cancelBtn(ctx, 'Close Document Preview')]),
          ],
        );
      },
    );
  }

  void _openFullApp() {
    Widget col(String l, String v) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l, style: _t(10.5, color: _g500)),
          const SizedBox(height: 1),
          Text(v, style: _t(12, weight: FontWeight.w700)),
        ],
      ),
    );
    Widget sec(String h, InlineSpan body) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          h,
          style: _t(
            13,
            weight: FontWeight.w700,
            color: const Color(0xFF1F2937),
          ),
        ),
        const SizedBox(height: 8),
        Text.rich(
          body,
          style: _t(12.5, color: const Color(0xFF374151), height: 1.45),
        ),
      ],
    );
    const b = TextStyle(fontWeight: FontWeight.w700);
    showAssignedModal<void>(
      context,
      label: 'Student Full Application Dossier',
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _plainHead(
              ctx,
              'Student Full Application Dossier',
              '${c.name} · ${c.applicationNo}',
            ),
            _modalBody([
              Column(
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: col(
                            '12th Score',
                            '${c.twelfthScore} (${c.percentage})',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: col(
                            'First Graduate',
                            c.firstGraduate ? 'Yes' : 'No',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: col('Annual Family Income', c.annualIncome),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: col('Ration Card Type', c.rationCardType),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              sec(
                'Aspirations & Goals',
                TextSpan(
                  children: [
                    const TextSpan(text: 'Candidate aims to pursue '),
                    TextSpan(text: c.desiredCourse, style: b),
                    const TextSpan(
                      text:
                          '. Highly motivated first-generation learner with exemplary discipline and school recommendation.',
                    ),
                  ],
                ),
              ),
              sec(
                'Parent Details',
                TextSpan(
                  children: [
                    const TextSpan(text: 'Parent: '),
                    TextSpan(text: c.parentName, style: b),
                    TextSpan(
                      text:
                          ' (${c.parentOccupation}). Contact: ${c.parentPhone}.',
                    ),
                  ],
                ),
              ),
            ]),
            _foot([_cancelBtn(ctx, 'Close Application')]),
          ],
        );
      },
    );
  }

  void _openFamilyDoc(FamilyDoc d) {
    showAssignedModal<void>(
      context,
      label: d.title,
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _plainHead(ctx, d.title, '${d.docType} · Doc No: ${d.docNumber}'),
            _modalBody([
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  border: Border.all(
                    color: const Color(0xFFCBD5E1),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.only(bottom: 10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Color(0xFFE2E8F0),
                            width: 1.5,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.issuedBy,
                                  style: _t(
                                    13,
                                    weight: FontWeight.w800,
                                    color: _navy,
                                  ),
                                ),
                                Text(
                                  'Issued: ${d.issuedDate} · Primary Holder: ${d.holderName}',
                                  style: _t(11, color: _slate),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _pill(
                            'Govt. Verified',
                            'CheckCircle2',
                            const Color(0xFFFEF9C3),
                            const Color(0xFF15803D),
                            size: 10.5,
                            border: const Color(0xFFFEF08A),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < d.details.length; i++)
                            CustomPaint(
                              foregroundPainter: i < d.details.length - 1
                                  ? _DashedBottom()
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${d.details[i].$1}:',
                                      style: _t(12, color: _slate),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        d.details[i].$2,
                                        textAlign: TextAlign.right,
                                        style: _t(
                                          12,
                                          weight: FontWeight.w700,
                                          color: _navy,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ]),
            _foot([_cancelBtn(ctx, 'Close Document')]),
          ],
        );
      },
    );
  }

  void _openMarksheet(GradeInfo g, {bool fromDetail = false}) {
    final board = fromDetail
        ? 'Tamil Nadu Board of Secondary & Higher Secondary Education'
        : g.grade == '10th'
        ? 'Tamil Nadu Board of Secondary Education'
        : 'Tamil Nadu Board of Higher Secondary Education';
    showAssignedModal<void>(
      context,
      label: '${g.grade} Standard Official Marksheet',
      maxWidth: 620,
      builder: (ctx) => _MarksheetSheet(owner: this, g: g, board: board),
    );
  }
}

class _DashedBottom extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, size.height - 0.5),
        Offset(x + 3, size.height - 0.5),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({
    required this.color,
    required this.radius,
    required this.width,
    this.dash = 6,
    this.gapLen = 4,
  });
  final Color color;
  final double radius, width, dash, gapLen;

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
      for (double d = 0; d < m.length; d += dash + gapLen) {
        canvas.drawPath(m.extractPath(d, d + dash), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRect old) => false;
}

/// `.ma-assigned-alert-success`
class SuccessAlert extends StatelessWidget {
  const SuccessAlert({super.key, required this.text, required this.onDismiss});
  final String text;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFECFDF5),
      border: Border.all(color: const Color(0xFFA7F3D0)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Lucide('CheckCircle2', size: 16, color: Color(0xFF065F46)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: _t(
              12.5,
              weight: FontWeight.w600,
              color: const Color(0xFF065F46),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Dismiss',
          child: GestureDetector(
            onTap: onDismiss,
            child: const Lucide('X', size: 14, color: Color(0xFF047857)),
          ),
        ),
      ],
    ),
  );
}

/// Fixed bottom bar: "Back" + "Proceed to Physical Verification".
class SvBottomBar extends StatelessWidget {
  const SvBottomBar({super.key, required this.onBack, required this.onProceed});
  final VoidCallback onBack, onProceed;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      14,
      10,
      14,
      10 + MediaQuery.paddingOf(context).bottom,
    ),
    decoration: BoxDecoration(
      color: Colors.white,
      border: const Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      boxShadow: [cssShadow(0, -4, 14, rgba(0, 0, 0, 0.08))],
    ),
    child: Row(
      children: [
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            onPressed: onBack,
            icon: const Lucide('ArrowLeft', size: 16, color: _ink),
            label: Text('Back', style: _t(13.5, weight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: _ink, width: 1.5),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: MqColors.yellow,
              borderRadius: BorderRadius.circular(9999),
              boxShadow: [cssShadow(0, 3, 10, rgba(254, 200, 2, 0.35))],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onProceed,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        'Proceed to Physical Verification',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _t(13.5, weight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Lucide('ArrowRight', size: 16, color: _ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _MarksheetSheet extends StatefulWidget {
  const _MarksheetSheet({
    required this.owner,
    required this.g,
    required this.board,
  });
  final StudentVerificationDetailState owner;
  final GradeInfo g;
  final String board;

  @override
  State<_MarksheetSheet> createState() => _MarksheetSheetState();
}

class _MarksheetSheetState extends State<_MarksheetSheet> {
  final _paperKey = GlobalKey();
  bool _busy = false;

  /// Renders the on-screen certificate into a single-page A4 PDF.
  Future<Uint8List> _pdfBytes() async {
    final boundary =
        _paperKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final doc = pw.Document(
      title: '${widget.g.grade} Standard Official Marksheet',
      author: 'Maatram Foundation',
    );
    final img = pw.MemoryImage(png!.buffer.asUint8List());
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Center(child: pw.Image(img, fit: pw.BoxFit.contain)),
      ),
    );
    return doc.save();
  }

  String get _fileName =>
      '${widget.owner.c.name.replaceAll(RegExp(r'\s+'), '_')}_${widget.g.grade}_Marksheet.pdf';

  Future<void> _run(
    Future<void> Function(Uint8List bytes) action,
    String successMsg,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _pdfBytes();
      await action(bytes);
      widget.owner._showToast(successMsg);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not prepare the marksheet PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.owner;
    final c = o.c;
    final g = widget.g;
    const blue = Color(0xFF1E3A8A);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: const BoxDecoration(
            color: Color(0xFFFAFAFA),
            border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF08A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Lucide(
                    'Award',
                    size: 20,
                    strokeWidth: 2.4,
                    color: Color(0xFF854D0E),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${g.grade} Standard Official Marksheet',
                      style: _t(15, weight: FontWeight.w800),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${c.name} · Roll No: '),
                          TextSpan(
                            text: g.hallTicketNo,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: ' · Passing Year: ${g.passingYear}'),
                        ],
                      ),
                      style: _t(12, color: _slate),
                    ),
                  ],
                ),
              ),
              o._closeBtn(context),
            ],
          ),
        ),
        Flexible(
          child: Container(
            color: _border,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: RepaintBoundary(key: _paperKey, child: _paper(c, g, blue)),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFFFAFAFA),
            border: Border(top: BorderSide(color: Color(0xFFF3F4F6))),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            (b) => Printing.sharePdf(
                              bytes: b,
                              filename: _fileName,
                            ),
                            '${g.grade} official marksheet downloaded successfully.',
                          ),
                    icon: const Lucide(
                      'Download',
                      size: 14,
                      color: Colors.white,
                    ),
                    label: Text(
                      'Download PDF',
                      style: _t(
                        12,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _navy,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            (b) => Printing.layoutPdf(
                              onLayout: (_) async => b,
                              name: _fileName,
                            ),
                            '${g.grade} official marksheet sent to the printer.',
                          ),
                    icon: const Lucide(
                      'Printer',
                      size: 14,
                      color: Color(0xFF334155),
                    ),
                    label: Text(
                      'Print',
                      style: _t(
                        12,
                        weight: FontWeight.w600,
                        color: const Color(0xFF334155),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFF8FAFC),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: 150,
                child: Row(
                  children: [o._cancelBtn(context, 'Close Marksheet')],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _crestSvg =
      '<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">'
      '<circle cx="50" cy="50" r="47" fill="#FEFDF5" stroke="#1E3A8A" stroke-width="3"/>'
      '<circle cx="50" cy="50" r="42" fill="none" stroke="#CA8A04" stroke-width="1.5" stroke-dasharray="3 2"/>'
      '<path d="M50 14 L55 22 L53 22 L57 32 L54 32 L60 48 L40 48 L46 32 L43 32 L47 22 L45 22 Z" fill="#1E3A8A"/>'
      '<rect x="42" y="48" width="16" height="24" fill="#1E3A8A"/><rect x="47" y="56" width="6" height="16" fill="#FEFDF5"/>'
      '<path d="M30 76 Q50 68 70 76" stroke="#CA8A04" stroke-width="3" fill="none"/><circle cx="50" cy="74" r="5" fill="#1E3A8A"/>'
      '<path d="M22 50 A28 28 0 0 1 78 50" stroke="#1E3A8A" stroke-width="1" fill="none"/></svg>';

  Widget _paper(Candidate c, GradeInfo g, Color blue) {
    final (certTamil, certName, code) = switch (g.grade) {
      '10th' => (
        'இடைநிலைக் கல்வி இறுதி வகுப்புச் சான்றிதழ்',
        'SECONDARY SCHOOL LEAVING CERTIFICATE (SSLC) - X STANDARD',
        'SSLC',
      ),
      '11th' => (
        'மேல்நிலைப் முதலாம் ஆண்டுத் தேர்வு',
        'HIGHER SECONDARY FIRST YEAR (+1) EXAMINATION - XI STANDARD',
        'HSC1',
      ),
      _ => (
        'மேல்நிலைப் பள்ளி இரண்டாம் ஆண்டுத் தேர்வு',
        'HIGHER SECONDARY SECOND YEAR (+2 HSC) EXAMINATION - XII STANDARD',
        'HSC2',
      ),
    };
    final stream = g.groupName.isNotEmpty
        ? g.groupName
        : (g.grade == '10th'
              ? 'General SSLC Academic Stream'
              : 'Commerce Stream');
    Widget field(String l, String v, {TextStyle? vs}) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$l ',
            style: const TextStyle(color: _slate),
          ),
          TextSpan(
            text: v,
            style:
                vs ??
                const TextStyle(color: _navy, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      style: _t(11, color: _navy),
    );
    const cols = [0.38, 0.14, 0.16, 0.22, 0.10];
    Widget cell(
      int i,
      Widget child, {
      Alignment align = Alignment.centerLeft,
    }) => Expanded(
      flex: (cols[i] * 100).round(),
      child: Align(alignment: align, child: child),
    );
    Widget passTag({bool grand = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: grand ? const Color(0xFF15803D) : const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'PASS',
        style: _t(
          9.5,
          weight: grand ? FontWeight.w900 : FontWeight.w800,
          color: grand ? Colors.white : const Color(0xFF15803D),
        ),
      ),
    );
    Widget rPill(
      List<Widget> children, {
      Color bg = const Color(0xFFF8FAFC),
      Color border = const Color(0xFFCBD5E1),
    }) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEF8),
        border: Border.all(color: blue, width: 2),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [cssShadow(0, 4, 18, rgba(15, 23, 42, 0.08))],
      ),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFEF8),
          border: Border.all(color: const Color(0xFFCA8A04), width: 1.5),
        ),
        clipBehavior: Clip.hardEdge,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Transform.rotate(
                    angle: -25 * 3.1415926535 / 180,
                    child: Text(
                      'TN DGE',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: _t(
                        64,
                        weight: FontWeight.w900,
                        color: rgba(30, 58, 138, 0.04),
                        ls: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.only(bottom: 8),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: blue, width: 1.5),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SvgPicture.string(
                          _crestSvg,
                          width: 46,
                          height: 46,
                          semanticsLabel: 'Government of Tamil Nadu Seal',
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            children: [
                              const Text(
                                'தமிழ்நாடு அரசு · அரசுத் தேர்வுகள் இயக்ககம்',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E3A8A),
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'GOVERNMENT OF TAMIL NADU',
                                textAlign: TextAlign.center,
                                style: _t(
                                  13,
                                  weight: FontWeight.w900,
                                  color: blue,
                                  ls: 0.8,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                'DEPARTMENT OF GOVERNMENT EXAMINATIONS, CHENNAI - 600 006',
                                textAlign: TextAlign.center,
                                style: _t(
                                  9.5,
                                  weight: FontWeight.w600,
                                  color: const Color(0xFF475569),
                                  ls: 0.2,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  border: Border.all(
                                    color: const Color(0xFFFCD34D),
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      certTamil,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF92400E),
                                      ),
                                    ),
                                    Text(
                                      certName,
                                      textAlign: TextAlign.center,
                                      style: _t(
                                        11,
                                        weight: FontWeight.w900,
                                        color: const Color(0xFF78350F),
                                        ls: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        Flexible(
                          child: field(
                            'CERTIFICATE NO:',
                            'TN/$code/${g.passingYear}/${g.hallTicketNo}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        field('SESSION:', 'MARCH ${g.passingYear}'),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 64,
                          height: 78,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              candidatePhoto(c.photoUrl, label: c.name),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  color: rgba(30, 58, 138, 0.88),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'VERIFIED',
                                    textAlign: TextAlign.center,
                                    style: _t(
                                      8,
                                      weight: FontWeight.w900,
                                      color: Colors.white,
                                      ls: 1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _paperGap([
                              _two(
                                field(
                                  'Candidate Name:',
                                  c.name.toUpperCase(),
                                  vs: _t(
                                    13.5,
                                    weight: FontWeight.w700,
                                    color: _navy,
                                  ),
                                ),
                                field(
                                  'Roll / Reg No:',
                                  g.hallTicketNo,
                                  vs: _t(
                                    11,
                                    weight: FontWeight.w700,
                                    color: _navy,
                                    family: 'monospace',
                                    ls: 0.8,
                                  ),
                                ),
                              ),
                              _two(
                                field('Date of Birth:', '30-03-2009'),
                                field(
                                  'Medium of Instruction:',
                                  GradeInfo.medium,
                                ),
                              ),
                              field('School:', g.schoolName),
                              field('Stream / Course:', stream),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: blue, width: 1.5),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Container(
                          color: blue,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              for (final (i, h, al) in const [
                                (0, 'SUBJECT', Alignment.centerLeft),
                                (1, 'MAX MARKS', Alignment.center),
                                (2, 'MARKS OBTAINED', Alignment.center),
                                (3, 'IN WORDS', Alignment.centerLeft),
                                (4, 'RESULT', Alignment.center),
                              ])
                                cell(
                                  i,
                                  Text(
                                    h,
                                    textAlign: al == Alignment.center
                                        ? TextAlign.center
                                        : TextAlign.left,
                                    style: _t(
                                      10,
                                      weight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  align: al,
                                ),
                            ],
                          ),
                        ),
                        for (var i = 0; i < g.subjects.length; i++)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                            ),
                            child: Row(
                              children: [
                                cell(
                                  0,
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _border,
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                        ),
                                        child: Text(
                                          '00${i + 1}',
                                          style: _t(
                                            9.5,
                                            color: _slate,
                                            family: 'monospace',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          g.subjects[i].name.toUpperCase(),
                                          style: _t(
                                            11,
                                            weight: FontWeight.w600,
                                            color: const Color(0xFF1E293B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                cell(
                                  1,
                                  Text(
                                    '${g.subjects[i].total}',
                                    style: _t(
                                      11,
                                      weight: FontWeight.w600,
                                      color: const Color(0xFF1E293B),
                                    ),
                                  ),
                                  align: Alignment.center,
                                ),
                                cell(
                                  2,
                                  Text(
                                    '${g.subjects[i].obtained}'.padLeft(3, '0'),
                                    style: _t(
                                      11,
                                      weight: FontWeight.w800,
                                      color: _navy,
                                    ),
                                  ),
                                  align: Alignment.center,
                                ),
                                cell(
                                  3,
                                  Text(
                                    numberToEnglishWords(
                                      g.subjects[i].obtained,
                                    ),
                                    style: _t(
                                      10,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFF475569),
                                      ls: 0.2,
                                    ),
                                  ),
                                ),
                                cell(4, passTag(), align: Alignment.center),
                              ],
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF9C3),
                            border: Border(
                              top: BorderSide(color: blue, width: 2),
                            ),
                          ),
                          child: Row(
                            children: [
                              cell(
                                0,
                                Text(
                                  'GRAND TOTAL',
                                  style: _t(
                                    11,
                                    weight: FontWeight.w800,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                              cell(
                                1,
                                Text(
                                  '${g.totalMarks}',
                                  style: _t(
                                    11,
                                    weight: FontWeight.w800,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                                align: Alignment.center,
                              ),
                              cell(
                                2,
                                Text(
                                  '${g.obtainedMarks}',
                                  style: _t(
                                    13,
                                    weight: FontWeight.w900,
                                    color: blue,
                                  ),
                                ),
                                align: Alignment.center,
                              ),
                              cell(
                                3,
                                Text(
                                  numberToEnglishWords(g.obtainedMarks),
                                  style: _t(
                                    10,
                                    weight: FontWeight.w800,
                                    color: const Color(0xFF475569),
                                    ls: 0.2,
                                  ),
                                ),
                              ),
                              cell(
                                4,
                                passTag(grand: true),
                                align: Alignment.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        rPill([
                          Text(
                            'Percentage:',
                            style: _t(11, color: const Color(0xFF334155)),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            g.percentage,
                            style: _t(
                              11,
                              weight: FontWeight.w700,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        ]),
                        if (g.cutoffMark.isNotEmpty)
                          rPill(
                            bg: const Color(0xFFEFF6FF),
                            border: const Color(0xFF93C5FD),
                            [
                              Text(
                                'Cut-off Score:',
                                style: _t(
                                  11,
                                  weight: FontWeight.w800,
                                  color: const Color(0xFF1E40AF),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${g.cutoffMark} / 100',
                                style: _t(
                                  11,
                                  weight: FontWeight.w800,
                                  color: const Color(0xFF1E40AF),
                                ),
                              ),
                            ],
                          ),
                        rPill(
                          bg: const Color(0xFFECFDF5),
                          border: const Color(0xFF86EFAC),
                          [
                            const Lucide(
                              'CheckCircle2',
                              size: 13,
                              strokeWidth: 2.8,
                              color: Color(0xFF065F46),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'FIRST CLASS WITH DISTINCTION',
                              style: _t(
                                11,
                                weight: FontWeight.w800,
                                color: const Color(0xFF065F46),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  CustomPaint(
                    painter: _DashedTop(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Lucide(
                                  'QrCode',
                                  size: 42,
                                  strokeWidth: 1.8,
                                  color: blue,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'DGE DIGITAL VERIFIED',
                                    style: _t(
                                      10,
                                      weight: FontWeight.w700,
                                      color: blue,
                                    ),
                                  ),
                                  Text(
                                    'Scan or visit dge.tn.gov.in/verify',
                                    style: _t(
                                      9,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Transform.rotate(
                            angle: -6 * 3.1415926535 / 180,
                            child: CustomPaint(
                              foregroundPainter: _DashedRRect(
                                color: const Color(0xFFDC2626),
                                radius: 33,
                                width: 2,
                                dash: 4,
                                gapLen: 3,
                              ),
                              child: Container(
                                width: 66,
                                height: 66,
                                decoration: BoxDecoration(
                                  color: rgba(254, 242, 242, 0.4),
                                  shape: BoxShape.circle,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'GOVT. OF TAMIL NADU',
                                      style: _t(
                                        6,
                                        weight: FontWeight.w900,
                                        color: const Color(0xFFDC2626),
                                        ls: 0.3,
                                      ),
                                    ),
                                    Text(
                                      '★ VERIFIED ★',
                                      style: _t(
                                        7,
                                        weight: FontWeight.w900,
                                        color: const Color(0xFFDC2626),
                                        ls: 0.5,
                                      ),
                                    ),
                                    Text(
                                      'DGE EXAMINATIONS',
                                      style: _t(
                                        5.5,
                                        weight: FontWeight.w800,
                                        color: const Color(0xFFDC2626),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 100,
                                margin: const EdgeInsets.only(bottom: 2),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: _slate),
                                  ),
                                ),
                                child: Text(
                                  'K. Mahendran',
                                  textAlign: TextAlign.center,
                                  style: _t(
                                    16,
                                    weight: FontWeight.w700,
                                    color: blue,
                                    italic: true,
                                  ),
                                ),
                              ),
                              Text(
                                'Member Secretary',
                                style: _t(
                                  9,
                                  weight: FontWeight.w800,
                                  color: _navy,
                                ),
                              ),
                              Text(
                                'Board of Secondary & Higher Secondary Exams',
                                style: _t(8, color: _slate),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.only(top: 6),
                    margin: const EdgeInsets.only(top: 6),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '||| | |||| | || |||| | ||| ||||| || |||| | ||| |||| | || ||||',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: _t(
                            12,
                            color: const Color(0xFF1E293B),
                            ls: 3,
                            family: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'TN-SECURE-DOC-${g.grade}-${g.hallTicketNo}-${g.passingYear} · ORIGINAL CERTIFICATE AUTHENTICATED',
                          textAlign: TextAlign.center,
                          style: _t(8.5, color: _slate, family: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _two(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 8),
      Expanded(child: b),
    ],
  );
  List<Widget> _paperGap(List<Widget> w) => [
    for (var i = 0; i < w.length; i++) ...[
      if (i > 0) const SizedBox(height: 4),
      w[i],
    ],
  ];
}

class _DashedTop extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + 3, 0.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

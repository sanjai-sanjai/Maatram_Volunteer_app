import 'mock_data.dart';

/// Port of `Candidate` from `src/data/assigned-students-mock.ts`.
class Candidate {
  const Candidate({
    required this.id,
    required this.applicationNo,
    required this.name,
    required this.gender,
    required this.age,
    required this.school,
    required this.twelfthScore,
    required this.percentage,
    required this.desiredCourse,
    required this.firstGraduate,
    required this.phone,
    required this.parentName,
    required this.parentPhone,
    required this.parentOccupation,
    required this.annualIncome,
    required this.rationCardType,
    required this.location,
    required this.address,
    required this.distanceKm,
    required this.status,
    required this.dateLabel,
    required this.dateValue,
    required this.photoUrl,
    this.verifiedAt,
    this.verifiedBy,
    this.verifiedNotes,
    this.proofPhotoUrl,
  });

  final String id,
      applicationNo,
      name,
      gender,
      school,
      twelfthScore,
      percentage,
      desiredCourse;
  final int age;
  final bool firstGraduate;
  final String phone,
      parentName,
      parentPhone,
      parentOccupation,
      annualIncome,
      rationCardType,
      location,
      address;
  final num distanceKm;

  /// One of: Assigned, Visit Scheduled, In Progress, Submitted, Revisit Required.
  final String status;
  final String dateLabel, dateValue, photoUrl;
  final String? verifiedAt, verifiedBy, verifiedNotes;

  /// Either a web asset URL (`/assets/...`) or a captured file path.
  final String? proofPhotoUrl;

  factory Candidate.fromJson(Json j) => Candidate(
    id: j['id'] as String,
    applicationNo: j['applicationNo'] as String,
    name: j['name'] as String,
    gender: j['gender'] as String,
    age: (j['age'] as num).toInt(),
    school: j['school'] as String,
    twelfthScore: j['twelfthScore'] as String,
    percentage: j['percentage'] as String,
    desiredCourse: j['desiredCourse'] as String,
    firstGraduate: j['firstGraduate'] as bool,
    phone: j['phone'] as String,
    parentName: j['parentName'] as String,
    parentPhone: j['parentPhone'] as String,
    parentOccupation: j['parentOccupation'] as String,
    annualIncome: j['annualIncome'] as String,
    rationCardType: j['rationCardType'] as String,
    location: j['location'] as String,
    address: j['address'] as String,
    distanceKm: j['distanceKm'] as num,
    status: j['status'] as String,
    dateLabel: j['dateLabel'] as String,
    dateValue: j['dateValue'] as String,
    photoUrl: j['photoUrl'] as String,
    verifiedAt: j['verifiedAt'] as String?,
    verifiedBy: j['verifiedBy'] as String?,
    verifiedNotes: j['verifiedNotes'] as String?,
    proofPhotoUrl: j['proofPhotoUrl'] as String?,
  );

  Candidate copyWith({
    String? status,
    String? dateLabel,
    String? dateValue,
    String? verifiedAt,
    String? verifiedBy,
    String? verifiedNotes,
    String? proofPhotoUrl,
  }) => Candidate(
    id: id,
    applicationNo: applicationNo,
    name: name,
    gender: gender,
    age: age,
    school: school,
    twelfthScore: twelfthScore,
    percentage: percentage,
    desiredCourse: desiredCourse,
    firstGraduate: firstGraduate,
    phone: phone,
    parentName: parentName,
    parentPhone: parentPhone,
    parentOccupation: parentOccupation,
    annualIncome: annualIncome,
    rationCardType: rationCardType,
    location: location,
    address: address,
    distanceKm: distanceKm,
    status: status ?? this.status,
    dateLabel: dateLabel ?? this.dateLabel,
    dateValue: dateValue ?? this.dateValue,
    photoUrl: photoUrl,
    verifiedAt: verifiedAt ?? this.verifiedAt,
    verifiedBy: verifiedBy ?? this.verifiedBy,
    verifiedNotes: verifiedNotes ?? this.verifiedNotes,
    proofPhotoUrl: proofPhotoUrl ?? this.proofPhotoUrl,
  );

  static List<Candidate> initial() => [
    for (final j
        in (MockData.I.assigned['initialAssignedCandidates'] as List)
            .cast<Json>())
      Candidate.fromJson(j),
  ];

  /// `AssignedStudentsView` "Pending" filter bucket.
  bool get isPending =>
      status == 'Assigned' ||
      status == 'Visit Scheduled' ||
      status == 'Revisit Required';

  /// Search match used by the assigned list (name, application no, location, phone).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        applicationNo.toLowerCase().contains(q) ||
        location.toLowerCase().contains(q) ||
        phone.toLowerCase().contains(q);
  }
}

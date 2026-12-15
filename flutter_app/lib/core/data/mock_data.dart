import 'dart:convert';

import 'package:flutter/services.dart';

typedef Json = Map<String, dynamic>;

/// The data behind every screen. [sample] is the bundled demo shown when signed
/// out; after sign-in `Live` (core/backend/live.dart) sets [I] to the account's
/// real data in the same shape.
class MockData {
  MockData._(
    this.mock,
    this.admin,
    this.community,
    this.volunteers,
    this.assigned,
  );

  /// What the screens show now.
  static late MockData I;

  /// The bundled demo data.
  static late MockData sample;

  final Json mock;
  final Json admin;
  final Json community;
  final Json volunteers;
  final Json assigned;

  static Future<MockData> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    Future<Json> read(String n) async =>
        jsonDecode(await b.loadString('assets/data/$n.json')) as Json;
    I = MockData._(
      await read('mock'),
      await read('admin-mock'),
      await read('admin-community-mock'),
      await read('volunteers-mock'),
      await read('assigned-students-mock'),
    );
    return sample = I;
  }

  factory MockData.of(
    Json mock,
    Json admin,
    Json community,
    Json volunteers,
    Json assigned,
  ) => MockData._(mock, admin, community, volunteers, assigned);

  /// Test helper.
  static MockData fromMaps(
    Json mock,
    Json admin,
    Json community,
    Json volunteers,
    Json assigned,
  ) => sample = I = MockData._(mock, admin, community, volunteers, assigned);

  Json get student => mock['mockStudent'] as Json;
  Json get dashboard => mock['mockDashboard'] as Json;
  Json get impactArena => mock['impactArena'] as Json;
  List<Json> get opportunities => _list(mock['mockOpportunities']);
  List<Json> get additionalOpportunities =>
      _list(mock['additionalOpportunities']);
  List<Json> get additionalCommunities => _list(mock['additionalCommunities']);
  Json get fairTurn => mock['fairTurn'] as Json;
  List<Json> get trustLevels => _list(mock['trustLevels']);
  Json get myTrust => mock['myTrust'] as Json;
  Json get attendanceMock => mock['attendanceMock'] as Json;
  List<Json> get eventGuide => _list(mock['eventGuide']);
}

List<Json> _list(Object? v) => (v as List).cast<Json>();
List<Json> jsonList(Object? v) => v == null ? const [] : _list(v);

// ---------------------------------------------------------------------------
// Business rules ported from src/data/mock.ts
// ---------------------------------------------------------------------------

enum ImpactPeriod { weekly, monthly, allTime }

extension ImpactPeriodLabel on ImpactPeriod {
  String get label => switch (this) {
    ImpactPeriod.weekly => 'Weekly',
    ImpactPeriod.monthly => 'Monthly',
    ImpactPeriod.allTime => 'All Time',
  };
}

num impactHours(Json contributor, ImpactPeriod period) => switch (period) {
  ImpactPeriod.weekly => contributor['weekly'] as num,
  ImpactPeriod.allTime => contributor['allTime'] as num,
  ImpactPeriod.monthly => contributor['hours'] as num,
};

/// Number of waitlisted volunteers ahead of me (credits >= mine).
int queueAhead(String id, num myCredits) {
  final w = (MockData.I.fairTurn['waitlists'] as Json)[id];
  if (w == null) return 0;
  return jsonList(w).where((v) => (v['credits'] as num) >= myCredits).length;
}

bool canConfirmRegistration(List<bool> checks) =>
    checks.length == 4 && checks.every((c) => c);

bool isWithinAttendanceRadius(num distance, num radius) => distance <= radius;

class FundRequestDraft {
  FundRequestDraft({
    this.title = '',
    this.description = '',
    this.amount = '',
    this.category = '',
    this.payment = 'UPI',
    this.reference = '',
    this.bankAccount = '',
    this.ifsc = '',
    List<String>? files,
  }) : files = files ?? [];

  String title;
  String description;
  String amount;
  String category;
  String payment;
  String reference;
  String bankAccount;
  String ifsc;
  List<String> files;

  /// Contents of [files] by name, needed to upload them.
  final Map<String, Uint8List> bytes = {};
}

List<String> validateFundRequest(FundRequestDraft d) {
  final errors = <String>[];
  if (d.title.isEmpty) errors.add('Select an expense title.');
  if (d.description.trim().isEmpty) errors.add('Enter an expense description.');
  final amt = num.tryParse(d.amount.trim().isEmpty ? 'x' : d.amount.trim());
  if (amt == null || !amt.isFinite || amt <= 0) {
    errors.add('Enter a valid amount greater than zero.');
  }
  if (d.category.isEmpty) errors.add('Select an expense category.');
  if (d.files.isEmpty) errors.add('Attach at least one bill or proof.');
  if (d.payment == 'UPI' && !RegExp(r'^[\w.-]+@[\w]+$').hasMatch(d.reference)) {
    errors.add('Enter a valid UPI ID.');
  }
  if (d.payment == 'Bank Account' &&
      (!RegExp(r'^\d{9,18}$').hasMatch(d.bankAccount) ||
          !RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(d.ifsc))) {
    errors.add('Enter valid bank account and IFSC details.');
  }
  return errors;
}

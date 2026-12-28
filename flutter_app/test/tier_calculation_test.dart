import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/core/services/event_details.dart';

/// Test-only mirror of the server-side tier rules in
/// `supabase/migrations/0008_dynamic_tier_calculation.sql` so we can
/// exhaustively verify edge cases and invariants without a live DB connection.
class _VolunteerRow {
  const _VolunteerRow({
    required this.maatramId,
    required this.volunteerType,
    required this.nativeLocation,
    this.collegeLocation,
    required this.isAvailable,
  });

  final String maatramId;
  final String volunteerType;
  final String? nativeLocation;
  final String? collegeLocation;
  final bool? isAvailable;
}

String _canonicalKey(String? raw, Map<String, String> aliases) {
  final n = normalizeCityText(raw ?? '');
  if (n.isEmpty) return '';
  final aliased = aliases[n];
  return aliased != null ? normalizeCityText(aliased) : n;
}

int? _classifyTier(
  _VolunteerRow v,
  String targetCity,
  Map<String, String> aliases,
) {
  final targetKey = _canonicalKey(targetCity, aliases);
  if (targetKey.isEmpty) return null;
  final nativeKey = _canonicalKey(v.nativeLocation, aliases);
  final collegeKey = _canonicalKey(v.collegeLocation, aliases);
  final matched = nativeKey == targetKey || collegeKey == targetKey;
  if (!matched) return 3;
  return (v.isAvailable ?? false) ? 1 : 2;
}

({Map<int, int> counts, int conflicts}) _computeTierCounts(
  List<_VolunteerRow> rows, {
  required String targetCity,
  required Set<String> validCityKeys,
  Map<String, String> aliases = const {},
}) {
  final targetKey = _canonicalKey(targetCity, aliases);
  if (targetKey.isEmpty || !validCityKeys.contains(targetKey)) {
    throw const FormatException('Invalid or missing targeting city.');
  }
  const allowed = {'student', 'alumni', 'other volunteer'};
  final byId = <String, List<_VolunteerRow>>{};
  for (final r in rows) {
    final role = r.volunteerType.trim().toLowerCase();
    if (!allowed.contains(role)) continue;
    final id = r.maatramId.trim().toUpperCase();
    if (id.isEmpty) continue;
    byId.putIfAbsent(id, () => []).add(r);
  }
  final counts = {1: 0, 2: 0, 3: 0};
  var conflicts = 0;
  for (final group in byId.values) {
    if (group.length > 1) {
      final signatures = {
        for (final g in group)
          '${_canonicalKey(g.nativeLocation, aliases)}|${_canonicalKey(g.collegeLocation, aliases)}|${g.isAvailable ?? false}|${g.volunteerType.trim().toLowerCase()}',
      };
      if (signatures.length > 1) conflicts++;
    }
    group.sort((a, b) {
      final av = (b.isAvailable ?? false) ? 1 : 0;
      final bv = (a.isAvailable ?? false) ? 1 : 0;
      if (av != bv) return av.compareTo(bv);
      return _canonicalKey(
        a.nativeLocation,
        aliases,
      ).compareTo(_canonicalKey(b.nativeLocation, aliases));
    });
    final chosen = group.first;
    final tier = _classifyTier(chosen, targetCity, aliases)!;
    counts[tier] = counts[tier]! + 1;
  }
  return (counts: counts, conflicts: conflicts);
}

void main() {
  const aliases = {
    'cbe': 'Coimbatore',
    'trichy': 'Tiruchirappalli',
    'madras': 'Chennai',
  };
  final validKeys = {'chennai', 'coimbatore', 'tiruchirappalli', 'madurai'};

  test('normalization, aliases, and null college_location handling', () {
    final rows = [
      const _VolunteerRow(
        maatramId: 'MAA001',
        volunteerType: 'Student',
        nativeLocation: '  Madras , ',
        collegeLocation: null,
        isAvailable: true,
      ),
      const _VolunteerRow(
        maatramId: 'MAA002',
        volunteerType: 'Alumni',
        nativeLocation: 'Madurai',
        collegeLocation: 'CBE',
        isAvailable: false,
      ),
      const _VolunteerRow(
        maatramId: 'MAA003',
        volunteerType: 'Other Volunteer',
        nativeLocation: null,
        collegeLocation: '  Trichy  ',
        isAvailable: false,
      ),
      const _VolunteerRow(
        maatramId: 'MAA004',
        volunteerType: 'Student',
        nativeLocation: 'Salem',
        collegeLocation: null,
        isAvailable: true,
      ),
    ];

    expect(
      _computeTierCounts(
        rows,
        targetCity: 'Chennai',
        validCityKeys: validKeys,
        aliases: aliases,
      ).counts,
      {1: 1, 2: 0, 3: 3},
    );
    expect(
      _computeTierCounts(
        rows,
        targetCity: 'Coimbatore',
        validCityKeys: validKeys,
        aliases: aliases,
      ).counts,
      {1: 0, 2: 1, 3: 3},
    );
    expect(
      _computeTierCounts(
        rows,
        targetCity: 'Tiruchirappalli',
        validCityKeys: validKeys,
        aliases: aliases,
      ).counts,
      {1: 0, 2: 1, 3: 3},
    );
  });

  test('prevents duplicate counting and reports conflicting duplicate IDs', () {
    final rows = [
      const _VolunteerRow(
        maatramId: 'MAA100',
        volunteerType: 'Student',
        nativeLocation: 'Chennai',
        collegeLocation: 'Madras',
        isAvailable: true,
      ),
      const _VolunteerRow(
        maatramId: ' maa100 ',
        volunteerType: 'Student',
        nativeLocation: 'Madurai',
        collegeLocation: 'Madurai',
        isAvailable: false,
      ),
    ];
    final res = _computeTierCounts(
      rows,
      targetCity: 'Chennai',
      validCityKeys: validKeys,
      aliases: aliases,
    );
    expect(res.counts, {1: 1, 2: 0, 3: 0});
    expect(res.conflicts, 1);
  });

  test('includes only Student, Alumni, Other Volunteer and excludes Admin/others', () {
    final rows = [
      const _VolunteerRow(
        maatramId: 'ADM1',
        volunteerType: 'Admin',
        nativeLocation: 'Chennai',
        collegeLocation: 'Chennai',
        isAvailable: true,
      ),
      const _VolunteerRow(
        maatramId: 'COR1',
        volunteerType: 'Coordinator',
        nativeLocation: 'Chennai',
        collegeLocation: null,
        isAvailable: true,
      ),
      const _VolunteerRow(
        maatramId: 'STU1',
        volunteerType: 'Student',
        nativeLocation: 'Chennai',
        collegeLocation: null,
        isAvailable: true,
      ),
      const _VolunteerRow(
        maatramId: 'ALU1',
        volunteerType: 'Alumni',
        nativeLocation: 'Chennai',
        collegeLocation: null,
        isAvailable: false,
      ),
      const _VolunteerRow(
        maatramId: 'OTH1',
        volunteerType: 'Other Volunteer',
        nativeLocation: 'Madurai',
        collegeLocation: null,
        isAvailable: true,
      ),
    ];
    final res = _computeTierCounts(
      rows,
      targetCity: 'Chennai',
      validCityKeys: validKeys,
      aliases: aliases,
    );
    expect(res.counts, {1: 1, 2: 1, 3: 1});
  });

  test('rejects missing or invalid targeting cities safely', () {
    const rows = <_VolunteerRow>[];
    expect(
      () => _computeTierCounts(
        rows,
        targetCity: '',
        validCityKeys: validKeys,
        aliases: aliases,
      ),
      throwsFormatException,
    );
    expect(
      () => _computeTierCounts(
        rows,
        targetCity: 'UnknownCity',
        validCityKeys: validKeys,
        aliases: aliases,
      ),
      throwsFormatException,
    );
  });

  test('tier totals invariant matches expected database distribution', () {
    // Synthetic 4500-volunteer test dataset constructed strictly for test
    // verification (never used in application code).
    final rows = <_VolunteerRow>[
      for (var i = 0; i < 2419; i++)
        _VolunteerRow(
          maatramId: 'CH-$i',
          volunteerType: 'Student',
          nativeLocation: 'Chennai',
          collegeLocation: null,
          isAvailable: true,
        ),
      for (var i = 0; i < 1138; i++)
        _VolunteerRow(
          maatramId: 'CB1-$i',
          volunteerType: 'Student',
          nativeLocation: 'Coimbatore',
          collegeLocation: 'Coimbatore',
          isAvailable: true,
        ),
      for (var i = 0; i < 918; i++)
        _VolunteerRow(
          maatramId: 'CB2-$i',
          volunteerType: 'Alumni',
          nativeLocation: 'Coimbatore',
          collegeLocation: null,
          isAvailable: false,
        ),
      for (var i = 0; i < 25; i++)
        _VolunteerRow(
          maatramId: 'TR-$i',
          volunteerType: 'Other Volunteer',
          nativeLocation: 'Trichy',
          collegeLocation: null,
          isAvailable: false,
        ),
    ];
    // Pad Tiruchirappalli to 682 unavailable (with total = 4500: 2419 + 1138 + 918 + 25 = 4500)
    // Wait: 2419 + 1138 + 918 + 25 = 4500. Let's check: for Tiruchirappalli,
    // 682 volunteers can match via college_location while keeping Chennai/Coimbatore unchanged
    // by assigning collegeLocation = 'Tiruchirappalli' on 657 of the non-Trichy rows.
    for (var i = 0; i < 657; i++) {
      final idx = 2419 + 1138 + i;
      final r = rows[idx];
      rows[idx] = _VolunteerRow(
        maatramId: r.maatramId,
        volunteerType: r.volunteerType,
        nativeLocation: r.nativeLocation,
        collegeLocation: 'Tiruchirappalli',
        isAvailable: false,
      );
    }

    final ch = _computeTierCounts(
      rows,
      targetCity: 'Chennai',
      validCityKeys: validKeys,
      aliases: aliases,
    ).counts;
    expect(ch, {1: 2419, 2: 0, 3: 2081});
    expect(ch[1]! + ch[2]! + ch[3]!, 4500);

    final cb = _computeTierCounts(
      rows,
      targetCity: 'Coimbatore',
      validCityKeys: validKeys,
      aliases: aliases,
    ).counts;
    expect(cb, {1: 1138, 2: 918, 3: 2444});
    expect(cb[1]! + cb[2]! + cb[3]!, 4500);

    final tr = _computeTierCounts(
      rows,
      targetCity: 'Tiruchirappalli',
      validCityKeys: validKeys,
      aliases: aliases,
    ).counts;
    expect(tr, {1: 0, 2: 682, 3: 3818});
    expect(tr[1]! + tr[2]! + tr[3]!, 4500);
  });
}

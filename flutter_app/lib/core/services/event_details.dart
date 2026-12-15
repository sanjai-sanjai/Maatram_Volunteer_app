import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Turns what an admin types about an event (a date, times, a place) into the
/// exact values the database needs.

const monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatEventDate(DateTime d) =>
    '${monthNames[d.month - 1]} ${d.day.toString().padLeft(2, '0')}, ${d.year}';

String formatEventTime(int hour, int minute) =>
    '${hour % 12 == 0 ? 12 : hour % 12}:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';

/// "Nov 02, 2026" → a date, or null.
DateTime? parseEventDate(String s) {
  final m = RegExp(
    r'^\s*([A-Za-z]{3})[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4})\s*$',
  ).firstMatch(s);
  if (m == null) return null;
  final month = monthNames.indexWhere(
    (n) => n.toLowerCase() == m[1]!.toLowerCase(),
  );
  final day = int.parse(m[2]!);
  if (month < 0) return null;
  final d = DateTime(int.parse(m[3]!), month + 1, day);
  return d.day == day ? d : null; // rejects Feb 31
}

/// "9:30 AM" or "14:30" → (hour, minute), or null.
(int, int)? parseEventTime(String s) {
  final m = RegExp(
    r'^\s*(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?\s*$',
    caseSensitive: false,
  ).firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2] ?? '0');
  final half = m[3]?.toUpperCase();
  if (min > 59 || (half == null ? h > 23 : h < 1 || h > 12)) return null;
  if (half == 'PM' && h < 12) h += 12;
  if (half == 'AM' && h == 12) h = 0;
  return (h, min);
}

/// Events are in India, wherever the admin's phone is.
DateTime indiaTime(DateTime date, (int, int) time) => DateTime.utc(
  date.year,
  date.month,
  date.day,
  time.$1,
  time.$2,
).subtract(const Duration(hours: 5, minutes: 30));

/// "Nov 02, 2026" + "9:00 AM – 12:00 PM" → start and end, or null when
/// something is missing or the end is not after the start.
(DateTime, DateTime)? parseEventSpan(String date, String time) {
  final d = parseEventDate(date);
  final parts = time.split(RegExp(r'\s*[–—-]\s*'));
  if (d == null || parts.length != 2) return null;
  final a = parseEventTime(parts[0]), b = parseEventTime(parts[1]);
  if (a == null || b == null) return null;
  final from = indiaTime(d, a), to = indiaTime(d, b);
  return to.isAfter(from) ? (from, to) : null;
}

/// "13.1485° N, 80.2312° E" → coordinates, or null.
(double, double)? parseCoordinates(String s) {
  final n = RegExp(
    r'-?\d+(?:\.\d+)?',
  ).allMatches(s).map((m) => double.parse(m[0]!)).toList();
  if (n.length != 2 || n[0].abs() > 90 || n[1].abs() > 180) return null;
  return (n[0], n[1]);
}

/// Looks a place name up on OpenStreetMap. Only the place text is sent.
/// Returns null when it isn't found; throws when the service can't be reached.
Future<(double, double)?> findPlace(String place) async {
  final res = await http
      .get(
        Uri.https('nominatim.openstreetmap.org', '/search', {
          'format': 'json',
          'limit': '1',
          'countrycodes': 'in',
          'q': place,
        }),
        headers: {
          'Accept-Language': 'en',
          if (!kIsWeb) 'User-Agent': 'MaatramVolunteerQuest/1.0 (Flutter)',
        },
      )
      .timeout(const Duration(seconds: 10));
  if (res.statusCode != 200) {
    throw const FormatException(
      'The map service is busy. Please try again in a minute.',
    );
  }
  final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
  if (list.isEmpty) return null;
  final hit = list.first as Map<String, dynamic>;
  return (
    double.parse(hit['lat'] as String),
    double.parse(hit['lon'] as String),
  );
}

/// Tries the full address, then shorter versions of it ("City, State").
Future<(double, double)> locateEvent(String place) async {
  final parts = place.split(',').map((s) => s.trim()).toList();
  for (var i = 0; i < parts.length && i < 3; i++) {
    final hit = await findPlace(parts.sublist(i).join(', '));
    if (hit != null) return hit;
  }
  throw const FormatException(
    'This location was not found on the map. Check the spelling, or add the city and state.',
  );
}

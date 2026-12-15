/// [text] in the form the database uses, or null if it can't be a Maatram ID.
String? asMaatramId(String? text) {
  final t = (text ?? '').trim().toUpperCase();
  final id = RegExp(r'^(?=.*\d)[A-Z0-9][A-Z0-9 ._/#-]{1,39}$');
  return id.hasMatch(t) ? t : null;
}

/// The Maatram IDs that a QR code or typed text may stand for, best first.
///
/// A card can hold the ID ("MT4507"), only its number ("4507"), a link, JSON or
/// several lines of text, so nothing is certain until the database is asked.
/// `guesses` are numbers found anywhere in a text without a complete ID: they
/// count only if exactly one of them is a student.
({List<String> likely, List<String> guesses}) maatramIdsIn(String text) {
  final t = _decoded(text.trim()).toUpperCase();
  final likely = <String>{};
  // "MQ-2026-00101", "mq 2026 00101", "MT4507", "MT-4507", "MT: 4507"
  for (final m in RegExp(
    r'(?<![A-Z0-9])MQ[^A-Z0-9]{0,3}(\d{4})[^A-Z0-9]{0,3}(\d{5})(?!\d)',
  ).allMatches(t)) {
    likely.add('MQ-${m[1]}-${m[2]}');
  }
  for (final m in RegExp(
    r'(?<![A-Z0-9])MT[^A-Z0-9]{0,3}(\d{3,8})(?!\d)',
  ).allMatches(t)) {
    likely.add('MT${m[1]}');
  }

  final complete = likely.isNotEmpty;

  void addWithNumber(String? value) {
    final id = asMaatramId(value);
    if (id == null) return;
    likely.add(id);
    if (RegExp(r'^\d{3,8}$').hasMatch(id)) likely.add('MT$id');
  }

  // "ID: 4507", {"maatram_id": "4507"}, "?id=4507"
  for (final m in RegExp(
    r'(?:(?<![A-Z])|MAATRAM|STUDENT|VOLUNTEER)(?:ID|CODE|NO|NUMBER)'
    r'[^A-Z0-9]{1,4}([A-Z0-9][A-Z0-9-]{1,23})',
  ).allMatches(t)) {
    addWithNumber(m[1]);
  }
  addWithNumber(t);

  final guesses = <String>{
    if (!complete)
      for (final m in RegExp(r'(?<!\d)\d{3,8}(?!\d)').allMatches(t))
        'MT${m[0]}',
  }.difference(likely);
  return (likely: likely.toList(), guesses: guesses.toList());
}

/// Undoes the escapes of a link ("MT%204507").
String _decoded(String text) {
  try {
    return Uri.decodeComponent(text.replaceAll('+', ' '));
  } on Object {
    return text; // a plain "%", so not a link
  }
}

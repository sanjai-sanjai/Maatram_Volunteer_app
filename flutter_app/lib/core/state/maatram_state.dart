import 'package:flutter/foundation.dart';

import '../data/mock_data.dart';

/// Equivalent of the browser `sessionStorage` keys used by the React app.
/// Session-only (not persisted), exactly like the original.
class SessionStore extends ChangeNotifier {
  final Map<String, String> _values = {};

  String? get(String key) => _values[key];
  void set(String key, String value) {
    _values[key] = value;
    notifyListeners();
  }

  void remove(String key) {
    _values.remove(key);
    notifyListeners();
  }

  String get role => _values['maatram-role'] ?? 'student';

  /// "☰" shortcut used by Welcome and Login: jump straight to dashboard
  /// with the entrance animation and blast popup suppressed.
  void directToDashboard() {
    _values['maatram-role'] = 'student';
    _values['maatram-dashboard-entered'] = 'true';
    _values['maatram-blast-shown'] = 'true';
    _values.remove('maatram-blast-pending');
    notifyListeners();
  }

  /// Called by "Continue to Dashboard" on the verified screen.
  void armDashboardEntrance() {
    _values.remove('maatram-dashboard-entered');
    _values.remove('maatram-blast-shown');
    _values['maatram-blast-pending'] = 'true';
    notifyListeners();
  }
}

enum MessageKind { text, poll, proof, file, voice, image }

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.text,
    this.kind = MessageKind.text,
    this.photoPath,
    this.audioPath,
    this.audioDuration,
  });

  final int id;
  final String text;
  final MessageKind kind;
  final String? photoPath;
  final String? audioPath;
  final String? audioDuration;
}

/// Port of `MaatramState.tsx` — session-only student state.
class MaatramState extends ChangeNotifier {
  MaatramState() : credits = (MockData.I.fairTurn['myCredits'] as num).toInt();

  final List<String> joined = [];
  bool attended = false;
  final List<ChatMessage> messages = [];
  FundRequestDraft? fundRequest;

  /// RESERVE waitlist + Fair Turn credits (session only).
  final List<String> waitlisted = [];
  final Map<String, int> freedSlots = {};
  int credits;
  final List<String> promoted = [];

  int get markedCount =>
      (MockData.I.attendanceMock['markedCount'] as num).toInt() +
      (attended ? 1 : 0);

  void register(String id) {
    if (!joined.contains(id)) joined.add(id);
    notifyListeners();
  }

  void joinWaitlist(String id) {
    if (!waitlisted.contains(id)) waitlisted.add(id);
    notifyListeners();
  }

  void leaveWaitlist(String id) {
    waitlisted.remove(id);
    freedSlots[id] = 0;
    notifyListeners();
  }

  /// Simulates a cancellation: the slot goes to whoever is first in the Fair Turn queue.
  void freeSlot(String id) {
    final ahead = queueAhead(id, credits);
    final freed = (freedSlots[id] ?? 0) + 1;
    freedSlots[id] = freed;
    if (freed > ahead) {
      waitlisted.remove(id);
      if (!joined.contains(id)) joined.add(id);
      promoted.add(id);
      credits = 0; // credits are spent once your turn comes
    }
    notifyListeners();
  }

  void markAttendance() {
    attended = true;
    notifyListeners();
  }

  void resetAttendance() {
    attended = false;
    notifyListeners();
  }

  void send(
    String text, {
    MessageKind kind = MessageKind.text,
    String? photoPath,
    String? audioPath,
    String? audioDuration,
  }) {
    messages.add(
      ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch,
        text: text,
        kind: kind,
        photoPath: photoPath,
        audioPath: audioPath,
        audioDuration: audioDuration,
      ),
    );
    notifyListeners();
  }

  void submitFund(FundRequestDraft draft) {
    fundRequest = draft;
    notifyListeners();
  }
}

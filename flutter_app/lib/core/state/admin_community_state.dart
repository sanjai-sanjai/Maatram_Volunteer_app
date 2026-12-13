import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/mock_data.dart';

/// Port of `src/components/admin/community/AdminCommunityState.tsx`.
/// Session-only stores (chat, attendance, proofs, funds, feedback) seeded
/// from `admin-community-mock.json`. Records stay JSON maps (same shape as
/// the TypeScript interfaces) and are deep-copied so mutations never touch
/// the shared mock data.

typedef MgmtView =
    String; // overview | attendance | proofs | funds | feedback | thank-note

String clockTime([DateTime? now]) {
  final d = now ?? DateTime.now();
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

class AdminCommunityState extends ChangeNotifier {
  AdminCommunityState({String initialCommunityId = 'sangamam'})
    : _communityId = initialCommunityId {
    final src = MockData.I.community;
    Map<String, List<Json>> store(String key) => {
      for (final e
          in (jsonDecode(jsonEncode(src[key])) as Map<String, dynamic>).entries)
        e.key: jsonList(e.value),
    };
    _chat = store('mockCommunityChatMessages');
    _attendance = store('mockAttendanceRecords');
    _proofs = store('mockProofSubmissions');
    _funds = store('mockFundingRequests');
    _feedback = store('mockFeedbackItems');
  }

  String _communityId;
  String activeTab = 'chats'; // chats | event-mgmt
  MgmtView activeMgmtView = 'overview';
  String? toastMessage;
  Timer? _toastTimer;
  bool isExportingCsv = false;
  int? thankNotesSentCount;

  late final Map<String, List<Json>> _chat,
      _attendance,
      _proofs,
      _funds,
      _feedback;

  List<Json> get communities =>
      jsonList(MockData.I.community['mockAdminCommunities']);
  Json get selectedCommunity => communities.firstWhere(
    (c) => c['id'] == _communityId,
    orElse: () => communities.first,
  );
  String get _eventId => selectedCommunity['eventId'] as String;

  void selectCommunity(String id) {
    _communityId = id;
    notifyListeners();
  }

  void setActiveTab(String t) {
    activeTab = t;
    notifyListeners();
  }

  void setActiveMgmtView(MgmtView v) {
    activeMgmtView = v;
    notifyListeners();
  }

  List<Json> get messages => _chat[_communityId] ??= [];
  List<Json> _eventList(Map<String, List<Json>> s) =>
      s[_eventId] ?? s['palm-seeds'] ?? [];
  List<Json> get attendanceList => _eventList(_attendance);
  List<Json> get proofsList => _eventList(_proofs);
  List<Json> get fundsList => _eventList(_funds);
  List<Json> get feedbackList => _eventList(_feedback);

  void _toast(String msg) {
    toastMessage = msg;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 3500), clearToast);
    notifyListeners();
  }

  void clearToast() {
    toastMessage = null;
    _toastTimer?.cancel();
    notifyListeners();
  }

  String _id(String p) => '$p-${DateTime.now().microsecondsSinceEpoch}';

  void _post(Json m, [String? toast]) {
    messages.add(m);
    if (toast != null) {
      _toast(toast);
    } else {
      notifyListeners();
    }
  }

  Json _msg(
    String prefix,
    String sender,
    String type, {
    String? text,
    String avatar = '/assets/admin/admin-profile-avatar.png',
  }) => {
    'id': _id(prefix),
    'sender': sender,
    'role': 'Admin',
    'avatar': avatar,
    'time': clockTime(),
    'type': type,
    'text': ?text,
  };

  void sendMessage(String text) {
    if (text.trim().isEmpty) return;
    _post(_msg('msg', 'Sujith Kumar', 'text', text: text.trim()));
  }

  void scheduleMeeting({
    required String title,
    required String description,
    required String date,
    required String startTime,
    required String endTime,
  }) {
    _post(
      _msg(
          'meet',
          'Admin (Operations)',
          'meeting',
          text: '📅 Scheduled: $title',
        )
        ..['meeting'] = {
          'title': title,
          'description': description,
          'date': date,
          'startTime': startTime,
          'endTime': endTime,
          'meetUrl': 'https://meet.google.com/mq-volunteer-sync',
        },
      'Meeting "$title" scheduled and posted to chat!',
    );
  }

  void createPoll({
    required String question,
    required List<String> options,
    required bool multiple,
  }) {
    final ts = DateTime.now().microsecondsSinceEpoch;
    _post(
      _msg('poll', 'Admin (Polls)', 'poll')
        ..['poll'] = {
          'question': question,
          'options': [
            for (final (i, o) in options.indexed)
              {'id': 'opt-$ts-$i', 'text': o, 'votes': 0},
          ],
          'multiple': multiple,
          'totalVotes': 0,
          'userVoted': <String>[],
        },
      'Poll created and posted to chat!',
    );
  }

  void votePoll(String messageId, String optionId) {
    final m = messages.where((m) => m['id'] == messageId).firstOrNull;
    final poll = m?['poll'] as Json?;
    if (poll == null) return;
    final voted = ((poll['userVoted'] as List?) ?? []).cast<String>();
    if (voted.contains(optionId)) return; // already voted
    poll['userVoted'] = poll['multiple'] == true
        ? [...voted, optionId]
        : [optionId];
    for (final o in jsonList(poll['options'])) {
      if (o['id'] == optionId) o['votes'] = (o['votes'] as num) + 1;
    }
    poll['totalVotes'] = (poll['totalVotes'] as num) + 1;
    notifyListeners();
  }

  void shareLocation(String title, String address, String coordinates) => _post(
    _msg(
        'loc',
        'Admin (Location)',
        'location',
        text: '📍 Event Location: $title',
      )
      ..['location'] = {
        'title': title,
        'address': address,
        'coordinates': coordinates,
      },
    'Location shared to chat!',
  );

  void shareMedia(
    String fileUrl,
    String caption,
    String fileName,
    String fileSize,
  ) => _post(
    _msg('media', 'Admin (Media)', 'media', text: caption)
      ..['media'] = {
        'url': fileUrl,
        'caption': caption,
        'fileName': fileName,
        'fileSize': fileSize,
      },
    'Media posted to chat!',
  );

  void sendVoiceMessage({String? audioPath, String? duration}) {
    final d = duration ?? '0:06';
    _post(
      _msg('voice', 'Sujith Kumar', 'voice', text: '🎤 Voice message ($d)')
        ..['voice'] = {'audioUrl': ?audioPath, 'duration': d},
      'Voice message sent!',
    );
  }

  /// Builds the attendance CSV exactly like React (BOM + CRLF, quoted cells).
  String attendanceCsv() {
    const headers = [
      'S.No',
      'Student Name',
      'Maatram ID',
      'College',
      'Phone',
      'Attendance Status',
      'Marked Time',
      'Hours Contributed',
      'Event Date',
      'Remarks',
    ];
    String esc(Object? v) {
      final s = '${v ?? ''}';
      return '"${s.replaceAll('"', '""')}"';
    }

    final rows = [headers.join(',')];
    for (final (i, item) in attendanceList.indexed) {
      final marked = item['status'] == 'Marked';
      rows.add(
        [
          '${i + 1}',
          esc(item['studentName']),
          item['maatramId'],
          esc(item['college']),
          esc(item['phone']),
          item['status'],
          esc(marked ? (item['markedAt'] ?? '09:00 AM') : 'N/A'),
          esc(marked ? (item['hoursContributed'] ?? '3h 00m') : '0h 00m'),
          esc(item['eventDate']),
          esc(
            marked
                ? 'Verified On-Site via GPS Geotag'
                : 'Absent / Not Marked within radius',
          ),
        ].join(','),
      );
    }
    return '﻿${rows.join('\r\n')}';
  }

  String get attendanceCsvName =>
      'Maatram_Attendance_${selectedCommunity['id']}_${DateTime.now().millisecondsSinceEpoch}.csv';

  /// [save] writes the bytes (native save dialog); returns false on cancel.
  Future<void> exportAttendanceCsv(
    Future<bool> Function(String name, Uint8List bytes) save,
  ) async {
    isExportingCsv = true;
    notifyListeners();
    try {
      final ok = await save(
        attendanceCsvName,
        Uint8List.fromList(utf8.encode(attendanceCsv())),
      );
      isExportingCsv = false;
      _toast(
        ok
            ? '✅ Attendance Spreadsheet CSV Downloaded Successfully!'
            : 'Download cancelled.',
      );
    } catch (e) {
      isExportingCsv = false;
      _toast('Could not export attendance: $e');
    }
  }

  void _update(
    Map<String, List<Json>> store,
    String id,
    void Function(Json) fn,
  ) {
    for (final x in store[_eventId] ?? store['palm-seeds'] ?? <Json>[]) {
      if (x['id'] == id) fn(x);
    }
  }

  void approveProof(String id) {
    _update(_proofs, id, (p) => p['status'] = 'approved');
    _toast('✅ Proof Verified & Approved Successfully!');
  }

  void rejectProof(String id, String reason) {
    _update(_proofs, id, (p) {
      p['status'] = 'rejected';
      p['rejectionReason'] = reason;
      p['resubmissionEligible'] = true;
    });
    _toast('⚠️ Proof Rejected. Feedback Note Delivered to Student.');
  }

  void proceedFundingRequest(String id) {
    _update(_funds, id, (f) => f['status'] = 'approved');
    _toast('✅ Funding Request Approved & Forwarded to Accounts!');
  }

  void rejectFundingRequest(String id, String reason) {
    _update(_funds, id, (f) {
      f['status'] = 'rejected';
      f['rejectionReason'] = reason;
    });
    _toast('❌ Funding Request Rejected. Explanation Sent.');
  }

  void replyFeedback(String id, String text) {
    if (text.trim().isEmpty) return;
    _update(_feedback, id, (fb) {
      fb['isReviewed'] = true;
      fb['adminReplies'] = [
        ...jsonList(fb['adminReplies']),
        {
          'id': _id('rep'),
          'sender': 'Admin (Operations)',
          'role': 'Admin',
          'text': text.trim(),
          'time': clockTime(),
        },
      ];
    });
    _toast('Reply posted to feedback thread!');
  }

  List<(Json, Json)> get eligibleVolunteers => _eligibility().$1;
  List<(Json, String)> get ineligibleVolunteers => _eligibility().$2;

  (List<(Json, Json)>, List<(Json, String)>) _eligibility() {
    final ok = <(Json, Json)>[];
    final no = <(Json, String)>[];
    for (final att in attendanceList) {
      final proof = proofsList
          .where((p) => p['maatramId'] == att['maatramId'])
          .firstOrNull;
      if (att['status'] != 'Marked') {
        no.add((att, 'Attendance Not Marked'));
      } else if (proof == null) {
        no.add((att, 'Photo Proof Not Submitted'));
      } else if (proof['status'] == 'rejected') {
        no.add((att, 'Photo Proof Rejected'));
      } else if (proof['status'] == 'pending') {
        no.add((att, 'Photo Proof Pending Verification'));
      } else if (proof['status'] == 'approved') {
        ok.add((att, proof));
      }
    }
    return (ok, no);
  }

  void sendThankNotes() {
    final n = eligibleVolunteers.length;
    thankNotesSentCount = n;
    _toast('🎉 Thank You Note dispatched to $n eligible volunteers!');
  }

  static const _brand = '/assets/brand/maatram-foundation-logo.png';

  void postAttendanceAnnouncement({
    required String eventName,
    required String location,
    required String radius,
    required String date,
    required String startTime,
    required String endTime,
    required String instructions,
  }) => _post(
    _msg(
      'att-ann',
      'Attendance Coordinator',
      'announcement',
      avatar: _brand,
      text:
          '📢 ATTENDANCE ANNOUNCEMENT: $eventName\n📍 Location: $location (Radius: $radius)\n⏰ Time: $date | $startTime - $endTime\n📌 Note: $instructions',
    )..['pinned'] = true,
    'Attendance configuration published to community chat!',
  );

  void postProofInstructionAnnouncement({
    required String title,
    required String description,
    required int photosRequired,
    required bool geotagRequired,
    required String instructions,
    required String deadline,
  }) => _post(
    _msg(
      'proof-inst',
      'Proof Verification Desk',
      'announcement',
      avatar: _brand,
      text:
          '📸 PROOF GUIDELINES: $title\n$description\n📷 Minimum Photos: $photosRequired | GPS Geotag: ${geotagRequired ? 'REQUIRED' : 'Optional'}\n⏳ Deadline: $deadline\n📝 Instructions: $instructions',
    ),
    'Proof instructions published to community chat!',
  );

  void postExtraVolunteersAnnouncement({
    required String requirement,
    required int count,
    required String skills,
    required String location,
    required String date,
    required String description,
  }) => _post(
    _msg(
      'recruit',
      'Volunteer Recruitment Desk',
      'announcement',
      avatar: _brand,
      text:
          '🚨 URGENT RECRUITMENT CALL: Need $count more volunteers for $requirement!\n📍 Location: $location | Date: $date\n💼 Skills: $skills\n📝 Details: $description\n👉 Interested scholars please comment below or register in Action Centre!',
    ),
    'Recruitment announcement for $count volunteers published!',
  );

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }
}

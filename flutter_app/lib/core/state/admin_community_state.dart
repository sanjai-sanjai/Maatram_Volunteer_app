import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../backend/auth_store.dart' show accountError;
import '../backend/community_feed.dart';
import '../backend/live.dart';
import '../data/mock_data.dart';
import '../services/event_details.dart';

/// Port of `src/components/admin/community/AdminCommunityState.tsx`.
/// Session-only stores (chat, attendance, proofs, funds, feedback) seeded
/// from `admin-community-mock.json`. Records stay JSON maps (same shape as
/// the TypeScript interfaces) and are deep-copied so mutations never touch
/// the shared mock data.
///
/// For a signed-in admin the same lists come from the database, and every action
/// returns true only once the server has accepted it.

typedef MgmtView =
    String; // overview | attendance | proofs | funds | feedback | thank-note

String clockTime([DateTime? now]) {
  final d = now ?? DateTime.now();
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

const _noCommunity = <String, dynamic>{
  'id': '',
  'name': 'Community not available',
  'tagline': '',
  'description': 'The event may have been cancelled.',
  'members': 0,
  'activeVolunteers': 0,
  'category': '',
  'eventId': '',
  'eventName': '—',
  'eventDate': '—',
  'eventTime': '—',
  'eventLocation': '—',
  'eventStatus': 'Upcoming',
  'eventRadius': '—',
};

class AdminCommunityState extends ChangeNotifier {
  AdminCommunityState({String? initialCommunityId, String? view})
    : _communityId = initialCommunityId ?? 'sangamam' {
    if (view != null) {
      activeTab = 'event-mgmt';
      activeMgmtView = view;
    }
    if (live && initialCommunityId != null && !missing) {
      feed = CommunityFeed(initialCommunityId)..addListener(notifyListeners);
      loadDesk();
    }
    if (live) Live.I.addListener(notifyListeners);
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

  /// True for a signed-in admin (fixed for the life of this screen).
  final bool live = Live.on;
  final Live _source = Live.I;

  /// The real chat of this community.
  CommunityFeed? feed;
  Json _desk = const {};
  bool deskLoaded = false;

  /// Why the review lists could not be loaded.
  String? deskError;
  bool _closed = false;

  /// The event was cancelled, or the link is wrong.
  bool get missing => !communities.any((c) => c['id'] == _communityId);

  Future<void> loadDesk() async {
    try {
      _desk =
          await Live.I.call('admin_event_desk', {'event_id': _eventId}) as Json;
      deskLoaded = true;
      deskError = null;
    } catch (e) {
      deskError = accountError(e);
    }
    if (!_closed) notifyListeners();
  }

  /// Runs a change on the server and reloads the lists. Shows the reason and
  /// returns false when it was refused.
  Future<bool> _ask(Future<void> Function() action, String? done) async {
    try {
      await action();
    } catch (e) {
      if (!_closed) _toast(accountError(e));
      return false;
    }
    if (_closed) return true;
    if (done != null) _toast(done);
    return true;
  }

  Future<bool> _review(
    String kind,
    String id,
    bool approve,
    String done, [
    String reason = '',
  ]) => _ask(() async {
    await Live.I.change('admin_review', {
      'kind': kind,
      'id': int.parse(id),
      'approve': approve,
      'reason': reason,
    });
    await loadDesk();
  }, done);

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
    orElse: () => live ? _noCommunity : communities.first,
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

  List<Json> get messages =>
      live ? feed?.messages ?? const [] : _chat[_communityId] ??= [];
  List<Json> _eventList(Map<String, List<Json>> s) =>
      s[_eventId] ?? s['palm-seeds'] ?? [];
  List<Json> get attendanceList => live
      ? [
          for (final a in jsonList(_desk['attendance']))
            {
              ...a,
              'phone': a['phone'] == '' ? 'No phone yet' : a['phone'],
              'hoursContributed': '${a['hoursContributed']}'.replaceAll(
                ' hrs',
                '',
              ),
            },
        ]
      : _eventList(_attendance);
  List<Json> get proofsList => live
      ? [
          for (final p in jsonList(_desk['proofs']))
            {
              ...p,
              'photoUrls': [
                for (final ph in jsonList(p['photos']))
                  'private:proofs/${ph['path']}',
              ],
              if (p['studentNotes'] == '') 'studentNotes': null,
              'gps': {
                ...p['gps'] as Json,
                'accuracy': '${(p['gps'] as Json)['accuracy']}'.replaceAll(
                  ' meters',
                  'm',
                ),
              },
            },
        ]
      : _eventList(_proofs);
  List<Json> get fundsList => live
      ? [
          for (final f in jsonList(_desk['funds']))
            {
              ...f,
              'upiId': f['payTo'],
              'receiptUrl': (f['receipts'] as List).firstOrNull,
            },
        ]
      : _eventList(_funds);
  List<Json> get feedbackList =>
      live ? jsonList(_desk['feedback']) : _eventList(_feedback);

  /// Problems volunteers reported during the event (real accounts only).
  List<Json> get issuesList => jsonList(_desk['issues']);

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

  Future<bool> sendMessage(String text) async {
    if (text.trim().isEmpty) return false;
    if (live) return _ask(() => feed!.send('text', text: text.trim()), null);
    _post(_msg('msg', 'Sujith Kumar', 'text', text: text.trim()));
    return true;
  }

  Future<bool> scheduleMeeting({
    required String title,
    required String description,
    required String date,
    required String startTime,
    required String endTime,
    String link = '',
  }) async {
    if (live) {
      return _ask(
        () => feed!.send(
          'meeting',
          text: description,
          payload: {
            'title': title,
            'date': date,
            'time': '$startTime – $endTime',
            'link': link,
          },
        ),
        'Meeting "$title" posted to chat!',
      );
    }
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
    return true;
  }

  Future<bool> createPoll({
    required String question,
    required List<String> options,
    required bool multiple,
  }) async {
    if (live) {
      return _ask(
        () => feed!.send(
          'poll',
          payload: {
            'question': question,
            'multiple': multiple,
            'options': options,
          },
        ),
        'Poll created and posted to chat!',
      );
    }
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
    return true;
  }

  void votePoll(String messageId, String optionId) {
    if (live) {
      _ask(() => feed!.vote(messageId, optionId), null);
      return;
    }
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

  Future<bool> shareLocation(
    String title,
    String address,
    String coordinates,
  ) async {
    if (live) {
      return _ask(() async {
        final at = coordinates.trim().isEmpty
            ? await locateEvent(address)
            : parseCoordinates(coordinates);
        if (at == null) {
          throw const FormatException(
            'Enter the GPS position as two numbers, or leave it empty.',
          );
        }
        await feed!.send(
          'location',
          text: address,
          payload: {'name': title, 'lat': at.$1, 'lng': at.$2},
        );
      }, 'Location shared to chat!');
    }
    _shareSampleLocation(title, address, coordinates);
    return true;
  }

  void _shareSampleLocation(String title, String address, String coordinates) =>
      _post(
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

  /// Uploads a photo or document, then posts it.
  Future<bool> shareFile(
    String name,
    Future<Uint8List> Function() bytes,
    String caption,
  ) => _ask(() async {
    final picture = RegExp(
      r'\.(png|jpe?g|webp|gif)$',
      caseSensitive: false,
    ).hasMatch(name);
    await feed!.sendFile(
      picture ? 'media' : 'file',
      name,
      await bytes(),
      text: caption,
    );
  }, 'Posted to chat!');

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

  Future<bool> sendVoiceMessage({String? audioPath, String? duration}) async {
    if (live) {
      if (audioPath == null) {
        _toast('Nothing was recorded. Allow microphone access and try again.');
        return false;
      }
      return _ask(
        () async => feed!.sendFile(
          'voice',
          kIsWeb ? 'voice.webm' : 'voice.m4a',
          await readCaptured(audioPath),
          extra: {'duration': duration ?? ''},
        ),
        'Voice message sent!',
      );
    }
    final d = duration ?? '0:06';
    _post(
      _msg('voice', 'Sujith Kumar', 'voice', text: '🎤 Voice message ($d)')
        ..['voice'] = {'audioUrl': ?audioPath, 'duration': d},
      'Voice message sent!',
    );
    return true;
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

  Future<bool> approveProof(String id) async {
    if (live) return _review('proof', id, true, '✅ Proof approved!');
    _update(_proofs, id, (p) => p['status'] = 'approved');
    _toast('✅ Proof Verified & Approved Successfully!');
    return true;
  }

  Future<bool> rejectProof(String id, String reason) async {
    if (live) {
      return _review(
        'proof',
        id,
        false,
        'Proof rejected. The volunteer can see why and send it again.',
        reason,
      );
    }
    _update(_proofs, id, (p) {
      p['status'] = 'rejected';
      p['rejectionReason'] = reason;
      p['resubmissionEligible'] = true;
    });
    _toast('⚠️ Proof Rejected. Feedback Note Delivered to Student.');
    return true;
  }

  Future<bool> proceedFundingRequest(String id) async {
    if (live) return _review('fund', id, true, '✅ Funding request approved!');
    _update(_funds, id, (f) => f['status'] = 'approved');
    _toast('✅ Funding Request Approved & Forwarded to Accounts!');
    return true;
  }

  Future<bool> rejectFundingRequest(String id, String reason) async {
    if (live) {
      return _review(
        'fund',
        id,
        false,
        'Funding request rejected. The volunteer can see why.',
        reason,
      );
    }
    _update(_funds, id, (f) {
      f['status'] = 'rejected';
      f['rejectionReason'] = reason;
    });
    _toast('❌ Funding Request Rejected. Explanation Sent.');
    return true;
  }

  Future<bool> replyFeedback(String id, String text) async {
    if (text.trim().isEmpty) return false;
    if (live) {
      return _ask(() async {
        await Live.I.call('admin_reply_feedback', {
          'feedback_id': int.parse(id),
          'text': text.trim(),
        });
        await loadDesk();
      }, 'Reply sent!');
    }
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
    return true;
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

  Future<bool> sendThankNotes() async {
    if (live) {
      var n = 0;
      final ok = await _ask(() async {
        n =
            await Live.I.change('admin_send_thank_notes', {
                  'event_id': _eventId,
                })
                as int;
        await loadDesk();
      }, null);
      if (!ok) return false;
      thankNotesSentCount = n;
      _toast(
        n == 0
            ? 'Everyone eligible already has their thank-you note.'
            : '🎉 Thank-you notes sent to $n volunteers!',
      );
      return true;
    }
    final n = eligibleVolunteers.length;
    thankNotesSentCount = n;
    _toast('🎉 Thank You Note dispatched to $n eligible volunteers!');
    return true;
  }

  static const _brand = '/assets/brand/maatram-foundation-logo.png';

  Future<bool> postAttendanceAnnouncement({
    required String eventName,
    required String location,
    required String radius,
    required String date,
    required String startTime,
    required String endTime,
    required String instructions,
  }) async {
    final text =
        '📢 ATTENDANCE ANNOUNCEMENT: $eventName\n📍 Location: $location (Radius: $radius)\n⏰ Time: $date | $startTime - $endTime\n📌 Note: $instructions';
    if (live) {
      return _ask(() async {
        final span = parseEventSpan(date, '$startTime – $endTime');
        if (span == null) {
          throw const FormatException(
            'Enter the date like Nov 02, 2026 and times like 9:00 AM, with the end after the start.',
          );
        }
        final c = selectedCommunity;
        // Only a changed address needs looking up again.
        final at = c['lat'] != null && location == c['eventLocation']
            ? ((c['lat'] as num).toDouble(), (c['lng'] as num).toDouble())
            : await locateEvent(location);
        await Live.I.change('admin_open_attendance', {
          'event_id': _eventId,
          'lat': at.$1,
          'lng': at.$2,
          'radius': radius.startsWith('1 k')
              ? 1000
              : int.parse(radius.split(' ').first),
          'opens': span.$1.toIso8601String(),
          'closes': span.$2.toIso8601String(),
          'announcement': text,
        });
        await feed!.load();
      }, 'Attendance is set up and announced in the chat!');
    }
    _post(
      _msg(
        'att-ann',
        'Attendance Coordinator',
        'announcement',
        avatar: _brand,
        text: text,
      )..['pinned'] = true,
      'Attendance configuration published to community chat!',
    );
    return true;
  }

  Future<bool> postProofInstructionAnnouncement({
    required String title,
    required String description,
    required int photosRequired,
    required bool geotagRequired,
    required String instructions,
    required String deadline,
  }) async {
    final text =
        '📸 PROOF GUIDELINES: $title\n$description\n📷 Minimum Photos: $photosRequired | GPS Geotag: ${geotagRequired || live ? 'REQUIRED' : 'Optional'}\n⏳ Deadline: $deadline\n📝 Instructions: $instructions';
    if (live) {
      return _ask(() async {
        await Live.I.call('admin_set_proof_rules', {
          'event_id': _eventId,
          'photos': photosRequired,
          'announcement': text,
        });
        await feed!.load();
      }, 'Proof instructions published to community chat!');
    }
    _post(
      _msg(
        'proof-inst',
        'Proof Verification Desk',
        'announcement',
        avatar: _brand,
        text: text,
      ),
      'Proof instructions published to community chat!',
    );
    return true;
  }

  Future<bool> postExtraVolunteersAnnouncement({
    required String requirement,
    required int count,
    required String skills,
    required String location,
    required String date,
    required String description,
  }) async {
    final text =
        '🚨 URGENT RECRUITMENT CALL: Need $count more volunteers for $requirement!\n📍 Location: $location | Date: $date\n💼 Skills: $skills\n📝 Details: $description\n👉 Interested scholars please comment below or register in Action Centre!';
    if (live) {
      return _ask(
        () => feed!.send(
          'announcement',
          text: text,
          payload: {
            'title': 'Extra volunteers needed',
            'desk': 'Volunteer Recruitment Desk',
          },
        ),
        'Recruitment announcement for $count volunteers published!',
      );
    }
    _post(
      _msg(
        'recruit',
        'Volunteer Recruitment Desk',
        'announcement',
        avatar: _brand,
        text: text,
      ),
      'Recruitment announcement for $count volunteers published!',
    );
    return true;
  }

  @override
  void dispose() {
    _closed = true;
    _toastTimer?.cancel();
    _source.removeListener(notifyListeners);
    feed?.dispose();
    super.dispose();
  }
}

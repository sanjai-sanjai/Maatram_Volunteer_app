// Behaviour of the session-only admin community store
// (port of src/components/admin/community/AdminCommunityState.tsx).
import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/state/admin_community_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => MockData.load());

  test('falls back to the first community for an unknown id', () {
    final s = AdminCommunityState(initialCommunityId: 'does-not-exist');
    expect(s.selectedCommunity['id'], s.communities.first['id']);
    s.dispose();
  });

  test('sendMessage appends an admin text message and ignores blank text', () {
    final s = AdminCommunityState();
    final before = s.messages.length;
    s.sendMessage('   ');
    expect(s.messages.length, before);
    s.sendMessage('  Hello volunteers  ');
    expect(s.messages.length, before + 1);
    expect(s.messages.last['text'], 'Hello volunteers');
    expect(s.messages.last['role'], 'Admin');
    s.dispose();
  });

  test('poll voting: single choice replaces, repeated vote is ignored', () {
    final s = AdminCommunityState();
    s.createPoll(question: 'Q?', options: ['A', 'B'], multiple: false);
    final poll = s.messages.last['poll'] as Json;
    final ids = [for (final o in jsonList(poll['options'])) o['id'] as String];
    final id = s.messages.last['id'] as String;
    s.votePoll(id, ids[0]);
    s.votePoll(id, ids[0]); // already voted → no change
    expect(poll['totalVotes'], 1);
    s.votePoll(id, ids[1]);
    expect(poll['userVoted'], [ids[1]]);
    expect(poll['totalVotes'], 2);
    s.dispose();
  });

  test('thank-note eligibility follows attendance + approved proof', () {
    final s = AdminCommunityState();
    final eligible = s.eligibleVolunteers.length;
    final pending = s.proofsList.firstWhere(
      (p) => p['status'] == 'pending',
      orElse: () => <String, dynamic>{},
    );
    if (pending.isNotEmpty) {
      final marked = s.attendanceList.any(
        (a) =>
            a['maatramId'] == pending['maatramId'] && a['status'] == 'Marked',
      );
      s.approveProof(pending['id'] as String);
      expect(s.eligibleVolunteers.length, eligible + (marked ? 1 : 0));
    }
    for (final (_, reason) in s.ineligibleVolunteers) {
      expect([
        'Attendance Not Marked',
        'Photo Proof Not Submitted',
        'Photo Proof Rejected',
        'Photo Proof Pending Verification',
      ], contains(reason));
    }
    s.dispose();
  });

  test('rejecting a proof stores the reason and allows resubmission', () {
    final s = AdminCommunityState();
    final p = s.proofsList.first;
    s.rejectProof(p['id'] as String, 'Photo is blurry / Low clarity');
    expect(p['status'], 'rejected');
    expect(p['rejectionReason'], 'Photo is blurry / Low clarity');
    expect(p['resubmissionEligible'], isTrue);
    expect(s.toastMessage, contains('Proof Rejected'));
    s.dispose();
  });

  test('attendance CSV has BOM, header and one quoted row per record', () {
    final s = AdminCommunityState();
    final csv = s.attendanceCsv();
    expect(csv.startsWith('﻿S.No,Student Name,Maatram ID'), isTrue);
    final lines = csv.substring(1).split('\r\n');
    expect(lines.length, s.attendanceList.length + 1);
    expect(
      lines[1],
      startsWith('1,"${s.attendanceList.first['studentName']}"'),
    );
    s.dispose();
  });

  test('funding approval and rejection update status', () {
    final s = AdminCommunityState();
    final f = s.fundsList.first;
    s.proceedFundingRequest(f['id'] as String);
    expect(f['status'], 'approved');
    s.rejectFundingRequest(
      f['id'] as String,
      'Duplicate claim already processed',
    );
    expect(f['status'], 'rejected');
    expect(f['rejectionReason'], 'Duplicate claim already processed');
    s.dispose();
  });
}

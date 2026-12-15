// Mirrors src/test/admin-rules.test.ts and src/test/additional-rules.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:maatram_volunteer_quest/core/data/mock_data.dart';
import 'package:maatram_volunteer_quest/core/state/admin_state.dart';
import 'package:maatram_volunteer_quest/features/impact/impact_screen.dart'
    show formatEnIn;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => MockData.load());

  group('Admin rules', () {
    Json sample() => {'audienceTiers': MockData.I.admin['audienceTiers']};
    test('maps audience tiers to 300 / 1,500 / 4,500 recipients', () {
      expect(recipientsFor(sample(), 1), 300);
      expect(recipientsFor(sample(), 2), 1500);
      expect(recipientsFor(sample(), 3), 4500);
    });
    test('totals 6,300 matches', () => expect(totalMatches(sample()), 6300));
    test(
      'shows 84% filled for 42 of 50',
      () => expect(fillPercent(42, 50), 84),
    );
    test(
      'validates volunteers needed is at least 1 and allows custom numbers above 50',
      () {
        expect(
          validateDetails(EventDraft.defaults()..volunteers = 0)['volunteers'],
          isNotNull,
        );
        expect(
          validateDetails(EventDraft.defaults()..volunteers = 50)['volunteers'],
          isNull,
        );
        expect(
          validateDetails(
            EventDraft.defaults()..volunteers = 120,
          )['volunteers'],
          isNull,
        );
      },
    );
    test(
      'requires an event image',
      () => expect(
        validateDetails(EventDraft.defaults()..image = null)['image'],
        isNotNull,
      ),
    );
    test(
      'rejects an invalid contact email',
      () => expect(
        validateGuide(EventDraft.defaults()..email = 'nope')['contact'],
        isNotNull,
      ),
    );
  });

  group('Additional Maatram rules', () {
    test('requires all four registration acknowledgements', () {
      expect(canConfirmRegistration([true, true, true, false]), isFalse);
      expect(canConfirmRegistration([true, true, true, true]), isTrue);
      expect(canConfirmRegistration([true]), isFalse);
    });
    test('uses a simulated distance of 72 meters and radius of 300 meters', () {
      expect(MockData.I.attendanceMock['distanceMeters'], 72);
      expect(MockData.I.attendanceMock['allowedRadiusMeters'], 300);
      expect(isWithinAttendanceRadius(72, 300), isTrue);
      expect(isWithinAttendanceRadius(301, 300), isFalse);
    });
    test(
      'requires an expense title, description, positive amount, category, proof and payment details',
      () {
        FundRequestDraft valid() => FundRequestDraft(
          title: 'Travel Allowance',
          description: 'Event travel',
          amount: '250',
          category: 'Travel',
          payment: 'UPI',
          reference: 'test@upi',
          files: ['Bus_Ticket.jpg'],
        );
        expect(validateFundRequest(valid()), isEmpty);
        expect(
          validateFundRequest(valid()..amount = '0'),
          contains('Enter a valid amount greater than zero.'),
        );
        expect(
          validateFundRequest(valid()..files = []),
          contains('Attach at least one bill or proof.'),
        );
        expect(
          validateFundRequest(valid()..reference = ''),
          contains('Enter a valid UPI ID.'),
        );
        expect(
          validateFundRequest(
            valid()
              ..title = ''
              ..description = ''
              ..category = '',
          ),
          hasLength(3),
        );
      },
    );
  });

  test(
    'formatEnIn uses Indian digit grouping like toLocaleString("en-IN")',
    () {
      expect(formatEnIn(0), '0');
      expect(formatEnIn(999), '999');
      expect(formatEnIn(4500), '4,500');
      expect(formatEnIn(123456), '1,23,456');
      expect(formatEnIn(12345678), '1,23,45,678');
    },
  );
}

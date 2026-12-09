import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/utils/financial_period.dart';

void main() {
  group('periodDayNumber', () {
    // The axis is an offset into the cycle, so a custom starting day makes
    // `offset + 1` wrong: the tooltip used to print 1 for the 15th.
    test('a 15th-start cycle reports the real calendar day across the boundary',
        () {
      final period = FinancialPeriod.startingIn(2026, 8, 15); // Aug 15 – Sep 15

      expect(periodDayNumber(period, 0), 15);
      expect(periodDayNumber(period, 16), 31);
      expect(periodDayNumber(period, 17), 1);
    });

    test('a calendar-aligned cycle matches the offset plus one', () {
      final period = FinancialPeriod.startingIn(2026, 3, 1);

      expect(periodDayNumber(period, 0), 1);
      expect(periodDayNumber(period, 16), 17);
    });
  });
}

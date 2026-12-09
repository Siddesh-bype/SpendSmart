import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/utils/spending_comparison.dart';

void main() {
  group('compareSpending', () {
    // Expenses only in the current month used to read "0.0% — Spending down"
    // in green because an empty previous month was treated as zero change.
    test('an empty previous period is unknown with no percentage', () {
      final result = compareSpending(500, 0);

      expect(result.trend, SpendingTrend.unknown);
      expect(result.percentChange, isNull);
      expect(result.hasPercentage, isFalse);
    });

    test('two empty periods are still unknown, not flat', () {
      final result = compareSpending(0, 0);

      expect(result.trend, SpendingTrend.unknown);
      expect(result.percentChange, isNull);
    });

    test('a real increase is up with a signed percentage', () {
      final result = compareSpending(120, 100);

      expect(result.trend, SpendingTrend.up);
      expect(result.percentChange, 20);
    });

    test('a real decrease is down with a negative percentage', () {
      final result = compareSpending(80, 100);

      expect(result.trend, SpendingTrend.down);
      expect(result.percentChange, -20);
    });

    test('a change that rounds to 0.0% is flat', () {
      final result = compareSpending(100.01, 100);

      expect(result.trend, SpendingTrend.flat);
      expect(result.percentChange, 0);
    });
  });
}

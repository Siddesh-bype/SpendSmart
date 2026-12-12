import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/models/app_settings.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/services/financial_calculation_engine.dart';
import 'package:spendsmart/services/fixed_obligation_service.dart';
import 'package:spendsmart/services/ai_financial_advisor_service.dart';

void main() {
  group('FinancialCalculationEngine', () {
    test('calculatePacing computes accurate burn rate and daily safe allowance', () {
      final pacing = FinancialCalculationEngine.calculatePacing(
        spendSoFar: 5000,
        budget: 15000,
        daysElapsed: 10,
        totalDays: 30,
      );

      expect(pacing.projectedMonthEnd, 15000.0);
      expect(pacing.burnRate, 1.0);
      expect(pacing.dailySafeToSpend, 500.0); // 10000 / 20 remaining days
      expect(pacing.status, PacingStatus.onTrack);
    });

    test('calculatePacing flags critical overbudget when burn rate spikes', () {
      final pacing = FinancialCalculationEngine.calculatePacing(
        spendSoFar: 12000,
        budget: 15000,
        daysElapsed: 10,
        totalDays: 30,
      );

      expect(pacing.burnRate, 2.4);
      expect(pacing.projectedMonthEnd, 36000.0);
      expect(pacing.status, PacingStatus.overBudget);
    });

    test('evaluateHealthScore generates weighted health score and recommendations', () {
      final report = FinancialCalculationEngine.evaluateHealthScore(
        currentSpend: 4000,
        budget: 10000,
        recurringTotal: 1000,
        categorySpends: {'food': 1200, 'bills': 1800, 'entertainment': 1000},
        daysElapsed: 15,
        totalDays: 30,
      );

      expect(report, isNotNull);
      expect(report!.score, greaterThanOrEqualTo(80));
      expect(report.tier, HealthScoreTier.excellent);
      expect(report.summary.isNotEmpty, true);
    });

    // A brand-new user has no budget. Scoring the criteria that cannot fail
    // without one handed them exactly 85 / 100 and the "excellent" tier.
    test('no budget yields no health report', () {
      final report = FinancialCalculationEngine.evaluateHealthScore(
        currentSpend: 4000,
        budget: 0,
        recurringTotal: 1000,
        categorySpends: {'food': 4000},
        daysElapsed: 15,
        totalDays: 30,
      );

      expect(report, isNull);
    });

    test('optimizeGroupSettlements minimizes multi-party debts to fewest transactions', () {
      // Alice paid 60, Bob paid 0, Charlie paid 0 for a 60 bill split evenly (20 each)
      // Alice: +40, Bob: -20, Charlie: -20
      final balances = {
        'Alice': 40.0,
        'Bob': -20.0,
        'Charlie': -20.0,
      };

      final transfers = FinancialCalculationEngine.optimizeGroupSettlements(balances);
      expect(transfers.length, 2);
      expect(transfers.any((t) => t.from == 'Bob' && t.to == 'Alice' && t.amount == 20.0), true);
      expect(transfers.any((t) => t.from == 'Charlie' && t.to == 'Alice' && t.amount == 20.0), true);
    });
  });

  group('AiFinancialAdvisorService', () {
    test('generateReview produces structured AI insights', () {
      final List<Expense> expenses = [
        Expense(
          id: '1',
          title: 'Starbucks',
          amount: 500,
          date: DateTime.now(),
          category: Category.food,
          isManual: true,
          isUncategorized: false,
          source: 'manual',
        ),
        Expense(
          id: '2',
          title: 'Electricity Bill',
          amount: 2500,
          date: DateTime.now(),
          category: Category.bills,
          isManual: true,
          isUncategorized: false,
          source: 'manual',
        ),
      ];

      final settings = AppSettings(
        monthlyBudget: 20000,
        currency: '₹',
        startingDayOfMonth: 1,
      );

      final review = AiFinancialAdvisorService.generateReview(
        allExpenses: expenses,
        budgets: [],
        settings: settings,
      );

      expect(review.totalSpend, 3000.0);
      expect(review.recommendations.isNotEmpty, true);
      expect(review.healthReport!.score, greaterThan(0));
    });

    test('a review with no budget carries no health report and no score prose',
        () {
      final review = AiFinancialAdvisorService.generateReview(
        allExpenses: const [],
        budgets: const [],
        settings: AppSettings(currency: '₹'),
      );

      expect(review.healthReport, isNull);
      expect(
        review.recommendations.every((r) => !r.message.contains('score is 0')),
        isTrue,
      );
    });

    test('answerSpendingQuery responds accurately to natural language questions', () {
      final List<Expense> expenses = [
        Expense(
          id: '1',
          title: 'Dominos Pizza',
          amount: 800,
          date: DateTime.now(),
          category: Category.food,
          isManual: true,
          isUncategorized: false,
          source: 'manual',
        ),
        Expense(
          id: '2',
          title: 'New Smartphone',
          amount: 25000,
          date: DateTime.now(),
          category: Category.shopping,
          isManual: true,
          isUncategorized: false,
          source: 'manual',
        ),
      ];

      final settings = AppSettings(
        currency: r'$',
        monthlyBudget: 30000,
      );

      final highest = AiFinancialAdvisorService.answerSpendingQuery(
        query: 'What was my highest expense?',
        expenses: expenses,
        settings: settings,
      );
      expect(highest.contains('New Smartphone'), true);
      expect(highest.contains('25,000'), true);

      final foodQuery = AiFinancialAdvisorService.answerSpendingQuery(
        query: 'How much did I spend on food?',
        expenses: expenses,
        settings: settings,
      );
      expect(foodQuery.contains('Food'), true);
      expect(foodQuery.contains('800'), true);
    });
  });

  group('FixedObligationService', () {
    Expense fixedExpense(String title, double amount, DateTime date,
            {bool isUncategorized = false}) =>
        Expense(
          id: '$title-$date-$amount',
          title: title,
          amount: amount,
          category: Category.bills,
          date: date,
          isManual: true,
          isUncategorized: isUncategorized,
          source: 'test',
        );

    List<FixedObligation> detect(List<Expense> expenses) =>
        FixedObligationService.detect(
          expenses: expenses,
          startingDayOfMonth: 1,
          now: DateTime(2026, 7, 20),
        );

    test('a merchant stable across 3 months is fixed at its mean', () {
      final result = detect([
        for (final month in [4, 5, 6])
          fixedExpense('Netflix', 2000, DateTime(2026, month, 15)),
      ]);

      expect(result, hasLength(1));
      expect(result.single.merchantKey, 'netflix');
      expect(result.single.expectedAmount, 2000);
    });

    test('variance at or above 15% is not fixed', () {
      // (1200 - 1000) / 1100 = 18% across the trailing pair.
      final result = detect([
        fixedExpense('Rent', 1000, DateTime(2026, 4, 15)),
        fixedExpense('Rent', 1000, DateTime(2026, 5, 15)),
        fixedExpense('Rent', 1200, DateTime(2026, 6, 15)),
      ]);

      expect(result, isEmpty);
    });

    test('a gap month breaks consecutiveness', () {
      final result = detect([
        fixedExpense('Rent', 1000, DateTime(2026, 4, 15)),
        fixedExpense('Rent', 1000, DateTime(2026, 6, 15)),
      ]);

      expect(result, isEmpty);
    });

    test('a single history month is not enough', () {
      final result = detect([
        fixedExpense('Rent', 1000, DateTime(2026, 6, 15)),
      ]);

      expect(result, isEmpty);
    });

    test('descriptor variants collapse into one merchant', () {
      final result = detect([
        fixedExpense('UPI-SWIGGY-123', 3000, DateTime(2026, 4, 15)),
        fixedExpense('swiggy@ybl', 3000, DateTime(2026, 5, 15)),
        fixedExpense('Swiggy', 3000, DateTime(2026, 6, 15)),
      ]);

      expect(result, hasLength(1));
      expect(result.single.merchantKey, 'swiggy');
    });

    test('a changed bill re-stabilizes at the new level', () {
      final result = detect([
        fixedExpense('Rent', 50, DateTime(2026, 4, 15)),
        fixedExpense('Rent', 100, DateTime(2026, 5, 15)),
        fixedExpense('Rent', 100, DateTime(2026, 6, 15)),
      ]);

      expect(result, hasLength(1));
      expect(result.single.expectedAmount, 100);
    });

    test('uncategorized history does not create obligations', () {
      final result = detect([
        for (final month in [4, 5, 6])
          fixedExpense('Netflix', 2000, DateTime(2026, month, 15),
              isUncategorized: true),
      ]);

      expect(result, isEmpty);
    });
  });
}

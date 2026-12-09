import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/budget.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/budget_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _FakeStorage extends StorageService {
  _FakeStorage(this.expenses);

  final List<Expense> expenses;
  final List<Budget> budgets = const [];

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  List<Budget> getAllBudgets() => List.of(budgets);

  @override
  List<CustomCategory> getAllCustomCategories() => const [];
}

/// Bounded settle instead of `pumpAndSettle`.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

Expense _foodExpense(double amount) => Expense(
  id: 'e1',
  title: 'Groceries',
  amount: amount,
  category: Category.food,
  // Current period under the default starting day (1st).
  date: DateTime.now(),
  isManual: true,
  isUncategorized: false,
  source: 'manual',
);

Future<void> _pumpBudgetScreen(
  WidgetTester tester,
  _FakeStorage storage,
  Map<String, Object> prefsValues,
) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        storageServiceProvider.overrideWithValue(storage),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const BudgetScreen(),
      ),
    ),
  );
  // The summary bar tweens over ~800ms; step through it in small pumps so
  // the animation actually progresses frame by frame.
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await settleFrames(tester);
}

void main() {
  testWidgets('spending 300 against a 100 limit reads 300% used and over', (
    tester,
  ) async {
    await _pumpBudgetScreen(tester, _FakeStorage([
      _foodExpense(300),
    ]), {'monthlyBudget': 100.0, 'currency': '₹'});

    // The label is deliberately unclamped (only the bar clamps to 0-1), so
    // triple-digit usage stays honest instead of reading "100% used".
    expect(find.text('300% used'), findsOneWidget);
    expect(find.textContaining('200 over'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('no budget shows the unset label and no percentage', (
    tester,
  ) async {
    await _pumpBudgetScreen(tester, _FakeStorage([
      _foodExpense(300),
    ]), {'currency': '₹'});

    expect(find.text('No budget set'), findsOneWidget);
    expect(find.textContaining('% used'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

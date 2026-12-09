import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/budget.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/budget_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _FakeStorage extends StorageService {
  final List<Budget> budgets = [];
  int saveBudgetCalls = 0;

  @override
  List<Budget> getAllBudgets() => List.of(budgets);

  @override
  List<Expense> getAllExpenses() => const [];

  @override
  List<CustomCategory> getAllCustomCategories() => const [];

  @override
  Future<void> saveBudget(Budget budget) async {
    saveBudgetCalls++;
    budgets.add(budget);
  }
}

void main() {
  testWidgets('double-tapping Save Budget saves only once', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = _FakeStorage();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const BudgetScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '5000');

    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Save Budget'),
    );
    expect(button.onPressed, isNotNull);

    // The second call lands before any rebuild could disable the button,
    // so only the handler guard can stop the double save.
    button.onPressed!();
    button.onPressed!();

    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));

    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(ElevatedButton, 'Save Budget'), findsNothing);
    expect(storage.saveBudgetCalls, 1);
    expect(storage.budgets, hasLength(1));
  });
}

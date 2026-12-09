import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/day_detail_sheet.dart';

class _FakeStorage extends StorageService {
  _FakeStorage(this.expenses);

  final List<Expense> expenses;

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  List<CustomCategory> getAllCustomCategories() => const [];

  @override
  Future<void> saveExpense(Expense expense) async {
    expenses.removeWhere((entry) => entry.id == expense.id);
    expenses.add(expense);
  }
}

void main() {
  testWidgets('tapping a day row opens the edit expense sheet', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final day = DateTime(2026, 1, 15);
    final expense = Expense(
      id: 'e1',
      title: 'Coffee',
      amount: 250,
      category: Category.food,
      date: day,
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    );

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(_FakeStorage([expense])),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: DayDetailSheet(day: day, expenses: [expense], currency: '₹'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Coffee'), findsOneWidget);

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Expense'), findsOneWidget);
  });

  testWidgets('editing an expense from the day sheet refreshes its row and total', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final day = DateTime(2026, 1, 15);
    final coffee = Expense(
      id: 'e1',
      title: 'Coffee',
      amount: 250,
      category: Category.food,
      date: day,
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    );
    final lunch = Expense(
      id: 'e2',
      title: 'Lunch',
      amount: 150,
      category: Category.food,
      date: day,
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    );
    final storage = _FakeStorage([coffee, lunch]);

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
          home: Scaffold(
            body: DayDetailSheet(
              day: day,
              expenses: [coffee, lunch],
              currency: '₹',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹400'), findsOneWidget);

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '1000');
    await tester.pump();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    // The sheet watches the provider, so the edited row and the day total must
    // both reflect the new amount without reopening.
    // MoneyText groups digits ('#,##0'), so the refreshed amounts render
    // with a thousands separator.
    expect(find.text('₹1,000'), findsOneWidget);
    expect(find.text('₹1,150'), findsOneWidget);
    expect(find.text('₹400'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

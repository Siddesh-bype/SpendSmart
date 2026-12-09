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
import 'package:spendsmart/services/expense_category_resolver.dart';
import 'package:spendsmart/utils/theme.dart';

/// In-memory budgets keyed like the real store: one row per category key,
/// so an edit through `copyWith` replaces rather than duplicates.
class _FakeStorage extends StorageService {
  _FakeStorage(this.budgets);

  final List<Budget> budgets;

  bool _sameKey(Budget a, Budget b) =>
      a.category == b.category && a.customCategoryId == b.customCategoryId;

  @override
  List<Budget> getAllBudgets() => List.of(budgets);

  @override
  List<Expense> getAllExpenses() => const [];

  @override
  List<CustomCategory> getAllCustomCategories() => const [];

  @override
  Future<void> saveBudget(Budget budget) async {
    budgets.removeWhere((b) => _sameKey(b, budget));
    budgets.add(budget);
  }

  @override
  Future<void> deleteBudget(Budget budget) async {
    budgets.removeWhere((b) => _sameKey(b, budget));
  }
}

/// Bounded settle instead of `pumpAndSettle`.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

/// Lets any snackbar timer expire so none is pending at test end.
Future<void> expireSnackbars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await settleFrames(tester);
}

Future<void> _pumpBudgetScreen(
  WidgetTester tester,
  _FakeStorage storage, {
  Map<String, Object> prefsValues = const {},
}) async {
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
  await settleFrames(tester);
}

void main() {
  testWidgets('Remove limit deletes the stored category budget', (
    tester,
  ) async {
    final storage = _FakeStorage([
      Budget(category: Category.food, monthlyLimit: 200),
    ]);
    await _pumpBudgetScreen(tester, storage);

    await tester.tap(find.byTooltip('Edit Food budget'));
    await settleFrames(tester);
    expect(find.text('Edit Budget'), findsOneWidget);

    await tester.tap(find.text('Remove limit'));
    // No settle here: the sheet's saving spinner runs for the whole confirm
    // dialog (set before the dialog is awaited), so the tree never settles
    // while it is up. A few stepped pumps are enough for the dialog to open.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Remove limit?'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await settleFrames(tester);

    // Dialog and editor sheet both closed; the stored limit is gone.
    expect(find.text('Remove limit?'), findsNothing);
    expect(find.text('Edit Budget'), findsNothing);
    expect(storage.getAllBudgets(), isEmpty);

    await expireSnackbars(tester);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('editing a budget locks its category and saves through copyWith', (
    tester,
  ) async {
    final storage = _FakeStorage([
      Budget(category: Category.food, monthlyLimit: 200, alertAt: 0.6),
    ]);
    await _pumpBudgetScreen(tester, storage);

    await tester.tap(find.byTooltip('Edit Food budget'));
    await settleFrames(tester);

    // The category is the storage key, so the dropdown is locked in edit
    // mode: changing it would orphan the old record.
    final dropdown = tester.widget<
      DropdownButtonFormField<ExpenseCategoryKey>
    >(find.byType(DropdownButtonFormField<ExpenseCategoryKey>));
    expect(dropdown.onChanged, isNull);

    await tester.enterText(find.byType(TextField).first, '350');
    await tester.pump();
    await tester.tap(find.text('Save Budget'));
    await settleFrames(tester);

    expect(find.text('Edit Budget'), findsNothing);
    final budgets = storage.getAllBudgets();
    expect(budgets, hasLength(1));
    expect(budgets.single.category, Category.food);
    expect(budgets.single.monthlyLimit, 350);
    // Untouched fields survive because the save goes through copyWith.
    expect(budgets.single.alertAt, 0.6);

    await expireSnackbars(tester);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

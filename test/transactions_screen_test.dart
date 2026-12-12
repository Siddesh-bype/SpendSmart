import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/transactions_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/edit_expense_sheet.dart';
import 'package:spendsmart/widgets/expense_tile.dart';

Expense _expense({
  required String id,
  required String title,
  required double amount,
  Category category = Category.other,
  String? customCategoryId,
  DateTime? date,
}) =>
    Expense(
      id: id,
      title: title,
      amount: amount,
      category: category,
      date: date ?? DateTime(2026, 1, 15),
      isManual: true,
      isUncategorized: false,
      source: 'test',
      customCategoryId: customCategoryId,
    );

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_txn_');
    Hive.init(tempDir.path);
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(ExpenseAdapter());
    Hive.registerAdapter(CustomCategoryAdapter());
    await Hive.openBox<Expense>(StorageService.expenseBoxName);
    await Hive.openBox<CustomCategory>(StorageService.customCategoryBoxName);
    storage = StorageService();
  });

  tearDownAll(() async {
    // Guarded so a poisoned Hive chain (see seed) cannot hang the whole run.
    try {
      await Hive.close().timeout(const Duration(seconds: 10));
    } catch (_) {
      // Best effort; a failed close after a failed test must not mask it.
    }
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Best-effort cleanup, as above.
    }
  });

  setUp(() async {
    await storage.expenseBox.clear();
    await storage.customCategoryBox.clear();
  });

  /// Seeds an expense. The write must start inside `runAsync`: awaiting a
  /// Hive write directly in the test body deadlocks (its completion is
  /// queued in the fake-async zone and never flushed while the body is
  /// suspended on it), and a fake-zone-initiated write also poisons Hive's
  /// internal operation chain for later `clear`/`close` calls.
  Future<void> seed(WidgetTester tester, Expense expense) =>
      tester.runAsync(() => storage.saveExpense(expense));

  /// A wide surface so every filter chip is hit-testable without scrolling.
  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({'onboardingDone': true});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const TransactionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the edit sheet cannot be dismissed by tapping the barrier', (
    tester,
  ) async {
    await seed(tester,
      _expense(id: 'e1', title: 'Groceries', amount: 100),
    );
    await pumpScreen(tester);

    await tester.tap(find.byType(ExpenseTile));
    await tester.pumpAndSettle();
    expect(find.text('Edit Expense'), findsOneWidget);

    // The sheet guards typed input with a PopScope, which a barrier tap
    // bypasses unless the route itself is non-dismissible.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.text('Edit Expense'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('the guarded edit sheet cannot be dragged away', (tester) async {
    await seed(
      tester,
      _expense(id: 'e1', title: 'Groceries', amount: 100),
    );
    await pumpScreen(tester);

    await tester.tap(find.byType(ExpenseTile));
    await tester.pumpAndSettle();
    expect(find.byType(EditExpenseSheet), findsOneWidget);

    Future<void> steppedPumps() async {
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (!tester.binding.hasScheduledFrame) break;
      }
    }

    // Drag down from the sheet header, the way a user dismisses a sheet.
    // The route is enableDrag:false, so nothing may dismiss it; the inner
    // scrollable may bounce, but the sheet itself must stay.
    final headerCenter = tester.getCenter(find.text('Edit Expense'));
    await tester.dragFrom(headerCenter, const Offset(0, 400));
    await steppedPumps();
    expect(find.byType(EditExpenseSheet), findsOneWidget);
    expect(find.text('Edit Expense'), findsOneWidget);

    // The header close button (maybePop through the guard) still closes it:
    // nothing was typed, so no discard prompt stands in the way.
    await tester.tap(find.byTooltip('Close'));
    await steppedPumps();
    expect(find.byType(EditExpenseSheet), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('Clear Filters empties the search field and the search', (
    tester,
  ) async {
    await seed(tester,
      _expense(id: 'e1', title: 'Groceries', amount: 100),
    );
    await seed(tester,
      _expense(id: 'e2', title: 'Electricity', amount: 50),
    );
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.pumpAndSettle();
    expect(find.text('Electricity'), findsNothing);

    // Available while the search still returns a row, not only when empty.
    // The chip row is horizontally scrollable and the chip can start
    // off-screen, so scroll it into view before tapping.
    await tester.ensureVisible(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(find.text('Electricity'), findsOneWidget);
    expect(find.text('Clear Filters'), findsNothing);
  });

  testWidgets('the clear icon empties the search field', (tester) async {
    await seed(tester,
      _expense(id: 'e1', title: 'Groceries', amount: 100),
    );
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'Groc');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(find.text('Groceries'), findsOneWidget);
  });

  testWidgets('amount sort renders one flat list, not month blocks', (
    tester,
  ) async {
    await seed(tester,
      _expense(
        id: 'feb',
        title: 'February big',
        amount: 500,
        date: DateTime(2026, 2, 10),
      ),
    );
    await seed(tester,
      _expense(
        id: 'jan',
        title: 'January small',
        amount: 50,
        date: DateTime(2026, 1, 10),
      ),
    );
    await pumpScreen(tester);

    // The default date sort keeps the month headers.
    expect(find.textContaining('February 2026'), findsOneWidget);
    expect(find.textContaining('January 2026'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.sort));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amount (high to low)'));
    await tester.pumpAndSettle();

    final amounts = tester
        .widgetList<ExpenseTile>(find.byType(ExpenseTile))
        .map((tile) => tile.expense.amount)
        .toList();
    expect(amounts, [500, 50]);
    // No month headers: the 500 in February precedes the 50 in January.
    expect(find.textContaining('February 2026'), findsNothing);
    expect(find.textContaining('January 2026'), findsNothing);
  });

  testWidgets(
    'an expense whose custom category is gone appears under its fallback chip',
    (tester) async {
      // The custom category was removed (e.g. by a restore); the expense still
      // points at its id and must fall back to the stored built-in category.
      await seed(tester,
        _expense(
          id: 'orphan',
          title: 'Orphan',
          amount: 100,
          category: Category.food,
          customCategoryId: 'deleted-category',
        ),
      );
      await pumpScreen(tester);

      expect(find.text('Orphan'), findsOneWidget);

      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();

      expect(find.text('Orphan'), findsOneWidget);
    },
  );
}

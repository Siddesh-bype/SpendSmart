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
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/category_grid.dart';
import 'package:spendsmart/widgets/edit_expense_sheet.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_edit_');
    Hive.init(tempDir.path);
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(ExpenseAdapter());
    Hive.registerAdapter(CustomCategoryAdapter());
    await Hive.openBox<Expense>(StorageService.expenseBoxName);
    await Hive.openBox<CustomCategory>(StorageService.customCategoryBoxName);
    storage = StorageService();
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 10));
    } catch (_) {
      // Best effort; a failed close must not mask the test result.
    }
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Best-effort cleanup, as above.
    }
  });

  testWidgets('unticking a custom chip restores the previous grid category', (
    tester,
  ) async {
    // Tall enough that the category grid and the custom chips all lay out.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Seeded through runAsync: awaiting a Hive write directly in the test
    // body deadlocks (its completion is queued in the fake-async zone and
    // never flushed while the body is suspended on it).
    await tester.runAsync(
      () => storage.customCategoryBox.put(
        'cc',
        CustomCategory(
          id: 'cc',
          name: 'Subscriptions',
          iconCodePoint: Icons.repeat.codePoint,
          colorValue: 0xFF9AB8EE,
        ),
      ),
    );
    final expense = Expense(
      id: 'e1',
      title: 'Test expense',
      amount: 10,
      category: Category.food,
      date: DateTime(2026, 1, 15),
      isManual: true,
      isUncategorized: false,
      source: 'test',
    );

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
          home: Scaffold(body: EditExpenseSheet(expense: expense)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Category? gridCategory() => tester
        .widget<CategoryGrid>(find.byType(CategoryGrid))
        .selectedCategory;

    expect(gridCategory(), Category.food);

    final chip = find.widgetWithText(ChoiceChip, 'Subscriptions');
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(gridCategory(), isNull);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(gridCategory(), Category.food);
  }, timeout: const Timeout(Duration(seconds: 40)));

  // 1.19 second branch: once the user taps a different grid category, that
  // later pick must win -- the chip-untick restore must not resurrect the
  // pre-custom choice. Tapping the grid category itself clears the custom
  // selection (edit_expense_sheet.dart onSelect), so the chip is already
  // unticked by the time the grid pick is visible; tapping it again would
  // re-select it, which is why the untick state is asserted directly here
  // instead of tapped a second time.
  testWidgets('a later grid pick wins over the custom-chip restore', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(
      () => storage.customCategoryBox.put(
        'cc',
        CustomCategory(
          id: 'cc',
          name: 'Subscriptions',
          iconCodePoint: Icons.repeat.codePoint,
          colorValue: 0xFF9AB8EE,
        ),
      ),
    );
    final expense = Expense(
      id: 'e1',
      title: 'Test expense',
      amount: 10,
      category: Category.food,
      date: DateTime(2026, 1, 15),
      isManual: true,
      isUncategorized: false,
      source: 'test',
    );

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
          home: Scaffold(body: EditExpenseSheet(expense: expense)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Category? gridCategory() => tester
        .widget<CategoryGrid>(find.byType(CategoryGrid))
        .selectedCategory;

    final chip = find.widgetWithText(ChoiceChip, 'Subscriptions');
    expect(gridCategory(), Category.food);

    // Enter custom mode (snapshots Food as the restore candidate).
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(gridCategory(), isNull);

    // Pick a different grid category: the later pick wins outright.
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();

    expect(gridCategory(), Category.transport);
    // The grid tap unticked the custom chip, and no restore to Food/Other
    // replaced the later pick.
    expect(tester.widget<ChoiceChip>(chip).selected, isFalse);
    expect(gridCategory(), Category.transport);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

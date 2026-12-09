import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/budget.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/models/group_expense.dart';
import 'package:spendsmart/models/income.dart';
import 'package:spendsmart/models/lending.dart';
import 'package:spendsmart/models/merchant_memory.dart';
import 'package:spendsmart/models/recurring_expense.dart';
import 'package:spendsmart/models/split_group.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/home_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

/// Bounded settle instead of `pumpAndSettle`: pumps 100ms steps until no
/// frame is scheduled, failing loudly after 10 fake seconds.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_home_');
    Hive.init(tempDir.path);
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(ExpenseAdapter());
    Hive.registerAdapter(MerchantMemoryAdapter());
    Hive.registerAdapter(BudgetAdapter());
    Hive.registerAdapter(IncomeAdapter());
    Hive.registerAdapter(LendingAdapter());
    Hive.registerAdapter(RecurringExpenseAdapter());
    Hive.registerAdapter(SplitGroupAdapter());
    Hive.registerAdapter(GroupExpenseAdapter());
    Hive.registerAdapter(CustomCategoryAdapter());
    await Hive.openBox<Expense>(StorageService.expenseBoxName);
    await Hive.openBox<MerchantMemory>(StorageService.merchantBoxName);
    await Hive.openBox<Budget>(StorageService.budgetBoxName);
    await Hive.openBox<Lending>(StorageService.lendingBoxName);
    await Hive.openBox<Income>(StorageService.incomeBoxName);
    await Hive.openBox<RecurringExpense>(StorageService.recurringBoxName);
    await Hive.openBox<SplitGroup>(StorageService.splitGroupBoxName);
    await Hive.openBox<GroupExpense>(StorageService.groupExpenseBoxName);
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

  testWidgets('no budget and no income shows prompt, not a Savings figure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Fresh boxes: zero expenses and zero income. No monthlyBudget key at
    // all, so the budget is unset (0) rather than an explicit zero.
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
          home: const HomeScreen(),
        ),
      ),
    );
    await settleFrames(tester);

    // Neither figure exists to show: the header must prompt instead of
    // presenting a bare `0 - spent` as money the user has.
    expect(find.text('Savings'), findsNothing);
    expect(find.text('No budget set'), findsOneWidget);
    expect(
      find.text('Add a budget or income to see your balance'),
      findsOneWidget,
    );
    expect(find.textContaining('-₹'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

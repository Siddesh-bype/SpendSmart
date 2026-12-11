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
import 'package:spendsmart/utils/financial_period.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/money_text.dart';
import 'package:spendsmart/widgets/stat_chip.dart';

Future<void> _settle(WidgetTester tester) async {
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
    tempDir = await Directory.systemTemp.createTemp('spendsmart_home_hero_');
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

    // One very large expense and a smaller income: the hero has to render a
    // long "Total Spent" and a long negative balance at once.
    final period = FinancialPeriod.containing(DateTime.now(), 1);
    await storage.saveExpense(
      Expense(
        id: 'hero-1',
        title: 'Annual rent settlement',
        amount: 1234567.78,
        category: Category.bills,
        date: period.start.add(const Duration(days: 2)),
        isManual: true,
        isUncategorized: false,
        source: 'manual',
      ),
    );
    await storage.incomeBox.put(
      'hero-i1',
      Income(
        id: 'hero-i1',
        amount: 50000,
        source: 'Salary',
        date: period.start.add(const Duration(days: 1)),
      ),
    );
    // An uncategorized entry keeps the header's pending pill on screen, so
    // the bell has a neighbour to stay to the right of.
    await storage.saveExpense(
      Expense(
        id: 'hero-pending',
        title: 'Unknown SMS',
        amount: 120,
        category: Category.other,
        date: DateTime.now(),
        isManual: false,
        isUncategorized: true,
        source: 'sms',
      ),
    );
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

  for (final scale in const [1.0, 2.0]) {
    testWidgets(
      'hero figures stay on one left edge and shrink at ${scale}x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        SharedPreferences.setMockInitialValues({
          'onboardingDone': true,
          'currency': '₹',
          'monthlyBudget': 100000.0,
          'startingDayOfMonth': 1,
        });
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
        await _settle(tester);

        expect(tester.takeException(), isNull);

        // Header actions belong on the trailing edge at every width/scale.
        expect(find.textContaining('pending'), findsWidgets);
        expect(
          tester.getTopLeft(find.byIcon(Icons.notifications_outlined)).dx,
          greaterThan(300),
        );

        // The balance is a figure like the total, so it shares the card's left
        // edge instead of floating on the opposite one.
        final chip = find.byType(StatChip).first;
        expect(chip, findsOneWidget);
        expect(
          tester.getTopLeft(chip).dx,
          closeTo(tester.getTopLeft(find.text('Total Spent')).dx, 0.01),
        );

        // ... and nothing spills out of the card's content box.
        const cardContentRight = 360 - 16 - 24;
        expect(
          tester.getRect(chip).right,
          lessThanOrEqualTo(cardContentRight + 0.01),
        );

        // The balance amount goes through the shared scale-down path: at 2.0x
        // the rendered text is wider than the box until FittedBox shrinks it.
        final balance = find.text(
          formatMoney(50000 - 1234567.78, currency: '₹'),
        );
        expect(balance, findsOneWidget);
        final shrink = find
            .ancestor(of: balance, matching: find.byType(FittedBox))
            .first;
        expect(shrink, findsOneWidget);
        if (scale > 1.0) {
          expect(
            tester.getSize(shrink).width,
            lessThan(tester.getSize(balance).width),
          );
        }

        // The category pair further down uses the same formatter and shrink
        // path, so it cannot reintroduce a raw `NumberFormat` overflow.
        expect(find.textContaining('₹1,234,568'), findsWidgets);
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );
  }
}

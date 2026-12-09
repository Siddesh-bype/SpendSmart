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
import 'package:spendsmart/screens/add_expense_screen.dart';
import 'package:spendsmart/screens/analytics_screen.dart';
import 'package:spendsmart/screens/backup_screen.dart';
import 'package:spendsmart/screens/budget_screen.dart';
import 'package:spendsmart/screens/category_manager_screen.dart';
import 'package:spendsmart/screens/group_detail_screen.dart';
import 'package:spendsmart/screens/groups_screen.dart';
import 'package:spendsmart/screens/home_screen.dart';
import 'package:spendsmart/screens/income_screen.dart';
import 'package:spendsmart/screens/insights_screen.dart';
import 'package:spendsmart/screens/lending_screen.dart';
import 'package:spendsmart/screens/main_scaffold.dart';
import 'package:spendsmart/screens/notifications_screen.dart';
import 'package:spendsmart/screens/onboarding_screen.dart';
import 'package:spendsmart/screens/pdf_import_screen.dart';
import 'package:spendsmart/screens/pending_screen.dart';
import 'package:spendsmart/screens/recurring_expense_screen.dart';
import 'package:spendsmart/screens/report_screen.dart';
import 'package:spendsmart/screens/settings_screen.dart';
import 'package:spendsmart/screens/transactions_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/financial_period.dart';
import 'package:spendsmart/utils/theme.dart';

/// A screen plus the interaction needed before its rich sections exist.
///
/// Most screens render everything on first pump. Home builds its category
/// bars lazily as the sliver scrolls into view, Analytics keeps its category
/// rows on a second tab, so those need a prepare step or the assertion only
/// ever sees the top of the page.
class _Screen {
  const _Screen(this.build, {this.prepare});

  final Widget Function() build;
  final Future<void> Function(WidgetTester tester)? prepare;
}

SplitGroup _flatmates() => SplitGroup(
  id: 'g1',
  name: 'Flatmates',
  participants: [
    Participant(id: 'p1', name: 'Me', avatarColorValue: 0xFF123B5D),
    Participant(
      id: 'p2',
      name: 'A very long roommate name',
      avatarColorValue: 0xFF0F766E,
    ),
    Participant(id: 'p3', name: 'Sam', avatarColorValue: 0xFF9AB8EE),
  ],
  createdAt: DateTime(2026, 1, 1),
  myParticipantId: 'p1',
);

Future<void> _prepareHome(WidgetTester tester) async {
  // The category bars are a sliver further down; until it scrolls in it is
  // not built, so its Row never lays out.
  await tester.scrollUntilVisible(
    find.text('Home renovation and garden supplies'),
    200,
  );
  await tester.scrollUntilVisible(find.text('This month, day by day'), 200);
  // Open the calendar so its day cells are laid out too (collapsed by default).
  await tester.tap(find.text('This month, day by day'));
  await tester.pump();
}

Future<void> _prepareAnalytics(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(Tab, 'Categories'));
  await tester.pump(const Duration(milliseconds: 400));
}

final Map<String, _Screen> _screens = {
  'main': _Screen(() => const MainScaffold()),
  'home': _Screen(() => const HomeScreen(), prepare: _prepareHome),
  'analytics': _Screen(() => const AnalyticsScreen(), prepare: _prepareAnalytics),
  'budget': _Screen(() => const BudgetScreen()),
  'groups': _Screen(() => const GroupsScreen()),
  'settings': _Screen(() => const SettingsScreen()),
  'add expense': _Screen(() => const AddExpenseScreen()),
  'transactions': _Screen(() => const TransactionsScreen()),
  'lending': _Screen(() => const LendingScreen()),
  'income': _Screen(() => const IncomeScreen()),
  'recurring': _Screen(() => const RecurringExpenseScreen()),
  'insights': _Screen(() => const InsightsScreen()),
  'PDF import': _Screen(() => const PdfImportScreen()),
  'pending': _Screen(() => const PendingScreen()),
  'notifications': _Screen(() => const NotificationsScreen()),
  'report': _Screen(() => const ReportScreen()),
  'backup': _Screen(() => const BackupScreen()),
  'category manager': _Screen(() => const CategoryManagerScreen()),
  'onboarding': _Screen(() => const OnboardingScreen()),
  'group detail': _Screen(() => GroupDetailScreen(group: _flatmates())),
};

const Map<String, Object> _prefs = {
  'onboardingDone': true,
  'currency': '₹',
  'monthlyBudget': 50000.0,
  'startingDayOfMonth': 1,
};

/// Writes one rich dataset into the real boxes so every screen renders its
/// populated branches instead of empty states.
Future<void> _seed(StorageService storage) async {
  final now = DateTime.now();
  final period = FinancialPeriod.containing(now, 1);

  await storage.saveCustomCategory(
    CustomCategory(
      id: 'cc-long',
      name: 'Home renovation and garden supplies',
      iconCodePoint: Icons.home_work_outlined.codePoint,
      colorValue: 0xFF6A4C93,
    ),
  );

  final expenses = [
    Expense(
      id: 'e1',
      title: 'Groceries',
      amount: 2450.75,
      category: Category.food,
      date: period.start.add(const Duration(days: 2)),
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    ),
    // In the previous period: exercises the month-over-month paths.
    Expense(
      id: 'e2',
      title: 'Electricity',
      amount: 123456.78,
      category: Category.bills,
      date: period.previous.start.add(const Duration(days: 2)),
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    ),
    Expense(
      id: 'e3',
      title: 'Paint',
      amount: 999.5,
      category: Category.other,
      customCategoryId: 'cc-long',
      date: now.subtract(const Duration(days: 1)),
      isManual: true,
      isUncategorized: false,
      source: 'manual',
    ),
    Expense(
      id: 'e4',
      title: 'Unknown SMS',
      amount: 120,
      category: Category.other,
      date: now,
      isManual: false,
      isUncategorized: true,
      source: 'sms',
    ),
  ];
  for (final expense in expenses) {
    await storage.saveExpense(expense);
  }

  await storage.saveBudget(Budget(category: Category.food, monthlyLimit: 5000));

  await storage.incomeBox.put(
    'i1',
    Income(
      id: 'i1',
      amount: 50000,
      source: 'Salary',
      date: period.start.add(const Duration(days: 1)),
    ),
  );

  await storage.saveSplitGroup(_flatmates());

  // One lending and one recurring rule so LendingScreen and
  // RecurringExpenseScreen render their populated states instead of empty
  // states (runs in setUpAll's real zone, like the writes above).
  await storage.saveLending(
    Lending(
      id: 'l1',
      friendName: 'Asha',
      amount: 750,
      isIGave: true,
      date: now.subtract(const Duration(days: 3)),
      note: 'Split from: Dinner',
    ),
  );
  await storage.recurringBox.put(
    'r1',
    RecurringExpense(
      id: 'r1',
      title: 'Rent',
      amount: 12000,
      category: Category.bills,
      frequency: 'monthly',
      startDate: period.start,
      nextDue: now.add(const Duration(days: 7)),
    ),
  );
  await storage.saveGroupExpense(
    GroupExpense(
      id: 'ge1',
      groupId: 'g1',
      description: 'Internet',
      totalAmount: 1800,
      paidBy: 'p1',
      date: now.subtract(const Duration(days: 2)),
      shares: [
        ParticipantShare(participantId: 'p1', amount: 600),
        ParticipantShare(participantId: 'p2', amount: 600),
        ParticipantShare(participantId: 'p3', amount: 600),
      ],
    ),
  );
}

/// `takeException` hands back one error at a time and clears it, so a single
/// call would hide every overflow after the first.
List<Object> _drainExceptions(WidgetTester tester) {
  final errors = <Object>[];
  for (
    Object? error = tester.takeException();
    error != null;
    error = tester.takeException()
  ) {
    errors.add(error);
  }
  return errors;
}

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_seeded_');
    Hive.init(tempDir.path);
    // Every adapter before any write: Budget and Expense serialize Category.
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
    await _seed(storage);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  for (final scale in const [1.2, 2.0]) {
    for (final themeEntry in <String, ThemeData>{
      'light': AppTheme.lightTheme,
      'dark': AppTheme.darkTheme,
    }.entries) {
      group('${scale}x ${themeEntry.key}', () {
        // One test per screen so a failure names the screen and the remaining
        // screens still run.
        for (final entry in _screens.entries) {
          testWidgets(
            '${entry.key} fits at ${scale}x ${themeEntry.key}',
            (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(
            tester.platformDispatcher.clearTextScaleFactorTestValue,
          );

          SharedPreferences.setMockInitialValues(_prefs);
          final preferences = await SharedPreferences.getInstance();

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                storageServiceProvider.overrideWithValue(storage),
                sharedPreferencesProvider.overrideWithValue(preferences),
              ],
              child: MaterialApp(
                theme: themeEntry.value,
                home: MediaQuery(
                  // Second copy of the scale: the platform value covers
                  // widgets that read it directly, this covers the subtree.
                  data: MediaQueryData(
                    size: const Size(360, 800),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: entry.value.build(),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));

          final errors = _drainExceptions(tester);

          final prepare = entry.value.prepare;
          if (prepare != null) {
            await prepare(tester);
            await tester.pump(const Duration(milliseconds: 400));
            errors.addAll(_drainExceptions(tester));
          }

          expect(
            errors,
            isEmpty,
            reason:
                '${entry.key} overflowed at ${scale}x ${themeEntry.key}',
          );
          },
          );
        }
      });
    }
  }
}

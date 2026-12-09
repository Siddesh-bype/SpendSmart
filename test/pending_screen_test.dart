import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/models/merchant_memory.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/merchant_memory_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/pending_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _PendingStorage extends StorageService {
  _PendingStorage(
    this.expenses, {
    this.memory = const {},
    this.saveGate,
  });

  final List<Expense> expenses;
  final Map<String, Category> memory;

  /// When set, saves block until the test completes it (busy-state checks).
  final Completer<void>? saveGate;

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  Future<void> saveExpense(Expense expense) async {
    await saveGate?.future;
    expenses.removeWhere((e) => e.id == expense.id);
    expenses.add(expense);
  }

  @override
  Category? lookupMerchantCategory(String rawMerchant) =>
      memory[rawMerchant];

  // The batch flow snapshots previous merchant memory through
  // getMerchantMemory directly (and restores via deleteMerchantMemory on
  // Undo); the real implementations read the Hive merchant box, which this
  // fake never opens.
  @override
  MerchantMemory? getMerchantMemory(String merchantName) {
    final category = memory[merchantName];
    if (category == null) return null;
    return MerchantMemory(
      merchantName: merchantName,
      category: category,
      lastUsed: DateTime(2026, 1, 1),
    );
  }

  @override
  Future<void> deleteMerchantMemory(String merchantName) async {}
}

class _OkMerchantNotifier extends MerchantMemoryNotifier {
  @override
  List<MerchantMemory> build() => const [];

  @override
  Future<void> correctMerchant(String name, Category category) async {}
}

class _FailingMerchantNotifier extends MerchantMemoryNotifier {
  @override
  List<MerchantMemory> build() => const [];

  @override
  Future<void> correctMerchant(String name, Category category) async {
    throw StateError('merchant memory unavailable');
  }
}

void main() {
  testWidgets('a failed merchant rule still reports the expense as saved', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = _PendingStorage([
      Expense(
        id: 'pending',
        title: 'Mystery charge',
        amount: 50,
        category: Category.other,
        date: DateTime(2026, 7, 10),
        isManual: false,
        isUncategorized: true,
        source: 'sms',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
          merchantNotifierProvider.overrideWith(_FailingMerchantNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Food'));
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    // The expense save succeeded; only the merchant rule failed.
    expect(
      find.textContaining('Expense saved, but the merchant rule'),
      findsOneWidget,
    );
  });

  testWidgets('Apply All shows a busy state and Undo restores categories', (
    tester,
  ) async {
    // Tall surface: the auto-categorize sheet's Apply All button sits below
    // the default 800x600 test surface and its tap would miss.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final gate = Completer<void>();
    Expense pendingExpense(String id, String title) => Expense(
      id: id,
      title: title,
      amount: 50,
      category: Category.other,
      date: DateTime(2026, 7, 10),
      isManual: false,
      isUncategorized: true,
      source: 'sms',
    );
    final storage = _PendingStorage(
      [pendingExpense('p1', 'Swiggy'), pendingExpense('p2', 'Uber')],
      memory: {'Swiggy': Category.food, 'Uber': Category.transport},
      saveGate: gate,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
          merchantNotifierProvider.overrideWith(_OkMerchantNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Auto-Categorize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Apply All (2 Transactions)'), findsOneWidget);

    // The button sits far down the sheet's scroll area; reveal it first.
    // Stepped pumps, not pumpAndSettle: the open sheet animates perpetually.
    await tester.ensureVisible(
      find.textContaining('Apply All (2 Transactions)'),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.textContaining('Apply All (2 Transactions)'));
    await tester.pump();

    // The first save is blocked on the gate: the sheet stays open with its
    // button disabled and showing progress.
    final applyingButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Applying...'),
    );
    expect(applyingButton.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.textContaining('Apply All'), findsNothing);
    expect(
      find.text('Successfully auto-categorized 2 transactions!'),
      findsOneWidget,
    );
    expect(storage.expenses.every((e) => !e.isUncategorized), isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Undid 2 auto-categorizations'), findsOneWidget);
    expect(storage.expenses.every((e) => e.isUncategorized), isTrue);
    expect(
      storage.expenses.every((e) => e.category == Category.other),
      isTrue,
    );
  });

  testWidgets('Apply All still counts and undoes when only merchant rules fail', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Expense pendingExpense(String id, String title) => Expense(
      id: id,
      title: title,
      amount: 50,
      category: Category.other,
      date: DateTime(2026, 7, 10),
      isManual: false,
      isUncategorized: true,
      source: 'sms',
    );
    final storage = _PendingStorage(
      [pendingExpense('p1', 'Swiggy'), pendingExpense('p2', 'Uber')],
      memory: {'Swiggy': Category.food, 'Uber': Category.transport},
    );

    // Tall surface: the auto-categorize sheet's Apply All button sits below
    // the default 800x600 test surface and its tap would miss.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
          merchantNotifierProvider.overrideWith(_FailingMerchantNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Auto-Categorize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The button sits far down the sheet's scroll area; reveal it first.
    // Stepped pumps, not pumpAndSettle: the open sheet animates perpetually.
    await tester.ensureVisible(
      find.textContaining('Apply All (2 Transactions)'),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.textContaining('Apply All (2 Transactions)'));
    await tester.pumpAndSettle();

    // Both expenses were categorized; only the reminders failed. The batch
    // used to report them as unsaved and withhold Undo for them.
    expect(
      find.textContaining('2 categorized, but 2 merchant reminders'),
      findsOneWidget,
    );
    expect(storage.expenses.every((e) => !e.isUncategorized), isTrue);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Undid 2 auto-categorizations'),
      findsOneWidget,
    );
    expect(storage.expenses.every((e) => e.isUncategorized), isTrue);
  });
}

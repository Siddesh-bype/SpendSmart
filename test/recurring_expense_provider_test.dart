import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/models/recurring_expense.dart';
import 'package:spendsmart/providers/expense_provider.dart';
import 'package:spendsmart/providers/recurring_expense_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/services/storage_service.dart';

/// The rule box must be real Hive (the notifier writes through
/// [HiveObject.save]); expense storage stays in memory so assertions read the
/// provider's own state rather than a second source of truth.
class _MemoryStorage extends StorageService {
  final List<Expense> expenses = [];

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  Future<void> saveExpense(Expense expense) async {
    expenses.removeWhere((e) => e.id == expense.id);
    expenses.add(expense);
  }

  @override
  Future<void> saveExpenses(Iterable<Expense> toSave) async {
    for (final e in toSave) {
      await saveExpense(e);
    }
  }

  @override
  Future<void> deleteExpense(String id) async {
    expenses.removeWhere((e) => e.id == id);
  }
}

RecurringExpense _rule({
  required String id,
  required DateTime startDate,
  String frequency = 'monthly',
  bool isActive = true,
}) => RecurringExpense(
  id: id,
  title: 'Rule $id',
  amount: 250,
  category: Category.bills,
  frequency: frequency,
  startDate: startDate,
  nextDue: startDate,
  isActive: isActive,
);

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

void main() {
  late Directory tempDir;
  late ProviderContainer container;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_recurring_');
    Hive.init(tempDir.path);
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(RecurringExpenseAdapter());
    await Hive.openBox<RecurringExpense>(StorageService.recurringBoxName);
  });

  setUp(() {
    container = ProviderContainer(
      overrides: [storageServiceProvider.overrideWithValue(_MemoryStorage())],
    );
  });

  tearDown(() async {
    container.dispose();
    await Hive.box<RecurringExpense>(StorageService.recurringBoxName).clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test(
    'resuming after a three-month pause generates no back-dated '
    'expenses and jumps nextDue to the first occurrence not before today',
    () async {
      final today = _today();
      // Anchor on a day of the month other than today's, so the first occurrence
      // after the pause is strictly in the future and the expected nextDue is
      // unambiguous whatever today's date is. Days 1-28 exist in every month.
      final anchorDay = (today.day % 28) + 1;
      final start = DateTime(today.year, today.month - 3, anchorDay);

      final rules = container.read(recurringExpenseProvider.notifier);
      final expenses = container.read(expenseProvider.notifier);
      await rules.add(_rule(id: 'paused', startDate: start, isActive: false));

      final resumed = await rules.toggleActive('paused', now: today);
      expect(resumed, isTrue);

      final expectedNextDue = anchorDay > today.day
          ? DateTime(today.year, today.month, anchorDay)
          : DateTime(today.year, today.month + 1, anchorDay);
      final rule = container.read(recurringExpenseProvider).single;
      expect(rule.nextDue, expectedNextDue);
      expect(rule.isActive, isTrue);

      await rules.generateDueExpenses(expenses, now: today);
      final generated = container.read(expenseProvider);
      expect(generated.where((e) => e.date.isBefore(today)), isEmpty);
      expect(generated, isEmpty);
    },
  );

  test('a rule whose nextDue is today generates exactly one expense', () async {
    final today = _today();
    final rules = container.read(recurringExpenseProvider.notifier);
    final expenses = container.read(expenseProvider.notifier);
    await rules.add(_rule(id: 'due', startDate: today));

    await rules.generateDueExpenses(expenses, now: today);

    final generated = container.read(expenseProvider);
    expect(generated, hasLength(1));
    expect(generated.single.date, today);
    expect(generated.single.id, startsWith('recurring:due:'));
    expect(generated.single.source, 'recurring');
    expect(
      container.read(recurringExpenseProvider).single.nextDue.isAfter(today),
      isTrue,
    );
  });

  test('a legacy timed nextDue still charges on its own day', () async {
    // Rules created before dates were normalised carry a time-of-day. The
    // comparison against today must ignore it, or the charge slips a day.
    final today = _today();
    final rules = container.read(recurringExpenseProvider.notifier);
    final expenses = container.read(expenseProvider.notifier);
    await rules.add(_rule(id: 'timed', startDate: today));

    final rule = container.read(recurringExpenseProvider).single;
    rule.nextDue = DateTime(today.year, today.month, today.day, 14, 30);
    await rule.save();

    await rules.generateDueExpenses(expenses, now: today);

    final generated = container.read(expenseProvider);
    expect(generated, hasLength(1));
    expect(generated.single.date, today);
    // The advanced cursor is date-only again, so the next run compares cleanly.
    expect(container.read(recurringExpenseProvider).single.nextDue.hour, 0);
  });

  test(
    'running generateDueExpenses twice leaves exactly one expense',
    () async {      final today = _today();
      final rules = container.read(recurringExpenseProvider.notifier);
      final expenses = container.read(expenseProvider.notifier);
      await rules.add(_rule(id: 'once', startDate: today));

      await rules.generateDueExpenses(expenses, now: today);
      await rules.generateDueExpenses(expenses, now: today);
      expect(container.read(expenseProvider), hasLength(1));

      // Rewinding the cursor and running again must still be a no-op: the
      // occurrence id is deterministic, so the duplicate is dropped by id.
      final rule = container.read(recurringExpenseProvider).single;
      rule.nextDue = today;
      await rule.save();
      await rules.generateDueExpenses(expenses, now: today);

      expect(container.read(expenseProvider), hasLength(1));
    },
  );

  test(
    'editing only the amount preserves nextDue and the paused state',
    () async {
    final today = _today();
    final nextDue = today.add(const Duration(days: 10));
    final rules = container.read(recurringExpenseProvider.notifier);
    await rules.add(
      _rule(id: 'amount-only', startDate: today, isActive: false),
    );
    final stored = container.read(recurringExpenseProvider).single;
    stored.nextDue = nextDue;
    await stored.save();

    final saved = await rules.update(
      RecurringExpense(
        id: 'amount-only',
        title: 'Renamed',
        amount: 999,
        category: Category.food,
        frequency: 'monthly',
        startDate: today,
        nextDue: nextDue,
        // Deliberately wrong: update must restore the stored active state.
        isActive: true,
      ),
      now: today,
    );

    expect(saved, isNotNull);
    expect(saved!.id, 'amount-only');
    expect(saved.amount, 999);
    expect(saved.nextDue, nextDue);
    expect(saved.isActive, isFalse);
    expect(container.read(recurringExpenseProvider), hasLength(1));
    },
  );

  test(
    'editing the start date forward sets nextDue to the new start and '
    'preserves the paused state',
    () async {
      final today = _today();
      final newStart = today.add(const Duration(days: 5));
      final rules = container.read(recurringExpenseProvider.notifier);
      await rules.add(
        _rule(
          id: 'forward',
          startDate: today.subtract(const Duration(days: 30)),
          isActive: false,
        ),
      );

      final saved = await rules.update(
        RecurringExpense(
          id: 'forward',
          title: 'Rule forward',
          amount: 250,
          category: Category.bills,
          frequency: 'monthly',
          startDate: newStart,
          nextDue: today,
          isActive: false,
        ),
        now: today,
      );

      expect(saved!.nextDue, newStart);
      expect(saved.isActive, isFalse);
      expect(container.read(recurringExpenseProvider), hasLength(1));
    },
  );

  test(
    'editing the start date into the past recomputes nextDue to the first '
    'occurrence not before today and back-charges nothing',
    () async {
      final today = _today();
      // Anchor unlike today.day (see the resume test) so the expected date
      // is unambiguous: 1-28 exists in every month, never equals today.day.
      final anchorDay = (today.day % 28) + 1;
      final pastStart = DateTime(today.year, today.month - 3, anchorDay);
      final rules = container.read(recurringExpenseProvider.notifier);
      final expenses = container.read(expenseProvider.notifier);
      await rules.add(_rule(id: 'backward', startDate: today));

      final saved = await rules.update(
        RecurringExpense(
          id: 'backward',
          title: 'Rule backward',
          amount: 250,
          category: Category.bills,
          frequency: 'monthly',
          startDate: pastStart,
          nextDue: today,
          isActive: true,
        ),
        now: today,
      );

      final expectedNextDue = anchorDay > today.day
          ? DateTime(today.year, today.month, anchorDay)
          : DateTime(today.year, today.month + 1, anchorDay);
      expect(saved!.nextDue, expectedNextDue);
      expect(saved.isActive, isTrue);

      // The recomputed cursor is in the future, so generating now must not
      // charge the three skipped months.
      await rules.generateDueExpenses(expenses, now: today);
      expect(container.read(expenseProvider), isEmpty);
    },
  );

  test('a rule resumed on its own due day still charges today', () async {
    final today = _today();
    final rules = container.read(recurringExpenseProvider.notifier);
    final expenses = container.read(expenseProvider.notifier);
    await rules.add(
      _rule(id: 'resume-today', startDate: today, isActive: false),
    );

    final resumed = await rules.toggleActive('resume-today', now: today);
    expect(resumed, isTrue);
    // "Not before today", never "after today".
    expect(container.read(recurringExpenseProvider).single.nextDue, today);

    await rules.generateDueExpenses(expenses, now: today);
    final generated = container.read(expenseProvider);
    expect(generated, hasLength(1));
    expect(generated.single.date, today);
  });
}

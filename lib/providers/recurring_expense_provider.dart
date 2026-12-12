import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import '../models/recurring_expense.dart';
import '../models/expense.dart';
import '../models/category.dart';
import 'expense_provider.dart';
import 'service_provider.dart';
import '../utils/date_extension.dart';

final recurringExpenseProvider =
    NotifierProvider<RecurringExpenseNotifier, List<RecurringExpense>>(
  RecurringExpenseNotifier.new,
);

class RecurringExpenseNotifier extends Notifier<List<RecurringExpense>> {
  Box<RecurringExpense> get _box => ref.read(storageServiceProvider).recurringBox;

  @override
  List<RecurringExpense> build() =>
      _box.values.toList()..sort((a, b) => a.title.compareTo(b.title));

  Future<void> add(RecurringExpense r) async {
    await _box.put(r.id, r);
    _refresh();
  }

  Future<void> delete(String id) async {
    await _box.delete(id);
    _refresh();
  }

  /// Replaces the rule with the same id, preserving its id and active state.
  /// Returns null (and writes nothing) when the rule no longer exists.
  ///
  /// Only a schedule change (start date or frequency) moves `nextDue`: it is
  /// recomputed as the first occurrence on or after today, so editing a rule
  /// back into the past never back-charges the periods in between. A
  /// title/amount/category-only edit keeps the existing `nextDue` untouched,
  /// even if it is already past due and waiting for the next generation run.
  Future<RecurringExpense?> update(
    RecurringExpense updated, {
    DateTime? now,
  }) async {
    final existing = _box.get(updated.id);
    if (existing == null) return null;
    final scheduleChanged =
        dateOnly(updated.startDate) != dateOnly(existing.startDate) ||
        updated.frequency != existing.frequency;
    updated.isActive = existing.isActive;
    updated.nextDue = scheduleChanged
        ? firstOccurrenceOnOrAfter(
            updated,
            dateOnly(now ?? DateTime.now()),
          )
        : existing.nextDue;
    await _box.put(updated.id, updated);
    _refresh();
    return updated;
  }

  /// First occurrence of [rule] on or after [today] (date-only), walking
  /// forward from the rule's start date. A future start date is its own first
  /// occurrence. The walk is capped by [_maxSteps] and stops if a step fails
  /// to advance, mirroring [_occurrences], so a malformed frequency cannot
  /// spin forever.
  static DateTime firstOccurrenceOnOrAfter(
    RecurringExpense rule,
    DateTime today,
  ) {
    final day = dateOnly(today);
    var last = dateOnly(rule.startDate);
    for (final occurrence in _occurrences(rule, rule.startDate)) {
      last = occurrence;
      if (!occurrence.isBefore(day)) return occurrence;
    }
    return last;
  }

  /// Flips the rule and returns whether it is now active.
  ///
  /// Resuming skips the occurrences that passed while it was paused: charging
  /// them would back-date months of expenses the user never saw. The first
  /// occurrence that is *not before* today is kept, not the first after, so
  /// resuming on the due day still owes today's charge.
  Future<bool> toggleActive(String id, {DateTime? now}) async {
    final r = _box.get(id);
    if (r == null) return false;
    final resumed = !r.isActive;
    r.isActive = resumed;
    if (resumed) {
      final today = dateOnly(now ?? DateTime.now());
      for (final occurrence in _occurrences(r, r.nextDue)) {
        if (occurrence.isBefore(today)) continue;
        // Keep the first occurrence not before today. Assigning it (rather
        // than only when it is after the stored cursor) also strips any
        // legacy time-of-day from the cursor; when the cursor is already
        // that occurrence — e.g. a rule paused before its first, future
        // occurrence — the day does not move, so no charge is skipped.
        r.nextDue = occurrence;
        break;
      }
    }
    await r.save();
    _refresh();
    return resumed;
  }

  /// Guards against two runs reading the same [RecurringExpense.nextDue]
  /// before either has written it back.
  bool _generating = false;
  bool _rerunRequested = false;
  DateTime? _pendingNow;

  /// Upper bound on date steps walked for one rule.
  static const _maxSteps = 4000;

  /// Dates the rule falls on, starting at [from].
  ///
  /// Date-only at the source: [from] and every step are normalised with
  /// [dateOnly], so a legacy rule whose stored cursor carries a time-of-day
  /// still yields midnight occurrences (which compare correctly against a
  /// date-only today). Stops as soon as a step fails to advance so a
  /// malformed frequency cannot spin forever.
  static Iterable<DateTime> _occurrences(
    RecurringExpense r,
    DateTime from,
  ) sync* {
    var cursor = dateOnly(from);
    for (var step = 0; step < _maxSteps; step++) {
      yield cursor;
      final next = dateOnly(r.computeNextDue(cursor));
      if (!next.isAfter(cursor)) return;
      cursor = next;
    }
  }

  /// Occurrences generated per rule per run.
  ///
  /// A daily rule left dormant for two years is 700 expenses, and the old
  /// unbounded loop wrote every one of them on the frame after launch. The cap
  /// spreads a long backlog over successive launches instead of freezing the
  /// first one; the remainder is still generated, just not all at once.
  static const _maxOccurrencesPerRun = 60;

  /// Called on app startup. Generates Expense entries for any recurring
  /// expenses that are past due, then advances their nextDue date.
  ///
  /// Occurrence ids are derived from the rule id and the due date, so a run
  /// interrupted midway — the app killed between the expense write and the
  /// nextDue write — regenerates the same id and is dropped as a duplicate
  /// rather than charging the user twice.
  Future<void> generateDueExpenses(
    ExpenseNotifier expenseNotifier, {
    DateTime? now,
  }) async {
    if (_generating) {
      _rerunRequested = true;
      if (now != null) _pendingNow = now;
      return;
    }
    _generating = true;
    try {
      var runNow = now;
      do {
        _rerunRequested = false;
        final passNow = runNow;
        _pendingNow = null;
        final today = dateOnly(passNow ?? DateTime.now());
        final due = <Expense>[];
        final advanced = <RecurringExpense, DateTime>{};

        for (final r in _box.values) {
          if (!r.isActive) continue;
          final occurrences = _occurrences(r, r.nextDue)
              .takeWhile((d) => !d.isAfter(today))
              .take(_maxOccurrencesPerRun)
              .toList();
          if (occurrences.isEmpty) continue;

          for (final date in occurrences) {
            due.add(
              Expense(
                id: _occurrenceId(r.id, date),
                title: r.title,
                amount: r.amount,
                category: r.category,
                date: date,
                note: 'Auto-generated recurring (${r.frequency})',
                isManual: false,
                isUncategorized: false,
                source: 'recurring',
              ),
            );
          }

          // A frequency that fails to advance must not move the cursor, or the
          // occurrence would be regenerated (and dropped as a duplicate) forever.
          final next = r.computeNextDue(occurrences.last);
          if (next.isAfter(occurrences.last)) advanced[r] = dateOnly(next);
        }

        // Expenses must land before nextDue advances: occurrence ids are
        // deterministic, so an app kill after the expense write but before the
        // cursor save regenerates the same ids next launch and dedup drops them.
        // The reverse order would silently skip the occurrences forever.
        if (due.isNotEmpty) await expenseNotifier.addMissingById(due);
        for (final entry in advanced.entries) {
          entry.key.nextDue = entry.value;
          await entry.key.save();
        }
        _refresh();
        runNow = _pendingNow ?? now;
      } while (_rerunRequested);
    } finally {
      _rerunRequested = false;
      _pendingNow = null;
      _generating = false;
    }
  }

  static String _occurrenceId(String ruleId, DateTime due) =>
      'recurring:$ruleId:${due.year.toString().padLeft(4, '0')}-'
      '${due.month.toString().padLeft(2, '0')}-'
      '${due.day.toString().padLeft(2, '0')}';

  void _refresh() {
    state = _box.values.toList()..sort((a, b) => a.title.compareTo(b.title));
  }
}

/// Helper to quickly build a RecurringExpense from form inputs.
RecurringExpense buildRecurring({
  required String title,
  required double amount,
  required Category category,
  required String frequency,
  required DateTime startDate,
}) {
  return RecurringExpense(
    id:        const Uuid().v4(),
    title:     title,
    amount:    amount,
    category:  category,
    frequency: frequency,
    startDate: startDate,
    nextDue:   startDate,
  );
}

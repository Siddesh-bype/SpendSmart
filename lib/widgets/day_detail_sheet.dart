import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';
import '../providers/daily_goal_provider.dart';
import '../providers/expense_category_provider.dart';
import '../providers/expense_provider.dart';
import '../utils/date_extension.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../utils/validation.dart';
import 'edit_expense_sheet.dart';
import 'money_text.dart';

/// What happened on one day, and the limit set for it.
///
/// Opened from the calendar. Keeps the day's transactions and its goal in one
/// place, so setting a limit does not mean leaving the screen to find out what
/// was already spent.
class DayDetailSheet extends ConsumerStatefulWidget {
  const DayDetailSheet({
    super.key,
    required this.day,
    required this.expenses,
    required this.currency,
  });

  final DateTime day;

  /// Expenses for [day] only; the caller filters.
  final List<Expense> expenses;
  final String currency;

  @override
  ConsumerState<DayDetailSheet> createState() => _DayDetailSheetState();
}

class _DayDetailSheetState extends ConsumerState<DayDetailSheet> {
  Future<void> _editGoal(double? current) async {
    final saved = await showDialog<double?>(
      context: context,
      builder: (_) => _GoalDialog(
        day: widget.day,
        currency: widget.currency,
        current: current,
      ),
    );

    if (saved == null || !mounted) return;
    await ref.read(dailyGoalProvider.notifier).setGoal(widget.day, saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final goals = ref.watch(dailyGoalProvider);
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final goal = goals[DailyGoalNotifier.keyFor(widget.day)];

    // Rows refresh from the provider, not the caller's snapshot, or an edit
    // made in the sheet below would leave stale amounts here until reopened.
    // The caller (Home) hands in a narrower list than "all expenses that
    // day" — current-period, categorized only — so keep exactly those
    // expense ids and swap each snapshot for its live row, dropping a row
    // whose edit moved it off this day. A missing id means deleted, except
    // when the provider holds nothing at all (sheet pumped directly in a
    // test harness), where the snapshot is the only source.
    final allExpenses = ref.watch(expenseProvider);
    final byId = {for (final expense in allExpenses) expense.id: expense};
    final dayExpenses = <Expense>[];
    for (final snapshot in widget.expenses) {
      final live = byId[snapshot.id];
      if (live != null) {
        if (isSameDay(live.date, widget.day)) dayExpenses.add(live);
      } else if (allExpenses.isEmpty) {
        dayExpenses.add(snapshot);
      }
    }

    final spent = dayExpenses.fold(0.0, (sum, e) => sum + e.amount);
    final overGoal = goal != null && spent > goal;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              DateFormat('EEEE, d MMMM').format(widget.day),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                MoneyText(
                  spent,
                  currency: widget.currency,
                  size: AppType.title,
                  weight: FontWeight.w700,
                  color: overGoal ? scheme.error : scheme.ink,
                ),
                if (goal != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'of ${widget.currency}${goal.toStringAsFixed(0)}',
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ],
            ),
            if (goal != null) ...[
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (spent / goal).clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: scheme.elevated,
                  color: overGoal ? scheme.error : scheme.success,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                overGoal
                    ? '${widget.currency}${(spent - goal).toStringAsFixed(0)} over the goal'
                    : '${widget.currency}${(goal - spent).toStringAsFixed(0)} left',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: overGoal ? scheme.error : scheme.success,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _editGoal(goal);
                },
                icon: const Icon(Icons.flag_outlined, size: 16),
                label: Text(goal == null ? 'Set a goal' : 'Edit goal'),
              ),
            ),
            const Divider(height: AppSpacing.xl),
            if (dayExpenses.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  'Nothing spent on this day.',
                  style: theme.textTheme.labelMedium,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: dayExpenses.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final expense = dayExpenses[index];
                    final category = catalog.resolve(expense);
                    return ListTile(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          // EditExpenseSheet guards unsaved input with a
                          // PopScope, which drag/barrier dismissal bypasses.
                          isDismissible: false,
                          enableDrag: false,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                          ),
                          builder: (_) => EditExpenseSheet(expense: expense),
                        );
                      },
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        category.icon,
                        color: category.themeColor(scheme),
                        size: 20,
                      ),
                      title: Text(
                        expense.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                      trailing: MoneyText(
                        expense.amount,
                        currency: widget.currency,
                        decimals: true,
                        size: AppType.body,
                        weight: FontWeight.w600,
                        color: scheme.ink,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Goal-edit dialog content. Owns its controller so disposal happens with
/// the widget State, after the exit animation has finished rebuilding it.
class _GoalDialog extends StatefulWidget {
  const _GoalDialog({
    required this.day,
    required this.currency,
    required this.current,
  });

  final DateTime day;
  final String currency;
  final double? current;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.current == null ? '' : widget.current!.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Goal for ${DateFormat('d MMM').format(widget.day)}'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily limit',
            prefixText: '${widget.currency} ',
          ),
          validator: (value) => parsePositiveAmount(value ?? '') == null
              ? 'Enter an amount above zero'
              : null,
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.pop(context, 0.0),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.pop(
              context,
              parsePositiveAmount(_controller.text),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

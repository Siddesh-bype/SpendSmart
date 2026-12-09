import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';
import '../utils/design.dart';
import '../utils/financial_period.dart';
import '../utils/theme.dart';

/// A grid showing how much was spent each day of a [FinancialPeriod].
///
/// Spend is encoded twice on purpose: as a tinted background and as the amount
/// itself. Colour alone would fail for colour-blind users and in bright sun,
/// and the number alone makes it hard to spot the expensive days at a glance.
///
/// The grid walks the period, not the calendar month. With a custom starting
/// day those differ, and rendering the calendar month instead left the days
/// before the start looking empty while the days after the month boundary --
/// which the totals above the calendar *do* count -- had no cell at all.
class SpendingCalendar extends StatelessWidget {
  const SpendingCalendar({
    super.key,
    required this.period,
    required this.selectedDay,
    required this.expenses,
    required this.currency,
    required this.onDaySelected,
    this.lastSelectableDay,
    this.goals = const {},
  });

  /// The cycle to render, one cell per day.
  final FinancialPeriod period;
  final DateTime selectedDay;

  /// Expenses to sum per day. Anything outside [period] is ignored.
  final List<Expense> expenses;
  final String currency;
  final ValueChanged<DateTime> onDaySelected;

  /// Days after this are shown greyed and are not tappable. Null means the
  /// whole period is selectable.
  final DateTime? lastSelectableDay;

  /// Per-day limits keyed 'YYYY-MM-DD'. Days with one get a marker, and go red
  /// when spending passes it.
  final Map<String, double> goals;

  static const _cellSpacing = 3.0;

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);

    // DateTime.weekday is 1=Mon..7=Sun, and the grid starts on Monday.
    final leadingBlanks = period.start.weekday - 1;

    final totals = <String, double>{};
    for (final expense in expenses) {
      if (!period.contains(expense.date)) continue;
      final key = _dayKey(expense.date);
      totals[key] = (totals[key] ?? 0) + expense.amount;
    }
    // Scaled against the busiest day, so the ramp is readable whether the
    // period peaks at 200 or 20,000.
    final busiest = totals.values.fold(0.0, (a, b) => a > b ? a : b);

    final days = [
      for (var i = 0; i < period.totalDays; i++)
        DateTime(period.start.year, period.start.month, period.start.day + i),
    ];

    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (final date in days)
        _dayCell(
          context,
          theme,
          scheme,
          date,
          totals[_dayKey(date)] ?? 0,
          busiest,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: _cellSpacing,
          crossAxisSpacing: _cellSpacing,
          padding: EdgeInsets.zero,
          children: cells,
        ),
      ],
    );
  }

  Widget _dayCell(
    BuildContext context,
    ThemeData theme,
    SchemeTheme scheme,
    DateTime date,
    double spent,
    double busiest,
  ) {
    final isSelected =
        date.year == selectedDay.year &&
        date.month == selectedDay.month &&
        date.day == selectedDay.day;
    final isFuture =
        lastSelectableDay != null && date.isAfter(lastSelectableDay!);

    final goal = goals[_dayKey(date)];
    final overGoal = goal != null && spent > goal;

    // Floor at 0.10 so any spending is visible, not just near-peak days.
    final intensity = busiest > 0 && spent > 0
        ? 0.10 + (spent / busiest) * 0.55
        : 0.0;
    final background = isSelected
        ? scheme.primary
        : overGoal
        ? scheme.error.withValues(alpha: 0.18)
        : spent > 0
        ? scheme.primary.withValues(alpha: intensity)
        : Colors.transparent;
    final foreground = isSelected
        ? scheme.ctaText
        : isFuture
        ? scheme.muted
        : scheme.ink;

    return Semantics(
      button: !isFuture,
      selected: isSelected,
      label:
          '${date.day} ${_monthName(date.month)}, '
          '${spent > 0 ? '$currency${spent.round()} spent' : 'nothing spent'}',
      child: InkWell(
        onTap: isFuture
            ? null
            : () {
                HapticFeedback.selectionClick();
                onDaySelected(date);
              },
        borderRadius: AppRadius.smAll,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: AppRadius.smAll,
            border: isSelected
                ? null
                : Border.all(
                    color: overGoal
                        ? scheme.error.withValues(alpha: 0.5)
                        : scheme.border,
                    width: overGoal ? 1 : 0.5,
                  ),
          ),
          child: Stack(
            children: [
              if (goal != null)
                Positioned(
                  top: 3,
                  right: 3,
                  child: Icon(
                    Icons.flag,
                    size: 8,
                    color: isSelected
                        ? scheme.ctaText
                        : overGoal
                        ? scheme.error
                        : scheme.muted,
                  ),
                ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // The cell is a fixed square; both lines share its height
                  // and scale down together at large text scales.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${date.day}',
                        maxLines: 1,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: foreground,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  if (spent > 0)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _compact(spent),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: AppType.micro,
                            height: 1.1,
                            color: foreground,
                            fontFeatures: AppType.tabular,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A cell is ~40px wide, so amounts are compacted consistently with Analytics.
  static String _compact(double amount) =>
      NumberFormat.compact().format(amount);

  static String _monthName(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];
}

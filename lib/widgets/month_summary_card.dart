import 'package:flutter/material.dart';

import '../utils/constants.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import 'money_text.dart';
import 'shrink_text.dart';
import 'ui/app_card.dart';
import 'ui/app_stat.dart';

/// The month at a glance, and the first thing the screen says.
///
/// Total spent is the page's one hero number; the budget bar and the stat
/// strip below it explain that number instead of repeating it. Net balance,
/// income and daily allowance are label/value pairs on a shared baseline —
/// boxed chips here made three unrelated figures look equally important.
class MonthSummaryCard extends StatelessWidget {
  const MonthSummaryCard({
    super.key,
    required this.totalSpent,
    required this.currency,
    required this.monthlyBudget,
    required this.monthlyIncome,
    required this.dailyLeft,
  });

  final double totalSpent;
  final String currency;
  final double monthlyBudget;
  final double monthlyIncome;

  /// Budget left divided by the days left in the current cycle.
  final double dailyLeft;

  bool get _hasBudget => monthlyBudget > 0;
  bool get _hasIncome => monthlyIncome > 0;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final netBalance = _hasIncome
        ? monthlyIncome - totalSpent
        : monthlyBudget - totalSpent;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total Spent',
            style: TextStyle(color: scheme.muted, fontSize: AppType.body),
          ),
          const SizedBox(height: AppSpacing.xs),
          MoneyText(
            totalSpent,
            currency: currency,
            size: AppType.display,
            weight: FontWeight.bold,
            color: scheme.ink,
            autoShrink: true,
          ),
          if (_hasBudget) ...[
            const SizedBox(height: AppSpacing.lg),
            _BudgetProgress(
              spent: totalSpent,
              budget: monthlyBudget,
              currency: currency,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Container(height: AppStroke.hairline, color: scheme.border),
          const SizedBox(height: AppSpacing.md),
          if (_hasBudget || _hasIncome)
            AppStatStrip(
              stats: [
                AppStat(
                  label: _hasIncome ? 'Net Balance' : 'Budget left',
                  value: formatMoney(netBalance, currency: currency),
                  color: netBalance >= 0 ? scheme.success : scheme.error,
                ),
                if (_hasIncome)
                  AppStat(
                    label: 'Income',
                    value: formatMoney(monthlyIncome, currency: currency),
                  ),
                if (_hasBudget)
                  AppStat(
                    label: 'Daily left',
                    value: formatMoney(
                      dailyLeft.isFinite
                          ? dailyLeft.clamp(0, double.infinity)
                          : 0,
                      currency: currency,
                    ),
                  ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  noBudgetLabel,
                  style: TextStyle(
                    color: scheme.muted,
                    fontSize: AppType.caption,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Add a budget or income to see your balance',
                  style: TextStyle(
                    color: scheme.muted,
                    fontSize: AppType.caption,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Spend against the monthly budget: one bar, a percentage, and what is left.
class _BudgetProgress extends StatelessWidget {
  const _BudgetProgress({
    required this.spent,
    required this.budget,
    required this.currency,
  });

  final double spent;
  final double budget;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final ratio = spent / budget;
    final over = ratio > 1;
    // The label must not be clamped with the bar: spending 118% shows 118%.
    final pct = (ratio * 100).round();
    final caption = TextStyle(
      fontSize: AppType.caption,
      color: scheme.muted,
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: ratio.clamp(0.0, 1.0)),
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 1200),
            ),
            curve: AppMotion.curve(context, Curves.easeOutExpo),
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: scheme.tint,
              color: ratio > 0.85 ? scheme.error : scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: ShrinkText(
                '$pct% of ${formatMoney(budget, currency: currency)}',
                style: caption,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: ShrinkText(
                over
                    ? '${formatMoney(spent - budget, currency: currency)} over'
                    : '${formatMoney(budget - spent, currency: currency)} left',
                alignment: Alignment.centerRight,
                textAlign: TextAlign.right,
                style: caption.copyWith(
                  color: over ? scheme.error : scheme.muted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

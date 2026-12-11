import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../providers/app_settings_provider.dart';
import '../providers/daily_goal_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/income_provider.dart';
import '../providers/expense_category_provider.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../models/budget.dart';
import '../services/expense_category_resolver.dart';
import '../widgets/expense_tile.dart';
import '../widgets/day_detail_sheet.dart';
import '../widgets/edit_expense_sheet.dart';
import '../widgets/month_summary_card.dart';
import '../widgets/money_text.dart';
import '../widgets/section_header.dart';
import '../widgets/shrink_text.dart';
import '../widgets/spending_calendar.dart';
import '../widgets/spending_pulse_card.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../utils/financial_period.dart';
import '../utils/date_extension.dart';
import 'pending_screen.dart';
import 'lending_screen.dart';
import 'transactions_screen.dart';
import 'notifications_screen.dart';
import 'income_screen.dart';
import 'analytics_screen.dart';
import 'add_expense_screen.dart';
import 'recurring_expense_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Collapsed by default: the calendar is ~250px and this screen is already
  /// several viewports long.
  bool _calendarOpen = false;

  /// Null means "no day filter"; tapping the selected day again clears it.
  DateTime? _selectedDay;

  Future<void> _handleDelete(Expense expense) async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(expenseProvider.notifier).deleteExpense(expense.id);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not delete "${expense.title}".')),
      );
      return;
    }
    if (!mounted) return;
    final scheme = SchemeTheme.of(context);
    messenger.clearMaterialBanners();
    messenger.showMaterialBanner(
      MaterialBanner(
        content: Text('Deleted "${expense.title}"'),
        leading: Icon(Icons.delete_outline, color: scheme.error),
        backgroundColor: scheme.surface,
        forceActionsBelow: true,
        actions: [
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              messenger.hideCurrentMaterialBanner();
              ref
                  .read(expenseProvider.notifier)
                  .addExpense(expense)
                  .catchError(
                    (_) => messenger.showSnackBar(
                      SnackBar(
                        content: Text('Could not restore "${expense.title}".'),
                      ),
                    ),
                  );
            },
            child: const Text('UNDO'),
          ),
          TextButton(
            onPressed: messenger.hideCurrentMaterialBanner,
            child: const Text('DISMISS'),
          ),
        ],
      ),
    );
  }

  void _showEditSheet(Expense expense) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EditExpenseSheet(expense: expense),
    );
  }

  void _open(Widget screen) {
    HapticFeedback.selectionClick();
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _toggleCalendar() {
    HapticFeedback.selectionClick();
    setState(() => _calendarOpen = !_calendarOpen);
  }

  @override
  Widget build(BuildContext context) {
    final expenses = ref.watch(expenseProvider);
    final settings = ref.watch(appSettingsProvider);
    final budgets = ref.watch(budgetProvider);
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final notifications = ref.watch(notificationProvider);
    final incomes = ref.watch(incomeProvider);
    final dailyGoals = ref.watch(dailyGoalProvider);
    final unreadCount = notifications.where((n) => !n.isRead).length;
    final uncategorized = expenses.where((e) => e.isUncategorized).toList();
    final now = DateTime.now();
    final period = FinancialPeriod.containing(now, settings.startingDayOfMonth);
    final scheme = SchemeTheme.of(context);

    final monthlyExpenses = expenses
        .where((e) => period.contains(e.date) && !e.isUncategorized)
        .toList();
    final totalSpent = monthlyExpenses.fold(0.0, (a, b) => a + b.amount);

    // Income is summed over the same period as spending. Mixing a custom
    // spending window with calendar-month income made the net balance compare
    // two different date ranges.
    final monthlyIncome = incomes
        .where((i) => period.contains(i.date))
        .fold(0.0, (s, i) => s + i.amount);

    // Daily allowance: what is left of the monthly budget spread over the days
    // left in this cycle. Zero when there is no budget to spread.
    final daysLeft = period.daysRemaining(now);
    final dailyLeft = settings.monthlyBudget > 0
        ? ((settings.monthlyBudget - totalSpent) / daysLeft)
        : 0.0;

    // A calendar tap narrows this list to that day; otherwise it's the latest 5.
    final recentExpenses = _selectedDay == null
        ? expenses.where((e) => !e.isUncategorized).take(5).toList()
        : expenses
              .where(
                (e) => !e.isUncategorized && isSameDay(e.date, _selectedDay!),
              )
              .toList();

    // Budget check on expense changes
    ref.listen(expenseProvider, (_, newState) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Read fresh data inside callback to avoid stale closures
        final currentExpenses = ref.read(expenseProvider);
        final currentBudgets = ref.read(budgetProvider);
        final now = DateTime.now();
        final settings = ref.read(appSettingsProvider);
        final currentPeriod = FinancialPeriod.containing(
          now,
          settings.startingDayOfMonth,
        );
        final currentMonthly = currentExpenses
            .where((e) => currentPeriod.contains(e.date) && !e.isUncategorized)
            .toList();
        final spending = <ExpenseCategoryKey, double>{};
        for (var e in currentMonthly) {
          final key = catalog.keyOf(e);
          spending[key] = (spending[key] ?? 0) + e.amount;
        }
        ref
            .read(notificationProvider.notifier)
            .checkBudgets(
              currentBudgets,
              spending,
              currency: ref.read(appSettingsProvider).currency,
              period: currentPeriod,
              catalog: catalog,
            );
      });
    });

    return Scaffold(
      backgroundColor: scheme.bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // 1. Header: period + brand, pending pill and bell on the trailing
            // edge. A `Row` keeps the actions right-aligned at every width; the
            // brand column shrinks and the pill label scales down.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            period.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppType.label,
                              color: scheme.muted,
                            ),
                          ),
                          // 'SpendSmart' is one unbreakable word; scale it down
                          // rather than let it break mid-word.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'SpendSmart',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: AppType.title,
                                fontWeight: FontWeight.bold,
                                color: scheme.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    if (uncategorized.isNotEmpty) ...[
                      _PendingPill(
                        count: uncategorized.length,
                        onTap: () => _open(const PendingScreen()),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    _NotificationBell(
                      unreadCount: unreadCount,
                      onTap: () => _open(const NotificationsScreen()),
                    ),
                  ],
                ),
              ),
            ),

            // 2. The month at a glance — the page's primary card.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: MonthSummaryCard(
                  totalSpent: totalSpent,
                  currency: settings.currency,
                  monthlyBudget: settings.monthlyBudget,
                  monthlyIncome: monthlyIncome,
                  dailyLeft: dailyLeft,
                ),
              ),
            ),

            // 3. Primary action.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: _AddExpenseButton(
                  onTap: () => _open(const AddExpenseScreen()),
                ),
              ),
            ),

            // 4. Insight card — the one glass surface, and only signals that
            // are not already stated by the summary above.
            SliverToBoxAdapter(
              child: SpendingPulseCard(
                monthlyExpenses: monthlyExpenses,
                allExpenses: expenses,
                currency: settings.currency,
                monthlyBudget: settings.monthlyBudget,
                startingDayOfMonth: settings.startingDayOfMonth,
              ),
            ),

            // 5. Secondary destinations, one card with divided rows instead of
            // three competing boxes.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: _ToolsCard(
                  rows: [
                    _Tool(
                      icon: Icons.account_balance_wallet_rounded,
                      tone: scheme.success,
                      title: 'Monthly Income',
                      subtitle: 'Salary and other income',
                      onTap: () => _open(const IncomeScreen()),
                    ),
                    _Tool(
                      icon: Icons.repeat_rounded,
                      tone: scheme.primary,
                      title: 'Recurring Expenses',
                      subtitle: 'Subscriptions & bills',
                      onTap: () => _open(const RecurringExpenseScreen()),
                    ),
                    _Tool(
                      icon: Icons.handshake_outlined,
                      tone: scheme.warning,
                      title: 'Lending',
                      subtitle: 'Money you lent or borrowed',
                      onTap: () => _open(const LendingScreen()),
                    ),
                  ],
                ),
              ),
            ),

            // 6. Category spending: top four, with the rest behind Analytics.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xl,
                  AppSpacing.lg,
                  0,
                ),
                child: SectionHeader(
                  title: 'Category Spending',
                  action: TextButton(
                    onPressed: () => _open(const AnalyticsScreen()),
                    child: const Text('See All'),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: _CategoryCard(
                  expenses: monthlyExpenses,
                  budgets: budgets,
                  currency: settings.currency,
                  catalog: catalog,
                ),
              ),
            ),

            // 7. Collapsible calendar + day jump (Analytics owns the full one).
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xl,
                  AppSpacing.lg,
                  0,
                ),
                child: SectionHeader(
                  title: 'This month, day by day',
                  onTap: _toggleCalendar,
                  action: IconButton(
                    onPressed: _toggleCalendar,
                    icon: Icon(
                      _calendarOpen
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: scheme.muted,
                    ),
                  ),
                ),
              ),
            ),
            if (_calendarOpen)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: SpendingCalendar(
                    period: period,
                    selectedDay: _selectedDay ?? now,
                    expenses: monthlyExpenses,
                    currency: settings.currency,
                    lastSelectableDay: now,
                    goals: dailyGoals,
                    onDaySelected: (day) {
                      setState(
                        () => _selectedDay =
                            _selectedDay != null &&
                                isSameDay(day, _selectedDay!)
                            ? null
                            : day,
                      );
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => DayDetailSheet(
                          day: day,
                          currency: settings.currency,
                          expenses: monthlyExpenses
                              .where((e) => isSameDay(e.date, day))
                              .toList(),
                        ),
                      );
                    },
                  ),
                ),
              ),

            // 8. Recent transactions, or the selected day's list.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xl,
                  AppSpacing.lg,
                  0,
                ),
                child: SectionHeader(
                  title: _selectedDay == null
                      ? 'Recent Transactions'
                      : DateFormat('EEE, d MMM').format(_selectedDay!),
                  action: TextButton(
                    onPressed: _selectedDay == null
                        ? () => _open(const TransactionsScreen())
                        : () => setState(() => _selectedDay = null),
                    child: Text(_selectedDay == null ? 'See All' : 'Clear'),
                  ),
                ),
              ),
            ),
            if (recentExpenses.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xxl),
                  child: Text(
                    'No transactions yet.\nTap Add Expense above to log your first one.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.muted),
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => ExpenseTile(
                    expense: recentExpenses[i],
                    onEdit: () => _showEditSheet(recentExpenses[i]),
                    onDelete: () => _handleDelete(recentExpenses[i]),
                  ),
                  childCount: recentExpenses.length,
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
          ],
        ),
      ),
    );
  }
}

/// Pending-import count. Compact visual, full 44dp tap target.
class _PendingPill extends StatelessWidget {
  const _PendingPill({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final radius = BorderRadius.circular(24);
    return Semantics(
      button: true,
      label: '$count pending',
      child: Material(
        color: scheme.warning.withValues(alpha: 0.12),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppTapTarget.min,
              minWidth: AppTapTarget.min,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: scheme.warning,
                    size: 16,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: ShrinkText(
                      '$count pending',
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: scheme.warning,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.unreadCount, required this.onTap});

  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Semantics(
      button: true,
      label: 'Notifications',
      child: IconButton(
        onPressed: onTap,
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(Icons.notifications_outlined, color: scheme.ink),
            if (unreadCount > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: scheme.error,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    unreadCount > 9 ? '9+' : '$unreadCount',
                    style: TextStyle(
                      color: scheme.ctaText,
                      fontSize: AppType.micro,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddExpenseButton extends StatelessWidget {
  const _AddExpenseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Semantics(
      button: true,
      label: 'Add Expense',
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: Material(
          color: scheme.ctaFill,
          borderRadius: AppRadius.mdAll,
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: () {
              HapticFeedback.mediumImpact();
              onTap();
            },
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, color: scheme.ctaText),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Add Expense',
                    style: TextStyle(
                      color: scheme.ctaText,
                      fontSize: AppType.body,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tool {
  const _Tool({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color tone;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

/// One card, divided rows: three destinations without three sets of borders.
class _ToolsCard extends StatelessWidget {
  const _ToolsCard({required this.rows});

  final List<_Tool> rows;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: scheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: AppSpacing.xl + AppSpacing.xl,
                endIndent: AppSpacing.md,
                color: scheme.border,
              ),
            _ToolRow(tool: rows[i]),
          ],
        ],
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool});

  final _Tool tool;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return InkWell(
      onTap: tool.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: tool.tone.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(tool.icon, color: tool.tone, size: 20),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.ink,
                        fontSize: AppType.label,
                      ),
                    ),
                    Text(
                      tool.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: scheme.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Spending by category with each category's own budget.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.expenses,
    required this.budgets,
    required this.currency,
    required this.catalog,
  });

  final List<Expense> expenses;
  final List<Budget> budgets;
  final String currency;
  final ExpenseCategoryCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final sums = <ExpenseCategoryKey, double>{};
    for (var e in expenses) {
      final key = catalog.keyOf(e);
      sums[key] = (sums[key] ?? 0) + e.amount;
    }
    if (sums.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'No spending this month',
          style: TextStyle(color: scheme.muted),
        ),
      );
    }
    final topCats = sums.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shown = topCats.take(4).toList();
    final overflowCount = topCats.length - shown.length;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: scheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.lg),
            _CategoryRow(
              entry: shown[i],
              budget: _budgetFor(shown[i].key, budgets, catalog),
              currency: currency,
              catalog: catalog,
              scheme: scheme,
            ),
          ],
          if (overflowCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Center(
                child: Text(
                  'and $overflowCount more',
                  style: TextStyle(
                    color: scheme.muted,
                    fontSize: AppType.label,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The budget row for [key], or a zero-limit placeholder so a category
  /// without a budget renders spend only.
  static Budget _budgetFor(
    ExpenseCategoryKey key,
    List<Budget> budgets,
    ExpenseCategoryCatalog catalog,
  ) {
    return budgets.firstWhere(
      (b) =>
          b.customCategoryId == key.customCategoryId &&
          (b.customCategoryId != null || b.category == key.builtIn),
      orElse: () {
        final resolved = catalog.resolveKey(key);
        return Budget(
          category: resolved?.builtInCategory ?? Category.other,
          customCategoryId: resolved?.customCategoryId,
          monthlyLimit: 0,
        );
      },
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.entry,
    required this.budget,
    required this.currency,
    required this.catalog,
    required this.scheme,
  });

  final MapEntry<ExpenseCategoryKey, double> entry;
  final Budget budget;
  final String currency;
  final ExpenseCategoryCatalog catalog;
  final SchemeTheme scheme;

  @override
  Widget build(BuildContext context) {
    final resolved = catalog.resolveKey(entry.key)!;
    final spent = entry.value;
    final catColor = resolved.themeColor(scheme);
    final limit = budget.monthlyLimit;
    final hasBudget = limit > 0;
    final ratio = hasBudget ? spent / limit : 0.0;
    final pct = (ratio * 100).round();
    final over = hasBudget && spent > limit;
    final caption = TextStyle(
      fontSize: AppType.caption,
      color: scheme.muted,
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: catColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(resolved.icon, size: 16, color: catColor),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                resolved.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.ink,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            // Shared money formatting and the shared one-line scale-down. A
            // non-flex child lands on the card's trailing edge, so every
            // category's amount shares one right margin.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: ShrinkText(
                hasBudget
                    ? '${formatMoney(spent, currency: currency)} / ${formatMoney(limit, currency: currency)}'
                    : formatMoney(spent, currency: currency),
                alignment: Alignment.centerRight,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: AppType.label,
                  color: scheme.muted,
                  fontFeatures: AppType.tabular,
                ),
              ),
            ),
          ],
        ),
        // No budget set: show spend only — a fabricated limit ("₹400 / ₹600")
        // implies data the user never entered.
        if (hasBudget) ...[
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: AppMotion.duration(
                context,
                const Duration(milliseconds: 1000),
              ),
              curve: AppMotion.curve(context, Curves.easeOutExpo),
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                backgroundColor: scheme.tint,
                color: over ? scheme.error : catColor,
                minHeight: 8,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Row(
            children: [
              // Both halves scale down: at 2.0x the percentage side alone was
              // wider than the card and pushed this row past its edge.
              Expanded(
                child: ShrinkText(
                  '$pct% of ${formatMoney(limit, currency: currency)}',
                  style: caption.copyWith(
                    color: over ? scheme.error : scheme.muted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: ShrinkText(
                  over
                      ? '${formatMoney(spent - limit, currency: currency)} over'
                      : '${formatMoney(limit - spent, currency: currency)} left',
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
      ],
    );
  }
}

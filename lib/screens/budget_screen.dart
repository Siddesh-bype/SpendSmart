import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/app_settings_provider.dart';
import '../providers/expense_category_provider.dart';
import '../models/budget.dart';
import '../models/category.dart';
import '../services/expense_category_resolver.dart';
import '../widgets/money_text.dart';
import '../widgets/unsaved_changes.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../utils/constants.dart';
import '../utils/financial_period.dart';
import '../utils/validation.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  /// Collapsed by default: only categories with a limit or spend are shown.
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final budgets = ref.watch(budgetProvider);
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final expenses = ref
        .watch(expenseProvider)
        .where((e) => !e.isUncategorized)
        .toList();
    final settings = ref.watch(appSettingsProvider);
    final period = FinancialPeriod.containing(
      DateTime.now(),
      settings.startingDayOfMonth,
    );
    final monthlyExpenses = expenses
        .where((e) => period.contains(e.date))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Budget'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Tooltip(
              message: 'Add Budget',
              child: Center(
                child: Material(
                  color: SchemeTheme.of(context).ctaFill,
                  borderRadius: AppRadius.mdAll,
                  child: InkWell(
                    borderRadius: AppRadius.mdAll,
                    onTap: () => _showAddBudget(context, ref),
                    child: AppTapTarget(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_rounded,
                              size: 18,
                              color: SchemeTheme.of(context).ctaText,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              'Add',
                              style: TextStyle(
                                color: SchemeTheme.of(context).ctaText,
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
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSummaryCard(
            context,
            budgets,
            monthlyExpenses,
            settings.currency,
            settings.monthlyBudget,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: () {
                final withActivity = <ResolvedExpenseCategory>[];
                final rest = <ResolvedExpenseCategory>[];
                for (final cat in catalog.selectableCategories) {
                  final limit = budgets
                      .firstWhere(
                        (b) => _budgetMatches(b, cat.key),
                        orElse: () => Budget(
                          category: cat.builtInCategory ?? Category.other,
                          customCategoryId: cat.customCategoryId,
                          monthlyLimit: 0,
                        ),
                      )
                      .monthlyLimit;
                  final spent = monthlyExpenses
                      .where((e) => catalog.keyOf(e) == cat.key)
                      .fold(0.0, (a, b) => a + b.amount);
                  (spent > 0 || limit > 0 ? withActivity : rest).add(cat);
                }
                Widget cardFor(ResolvedExpenseCategory cat) {
                  final budget = budgets.firstWhere(
                    (b) => _budgetMatches(b, cat.key),
                    orElse: () => Budget(
                      category: cat.builtInCategory ?? Category.other,
                      customCategoryId: cat.customCategoryId,
                      monthlyLimit: 0,
                    ),
                  );
                  final spent = monthlyExpenses
                      .where((e) => catalog.keyOf(e) == cat.key)
                      .fold(0.0, (a, b) => a + b.amount);
                  return _buildBudgetCard(
                    context,
                    ref,
                    cat,
                    budget,
                    spent,
                    settings.currency,
                  );
                }

                final children = <Widget>[
                  for (final cat in withActivity) cardFor(cat),
                ];
                if (rest.isNotEmpty) {
                  children.add(
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: InkWell(
                        borderRadius: AppRadius.smAll,
                        onTap: () => setState(() => _showAll = !_showAll),
                        child: AppTapTarget(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    _showAll
                                        ? 'Show fewer categories'
                                        : 'Set limits for ${rest.length} more categories',
                                    style: TextStyle(
                                      color: SchemeTheme.of(context).primary,
                                      fontSize: AppType.body,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  _showAll
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                  color: SchemeTheme.of(context).primary,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                  if (_showAll) {
                    children.addAll(rest.map(cardFor));
                  }
                }
                return children;
              }(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    List<Budget> budgets,
    List expenses,
    String currency,
    double globalMonthlyBudget,
  ) {
    final categoryTotal = budgets.fold(0.0, (a, b) => a + b.monthlyLimit);
    // Prefer the global monthly budget (set in Settings); fall back to the
    // sum of per-category limits if no global budget is configured.
    final totalBudget = globalMonthlyBudget > 0
        ? globalMonthlyBudget
        : categoryTotal;
    final totalSpent = expenses.fold(0.0, (a, b) => a + b.amount);
    // The bar needs 0–1; the label must not also be clamped, or spending 300
    // against a limit of 100 reads "100% used". No budget is a distinct state
    // and must not borrow the bar's default zero either.
    final hasBudget = totalBudget > 0;
    final rawPct = hasBudget ? totalSpent / totalBudget : 0.0;
    final pct = rawPct.clamp(0.0, 1.0);
    final scheme = SchemeTheme.of(context);
    return Container(
      margin: const EdgeInsets.all(AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: scheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Overall Budget',
            style: TextStyle(color: scheme.muted, fontSize: AppType.label),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: MoneyText(
                  totalSpent,
                  currency: currency,
                  autoShrink: true,
                  size: AppType.title,
                  weight: FontWeight.bold,
                  color: scheme.ink,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (hasBudget)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'of ',
                          style: TextStyle(
                            color: scheme.muted,
                            fontSize: AppType.body,
                          ),
                        ),
                        MoneyText(
                          totalBudget,
                          currency: currency,
                          size: AppType.body,
                          color: scheme.muted,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (hasBudget) ...[
            ClipRRect(
              borderRadius: AppRadius.smAll,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: pct),
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 800),
                ),
                curve: AppMotion.curve(context, Curves.easeOutCubic),
                builder: (context, val, _) => LinearProgressIndicator(
                  value: val,
                  backgroundColor: scheme.tint,
                  color: val > 0.85 ? scheme.error : scheme.primary,
                  minHeight: AppSpacing.sm,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${(rawPct * 100).toStringAsFixed(0)}% used',
                  style: TextStyle(
                    color: scheme.muted,
                    fontSize: AppType.caption,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                if (totalSpent > totalBudget)
                  Text(
                    '${formatMoney(totalSpent - totalBudget, currency: currency)} over',
                    style: TextStyle(
                      color: scheme.error,
                      fontSize: AppType.caption,
                      fontWeight: FontWeight.bold,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
              ],
            ),
          ] else
            Text(
              noBudgetLabel,
              style: TextStyle(color: scheme.muted, fontSize: AppType.caption),
            ),
        ],
      ),
    );
  }

  bool _budgetMatches(Budget budget, ExpenseCategoryKey key) =>
      budget.customCategoryId == key.customCategoryId &&
      (budget.customCategoryId != null || budget.category == key.builtIn);

  Widget _buildBudgetCard(
    BuildContext context,
    WidgetRef ref,
    ResolvedExpenseCategory cat,
    Budget budget,
    double spent,
    String currency,
  ) {
    final hasLimit = budget.monthlyLimit > 0;
    final pct = hasLimit ? (spent / budget.monthlyLimit).clamp(0.0, 1.0) : 0.0;
    final isOverBudget = hasLimit && spent > budget.monthlyLimit;
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final catColor = cat.themeColor(scheme);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: scheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(cat.icon, color: catColor, size: 20),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (isOverBudget)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    size: 14,
                                    color: scheme.error,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Over budget!',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: scheme.error,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  tooltip: 'Edit ${cat.label} budget',
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  onPressed: () =>
                      // A category with no limit must open the create form:
                      // prefilling 0 is rejected by parsePositiveAmount.
                      _showAddBudget(
                        context,
                        ref,
                        existing: hasLimit ? budget : null,
                        initialCategory: cat.key,
                      ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Spent: ',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: isOverBudget ? scheme.error : null,
                      ),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: MoneyText(
                          spent,
                          currency: currency,
                          size: AppType.body,
                          weight: FontWeight.w600,
                          color: isOverBudget ? scheme.error : scheme.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                if (hasLimit)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Limit: ', style: theme.textTheme.bodySmall),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: MoneyText(
                            budget.monthlyLimit,
                            currency: currency,
                            size: AppType.label,
                            color: scheme.muted,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Text('No limit set', style: theme.textTheme.bodySmall),
              ],
            ),
            if (hasLimit) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MoneyText(
                    (budget.monthlyLimit - spent).abs(),
                    currency: currency,
                    size: AppType.caption,
                    color: scheme.muted,
                  ),
                  Text(
                    spent > budget.monthlyLimit ? ' over' : ' left',
                    style: TextStyle(
                      color: scheme.muted,
                      fontSize: AppType.caption,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: AppRadius.smAll,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: pct),
                  duration: AppMotion.duration(
                    context,
                    const Duration(milliseconds: 800),
                  ),
                  curve: AppMotion.curve(context, Curves.easeOutCubic),
                  builder: (context, val, _) => LinearProgressIndicator(
                    value: val,
                    backgroundColor: scheme.tint,
                    color: isOverBudget
                        ? scheme.error
                        : (pct > 0.8 ? scheme.warning : catColor),
                    minHeight: AppSpacing.sm,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showAddBudget(
    BuildContext context,
    WidgetRef ref, {
    Budget? existing,
    ExpenseCategoryKey? initialCategory,
  }) {
    final catalog = ref.read(expenseCategoryCatalogProvider);
    final requestedKey = existing != null
        ? (existing.customCategoryId == null
              ? ExpenseCategoryKey.builtIn(existing.category)
              : ExpenseCategoryKey.custom(existing.customCategoryId!))
        : (initialCategory ?? ExpenseCategoryKey.builtIn(Category.food));
    final initialKey =
        catalog.resolveKey(requestedKey)?.key ??
        ExpenseCategoryKey.builtIn(existing?.category ?? Category.food);
    final currency = ref.read(appSettingsProvider).currency;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => _BudgetEditorSheet(
        existing: existing,
        catalog: catalog,
        initialKey: initialKey,
        currency: currency,
        onSaveBudget: (budget) =>
            ref.read(budgetProvider.notifier).setBudget(budget),
        onRemoveLimit: existing == null
            ? null
            : () async => _confirmRemoveBudget(
                context,
                ref,
                sheetContext,
                existing,
              ),
        onInvalidAmount: () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid monthly limit')),
        ),
      ),
    );
  }

  /// Deletes the per-category budget after confirmation. The editor sheet is
  /// only popped on success, so a failed delete keeps the limit visible.
  Future<void> _confirmRemoveBudget(
    BuildContext context,
    WidgetRef ref,
    BuildContext sheetContext,
    Budget budget,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove limit?'),
        content: const Text(
          'Remove the monthly limit for this category? Spending stays '
          'recorded; only the limit is deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(budgetProvider.notifier).deleteBudget(budget);
    } catch (_) {
      if (sheetContext.mounted) {
        ScaffoldMessenger.of(sheetContext).showSnackBar(
          const SnackBar(
            content: Text('Could not remove the budget. Try again.'),
          ),
        );
      }
      return;
    }
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Budget removed')));
    }
  }
}

/// Budget editor sheet. Owns its controllers/notifiers so disposal happens
/// in [State.dispose] after its children unmount, instead of racing the
/// sheet's pop animation via the route future.
class _BudgetEditorSheet extends StatefulWidget {
  const _BudgetEditorSheet({
    required this.existing,
    required this.catalog,
    required this.initialKey,
    required this.currency,
    required this.onSaveBudget,
    required this.onRemoveLimit,
    required this.onInvalidAmount,
  });

  final Budget? existing;
  final ExpenseCategoryCatalog catalog;
  final ExpenseCategoryKey initialKey;
  final String currency;
  final Future<void> Function(Budget budget) onSaveBudget;
  final Future<void> Function()? onRemoveLimit;
  final VoidCallback onInvalidAmount;

  @override
  State<_BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends State<_BudgetEditorSheet> {
  late final TextEditingController _amountController;
  late final ValueNotifier<ExpenseCategoryKey> _catController;
  late final ValueNotifier<String?> _amountError;
  // Guards the save handler: the button's disabled state alone lags a
  // frame behind the first tap, so a second tap could re-enter.
  late final ValueNotifier<bool> _saving;
  late final String _initialAmountText;

  @override
  void initState() {
    super.initState();
    _catController = ValueNotifier<ExpenseCategoryKey>(widget.initialKey);
    _initialAmountText = widget.existing?.monthlyLimit.toStringAsFixed(0) ?? '';
    _amountController = TextEditingController(text: _initialAmountText);
    _amountError = ValueNotifier<String?>(null);
    _saving = ValueNotifier<bool>(false);
  }

  bool _hasChanges() {
    if (_catController.value != widget.initialKey) return true;
    final current = _amountController.text.trim();
    final existing = widget.existing;
    if (existing == null) return current.isNotEmpty;
    if (current == _initialAmountText) return false;
    final parsed = parsePositiveAmount(current);
    if (parsed != null) return parsed != existing.monthlyLimit;
    return true;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _catController.dispose();
    _amountError.dispose();
    _saving.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_saving.value) return;
    final amount = parsePositiveAmount(_amountController.text);
    if (amount != null) {
      _saving.value = true;
      HapticFeedback.mediumImpact();
      final messenger = ScaffoldMessenger.of(context);
      // Rebuild from the stored record so the key and alertAt
      // survive; a fresh Budget would orphan the old key.
      final existing = widget.existing;
      final toSave = existing != null
          ? existing.copyWith(monthlyLimit: amount)
          : Budget(
              category: _catController.value.builtIn ?? Category.other,
              customCategoryId: _catController.value.customCategoryId,
              monthlyLimit: amount,
            );
      try {
        await widget.onSaveBudget(toSave);
      } catch (_) {
        if (mounted) {
          _saving.value = false;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not save the budget. Try again.'),
            ),
          );
        }
        return;
      }
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Budget saved')));
    } else {
      _amountError.value = 'Enter a valid monthly limit';
      // Snackbar kept as backup; the inline error is the
      // primary signal.
      widget.onInvalidAmount();
    }
  }

  /// Removal shares [_saving] with save so neither write can be dispatched
  /// during the other. [_saving] is set synchronously before the first
  /// await (the confirm dialog), closing the window where a tap batched
  /// before the disabled rebuild could still fire.
  Future<void> _handleRemoveLimit() async {
    if (_saving.value) return;
    final onRemoveLimit = widget.onRemoveLimit;
    if (onRemoveLimit == null) return;
    _saving.value = true;
    try {
      await onRemoveLimit();
    } finally {
      if (mounted) _saving.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final sheet = Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  existing != null ? 'Edit Budget' : 'Set Budget',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _saving,
                builder: (ctx, isSaving, _) => IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  color: SchemeTheme.of(ctx).muted,
                  onPressed: isSaving
                      ? null
                      : () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ValueListenableBuilder<ExpenseCategoryKey>(
            valueListenable: _catController,
            builder: (ctx, cat, child) =>
                DropdownButtonFormField<ExpenseCategoryKey>(
                  initialValue: cat,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: widget.catalog.selectableCategories
                      .map(
                        (c) => DropdownMenuItem<ExpenseCategoryKey>(
                          value: c.key,
                          child: Row(
                            children: [
                              Icon(
                                c.icon,
                                color: c.themeColor(SchemeTheme.of(ctx)),
                                size: 18,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(c.label),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  // A budget's category is its storage key, so changing it while
                  // editing would leave the old record behind. Lock it instead.
                  onChanged: existing == null
                      ? (v) => _catController.value = v!
                      : null,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          ValueListenableBuilder<String?>(
            valueListenable: _amountError,
            builder: (ctx, error, _) => TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              onChanged: (v) {
                if (v.trim().isEmpty) {
                  _amountError.value = null;
                } else {
                  _amountError.value = parsePositiveAmount(v) == null
                      ? 'Enter a valid monthly limit'
                      : null;
                }
              },
              decoration: InputDecoration(
                labelText: 'Monthly Limit (${widget.currency})',
                prefixText: '${widget.currency} ',
                errorText: error,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ValueListenableBuilder<bool>(
            valueListenable: _saving,
            builder: (ctx, isSaving, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: SchemeTheme.of(context).ctaFill,
                    foregroundColor: SchemeTheme.of(context).ctaText,
                  ),
                  // Both actions mutate the same budget row, so one in-flight
                  // write disables the pair: a Remove tapped mid-save would
                  // otherwise race the write and let the save path report a
                  // budget it just deleted.
                  onPressed: isSaving ? null : _handleSave,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSaving) ...[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      const Text(
                        'Save Budget',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (existing != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: SchemeTheme.of(context).error,
                      ),
                      onPressed: isSaving ? null : _handleRemoveLimit,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Remove limit'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
    return UnsavedChangesGuard(
      hasChanges: _hasChanges,
      isBusy: () => _saving.value,
      child: sheet,
    );
  }
}

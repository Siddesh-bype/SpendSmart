import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/expense_provider.dart';
import '../providers/custom_category_provider.dart';
import '../providers/expense_category_provider.dart';
import '../providers/app_settings_provider.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../services/expense_category_resolver.dart';
import '../widgets/expense_tile.dart';
import '../widgets/edit_expense_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/money_text.dart';
import '../utils/date_extension.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import 'add_expense_screen.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  final Category? initialCategory;
  final String? initialCustomCategoryId;
  const TransactionsScreen({
    super.key,
    this.initialCategory,
    this.initialCustomCategoryId,
  });

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  Category? _selectedCategory;
  String? _selectedCustomCategoryId;
  String _searchQuery = '';
  String _sortBy = 'date';
  DateTimeRange? _dateRange;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _selectedCustomCategoryId = widget.initialCustomCategoryId;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// The active chip as a resolver key, shared by filtering and "has filters".
  ExpenseCategoryKey? get _selectedKey {
    final customId = _selectedCustomCategoryId;
    if (customId != null) return ExpenseCategoryKey.custom(customId);
    final category = _selectedCategory;
    return category == null ? null : ExpenseCategoryKey.builtIn(category);
  }

  bool get _hasFilters =>
      _selectedKey != null || _searchQuery.isNotEmpty || _dateRange != null;

  void _clearFilters() {
    // controller.clear() does not fire onChanged, so reset the query here.
    _searchCtrl.clear();
    setState(() {
      _selectedCategory = null;
      _selectedCustomCategoryId = null;
      _searchQuery = '';
      _dateRange = null;
    });
  }

  /// The single filter pipeline: chips, search, date range and sort all apply
  /// here so the list and the "has filters" state cannot drift apart.
  List<Expense> _visibleExpenses(
    List<Expense> all,
    ExpenseCategoryCatalog catalog,
  ) {
    final query = _searchQuery.toLowerCase();
    final selected = _selectedKey;
    final range = _dateRange;
    final visible = all
        .where((e) => !e.isUncategorized)
        // Resolve through the catalog: an expense whose custom category was
        // removed still matches the built-in chip it falls back to.
        .where((e) => catalog.matches(e, selected))
        .where((e) => query.isEmpty || e.title.toLowerCase().contains(query))
        .where(
          (e) =>
              range == null ||
              (!e.date.isBefore(range.start) &&
                  !e.date.isAfter(range.end.add(const Duration(days: 1)))),
        )
        .toList();
    if (_sortBy == 'date') {
      visible.sort((a, b) => b.date.compareTo(a.date));
    } else if (_sortBy == 'amount_asc') {
      visible.sort((a, b) => a.amount.compareTo(b.amount));
    } else {
      visible.sort((a, b) => b.amount.compareTo(a.amount));
    }
    return visible;
  }

  Widget _tile(Expense e) => ExpenseTile(
        expense: e,
        onEdit: () => _showEditSheet(context, e),
        onDelete: () => _handleDelete(e),
      );

  // ref is always valid here; parent is still alive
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
                  .catchError((_) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Could not restore "${expense.title}".')),
                );
              });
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

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final expenses = _visibleExpenses(ref.watch(expenseProvider), catalog);
    final settings = ref.watch(appSettingsProvider);
    final customCategories = ref
        .watch(customCategoryProvider)
        .where((category) => !category.archived)
        .toList();

    final grouped = groupByMonth(expenses, (e) => e.date);
    final scheme = SchemeTheme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Center(
              child: Material(
                color: scheme.ctaFill,
                borderRadius: AppRadius.mdAll,
                child: InkWell(
                  borderRadius: AppRadius.mdAll,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddExpenseScreen(),
                      ),
                    );
                  },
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
                            color: scheme.ctaText,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Expense',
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
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.date_range,
              color: _dateRange != null ? scheme.primary : null,
            ),
            tooltip: 'Filter by date',
            onPressed: () async {
              HapticFeedback.lightImpact();
              final now = DateTime.now();
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: now,
                initialDateRange:
                    _dateRange ??
                    DateTimeRange(
                      start: DateTime(now.year, now.month, 1),
                      end: now,
                    ),
                builder: (ctx, child) => Theme(
                  data: Theme.of(ctx).copyWith(
                    colorScheme: Theme.of(
                      ctx,
                    ).colorScheme.copyWith(primary: scheme.primary),
                  ),
                  child: child!,
                ),
              );
              if (picked != null && mounted) setState(() => _dateRange = picked);
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sort transactions',
            onSelected: (v) => setState(() => _sortBy = v),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'date',
                child: Row(
                  children: [
                    const Expanded(child: Text('Date (newest first)')),
                    if (_sortBy == 'date')
                      Icon(Icons.check, size: 16, color: scheme.primary),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'amount',
                child: Row(
                  children: [
                    const Expanded(child: Text('Amount (high to low)')),
                    if (_sortBy == 'amount')
                      Icon(Icons.check, size: 16, color: scheme.primary),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'amount_asc',
                child: Row(
                  children: [
                    const Expanded(child: Text('Amount (low to high)')),
                    if (_sortBy == 'amount_asc')
                      Icon(Icons.check, size: 16, color: scheme.primary),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
            MediaQuery.textScalerOf(context).scale(112),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search transactions...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.mdAll,
                    ),
                    isDense: true,
                    filled: true,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    if (_dateRange != null)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: InputChip(
                          avatar: Icon(
                            Icons.date_range,
                            size: 14,
                            color: scheme.primary,
                          ),
                          label: Text(
                            '${DateFormat('MMM d').format(_dateRange!.start)} – ${DateFormat('MMM d').format(_dateRange!.end)}',
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          backgroundColor: scheme.primary.withValues(
                            alpha: 0.08,
                          ),
                          side: BorderSide(
                            color: scheme.primary.withValues(alpha: 0.4),
                          ),
                          deleteIconColor: scheme.primary,
                          onDeleted: () {
                            HapticFeedback.selectionClick();
                            setState(() => _dateRange = null);
                          },
                        ),
                      ),
                    FilterChip(
                      label: const Text('All'),
                      selected: _selectedKey == null,
                      selectedColor: scheme.primary.withValues(alpha: 0.15),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedCategory = null;
                          _selectedCustomCategoryId = null;
                        });
                      },
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    ...Category.values.map(
                      (cat) => Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          label: Text(cat.displayName),
                            selected: _selectedCategory == cat,
                          selectedColor: scheme
                              .categoryColors[cat.index]
                              .withValues(alpha: 0.25),
                          avatar: Icon(
                            cat.icon,
                            size: 14,
                            color: scheme.categoryColors[cat.index],
                          ),
                            onSelected: (v) {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _selectedCategory = v ? cat : null;
                                _selectedCustomCategoryId = null;
                              });
                            },
                        ),
                      ),
                    ),
                    ...customCategories.map((category) {
                      final catColor = scheme.readableOnSurface(category.color);
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          label: Text(category.name),
                          selected: _selectedCustomCategoryId == category.id,
                          selectedColor: catColor.withValues(alpha: 0.25),
                          avatar: Icon(category.icon, size: 14, color: catColor),
                          onSelected: (selected) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedCustomCategoryId = selected ? category.id : null;
                              _selectedCategory = null;
                            });
                          },
                        ),
                      );
                    }),
                    // The empty state renders its own action; this keeps the
                    // reset reachable while filtered rows are still showing.
                    if (_hasFilters && expenses.isNotEmpty)
                      TextButton.icon(
                        icon: const Icon(Icons.clear_all, size: 16),
                        label: const Text('Clear Filters'),
                        onPressed: _clearFilters,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: expenses.isEmpty
          ? _buildEmpty()
          // Month grouping keeps blocks in first-encounter order, so an amount
          // sort would only be global if there were no month headers at all.
          : _sortBy != 'date'
              ? ListView.builder(
                  itemCount: expenses.length,
                  itemBuilder: (_, i) => _tile(expenses[i]),
                )
              : ListView.builder(
                  itemCount: grouped.length,
                  itemBuilder: (_, i) {
                    final month = grouped.keys.elementAt(i);
                    final txns = grouped[month]!;
                    final monthTotal = txns.fold(0.0, (a, b) => a + b.amount);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.lg,
                            AppSpacing.lg,
                            AppSpacing.xs,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$month · ${txns.length}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: MoneyText(
                                    monthTotal,
                                    currency: settings.currency,
                                    size: AppType.body,
                                    weight: FontWeight.w600,
                                    color: scheme.ink,
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        ...txns.map(_tile),
                      ],
                    );
                  },
                ),
    );
  }

  Widget _buildEmpty() {
    final scheme = SchemeTheme.of(context);
    return EmptyState(
      icon: _hasFilters ? Icons.search_off_rounded : Icons.receipt_long_rounded,
      title: _hasFilters ? 'No matching transactions' : 'No transactions yet',
      subtitle: _hasFilters
          ? 'Try adjusting your filters or search'
          : 'Add your first expense from the + Expense action above',
      action: _hasFilters
          ? OutlinedButton.icon(
              icon: const Icon(Icons.clear_all),
              label: const Text('Clear Filters'),
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.primary,
                side: BorderSide(color: scheme.primary),
              ),
              onPressed: _clearFilters,
            )
          : null,
    );
  }

  void _showEditSheet(BuildContext context, Expense expense) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      // EditExpenseSheet guards unsaved input with a PopScope; drag/barrier
      // dismissal pops the route directly and would bypass that guard.
      isDismissible: false,
      enableDrag: false,
      builder: (_) => EditExpenseSheet(expense: expense),
    );
  }
}

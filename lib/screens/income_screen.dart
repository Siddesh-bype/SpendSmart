import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/income.dart';
import '../providers/income_provider.dart';
import '../providers/app_settings_provider.dart';
import '../utils/design.dart';
import '../utils/date_extension.dart';
import '../utils/financial_period.dart';
import '../utils/theme.dart';
import '../utils/validation.dart';
import '../widgets/empty_state.dart';
import '../widgets/money_text.dart';
import '../widgets/section_header.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_pill.dart';
import '../widgets/ui/app_sheet.dart';
import '../widgets/unsaved_changes.dart';

class IncomeScreen extends ConsumerWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incomes = ref.watch(incomeProvider);
    final settings = ref.watch(appSettingsProvider);
    final currency = settings.currency;

    // Group by the user's financial cycle rather than calendar month.
    final Map<FinancialPeriod, List<Income>> grouped = {};
    for (final inc in incomes) {
      final key = FinancialPeriod.containing(
        inc.date,
        settings.startingDayOfMonth,
      );
      grouped.putIfAbsent(key, () => []).add(inc);
    }

    final now = DateTime.now();
    final currentPeriod = FinancialPeriod.containing(
      now,
      settings.startingDayOfMonth,
    );
    final thisPeriodTotal = (grouped[currentPeriod] ?? []).fold(
      0.0,
      (s, i) => s + i.amount,
    );
    final scheme = SchemeTheme.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Income'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: AppButton(
              label: 'Add Income',
              icon: Icons.add_rounded,
              onPressed: () => _showAddSheet(context),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Summary card — solid surface + 1px border
          AppCard(
            margin: const EdgeInsets.all(AppSpacing.lg),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.lg,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'This Period',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      MoneyText(
                        thisPeriodTotal,
                        currency: currency,
                        decimals: true,
                        color: scheme.ink,
                        size: AppType.title,
                        weight: FontWeight.bold,
                        autoShrink: true,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.trending_up_rounded,
                  color: scheme.success,
                  size: 40,
                ),
              ],
            ),
          ),

          if (grouped.isEmpty)
            const Expanded(
              child: EmptyState(
                icon: Icons.account_balance_wallet_outlined,
                title: 'No income recorded',
                subtitle:
                    'Use Add Income to log your salary, freelance, or any income.',
              ),
            )
          else
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: grouped.entries.map((entry) {
                  final monthTotal = entry.value.fold(
                    0.0,
                    (s, i) => s + i.amount,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Month header
                      SectionHeader(
                        title: entry.key.label,
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sm,
                          bottom: AppSpacing.xs,
                        ),
                        action: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: MoneyText(
                            monthTotal,
                            currency: currency,
                            decimals: true,
                            weight: FontWeight.bold,
                            size: AppType.label,
                            color: scheme.success,
                            autoShrink: true,
                            shrinkAlignment: Alignment.centerRight,
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ),
                      AppCard(
                        padding: EdgeInsets.zero,
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Column(
                          children: [
                            for (var i = 0; i < entry.value.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: AppStroke.hairline,
                                  thickness: AppStroke.hairline,
                                  indent: AppSpacing.lg + 40 + AppSpacing.lg,
                                  endIndent: AppSpacing.lg,
                                  color: scheme.border,
                                ),
                              _IncomeTile(
                                income: entry.value[i],
                                currency: currency,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  void _showAddSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (_) => const _AddIncomeSheet(),
    );
  }
}

// ── Income tile ───────────────────────────────────────────────────────────────

class _IncomeTile extends ConsumerWidget {
  final Income income;
  final String currency;
  const _IncomeTile({required this.income, required this.currency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = SchemeTheme.of(context);
    final theme = Theme.of(context);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: scheme.success.withValues(alpha: 0.15),
        child: Icon(
          Icons.arrow_downward_rounded,
          color: scheme.success,
          size: 20,
        ),
      ),
      title: Text(
        income.source,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        '${DateFormat('d MMM y').format(income.date)}${income.note.isNotEmpty ? ' · ${income.note}' : ''}',
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.muted),
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: MoneyText(
                income.amount,
                currency: currency,
                decimals: true,
                color: scheme.success,
                weight: FontWeight.bold,
                size: AppType.body,
                autoShrink: true,
                shrinkAlignment: Alignment.centerRight,
                textAlign: TextAlign.right,
              ),
            ),
            const SizedBox(width: 4),
            AppIconButton(
              icon: Icons.edit_outlined,
              tooltip: 'Edit income',
              color: scheme.muted,
              onPressed: () => _edit(context),
            ),
            AppIconButton(
              icon: Icons.close,
              tooltip: 'Delete income',
              color: scheme.muted,
              onPressed: () => _delete(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the same sheet as "Add Income", pre-filled with this entry.
  void _edit(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (_) => _AddIncomeSheet(initial: income),
    );
  }

  /// Deletes with an UNDO banner, matching the expense-delete pattern on
  /// home/transactions.
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    final scheme = SchemeTheme.of(context);
    // Capture the notifier before the await: deleting removes this tile, so
    // the UNDO callback cannot read `ref` afterwards (it throws on a
    // disposed widget). The captured notifier outlives the tile.
    final notifier = ref.read(incomeProvider.notifier);
    try {
      await notifier.deleteIncome(income.id);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete this income entry.')),
      );
      return;
    }
    messenger.clearMaterialBanners();
    messenger.showMaterialBanner(
      MaterialBanner(
        content: Text('Deleted "${income.source}" entry'),
        leading: Icon(Icons.delete_outline, color: scheme.error),
        backgroundColor: scheme.surface,
        forceActionsBelow: true,
        actions: [
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              messenger.hideCurrentMaterialBanner();
              notifier
                  .addIncome(income)
                  .catchError(
                    (_) => messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Could not restore the entry.'),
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
}

// ── Add income bottom sheet ───────────────────────────────────────────────────

class _AddIncomeSheet extends ConsumerStatefulWidget {
  /// When [initial] is given the sheet edits that entry in place (same id)
  /// instead of creating a new one.
  final Income? initial;

  const _AddIncomeSheet({this.initial});

  @override
  ConsumerState<_AddIncomeSheet> createState() => _AddIncomeSheetState();
}

class _AddIncomeSheetState extends ConsumerState<_AddIncomeSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _selectedSource = 'Salary';
  late DateTime _date;
  late DateTime _initialDate;
  bool _saving = false;
  String? _error;
  static const _sources = [
    'Salary',
    'Freelance',
    'Business',
    'Investment',
    'Gift',
    'Other',
  ];

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    // Date-only: the period grouping reads the calendar day, and a stray
    // time-of-day would only risk drifting across a period boundary.
    _date = dateOnly(initial?.date ?? DateTime.now());
    _initialDate = _date;
    if (initial != null) {
      _amountCtrl.text = initial.amount.toString();
      _noteCtrl.text = initial.note;
      // Kept verbatim even when it is not one of the chips (e.g. restored
      // from a backup) so an edit never silently relabels the source.
      _selectedSource = initial.source;
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  /// Edits diff against the stored entry; a new entry is dirty once anything
  /// is typed, the source leaves its default, or the date leaves today.
  bool _hasInput() {
    final initial = widget.initial;
    final dateChanged = !isSameDay(_date, _initialDate);
    if (initial == null) {
      return _amountCtrl.text.trim().isNotEmpty ||
          _noteCtrl.text.trim().isNotEmpty ||
          _selectedSource != 'Salary' ||
          dateChanged;
    }
    if (parsePositiveAmount(_amountCtrl.text) != initial.amount) return true;
    if (_noteCtrl.text.trim() != initial.note.trim()) return true;
    return _selectedSource != initial.source || dateChanged;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = parsePositiveAmount(_amountCtrl.text);
    if (amount == null) {
      setState(() => _error = 'Enter a valid amount');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final income = Income(
      // An edit keeps the original id; only a new entry mints one.
      id: widget.initial?.id ?? const Uuid().v4(),
      amount: amount,
      source: _selectedSource,
      date: _date,
      note: _noteCtrl.text.trim(),
    );
    try {
      final notifier = ref.read(incomeProvider.notifier);
      if (_editing) {
        await notifier.updateIncome(income);
      } else {
        await notifier.addIncome(income);
      }
      if (mounted) Navigator.pop(context);
      HapticFeedback.mediumImpact();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save income. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final currency = ref.read(appSettingsProvider).currency;

    final sheet = Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSheetHeader(
              title: _editing ? 'Edit Income' : 'Log Income',
              onClose: () => Navigator.of(context).maybePop(),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.xl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Source chips
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: _sources.map((src) {
                      final selected = _selectedSource == src;
                      return AppPill(
                        label: src,
                        selected: selected,
                        onTap: () => setState(() => _selectedSource = src),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Amount ($currency)',
                      prefixIcon: const Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Date — mirrors the expense pickers (calendar icon + formatted
                  // day) so income can be logged for the day it was received.
                  AppButton(
                    label: DateFormat('d MMM yyyy').format(_date),
                    icon: Icons.calendar_today,
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onPressed: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.md),

                  TextField(
                    controller: _noteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Note (optional)',
                      prefixIcon: const Icon(Icons.note_outlined),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),

                  AppButton(
                    label: _editing ? 'Update' : 'Save',
                    expand: true,
                    loading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return UnsavedChangesGuard(
      hasChanges: _hasInput,
      isBusy: () => _saving,
      child: sheet,
    );
  }
}

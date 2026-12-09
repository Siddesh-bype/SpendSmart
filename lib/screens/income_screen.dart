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
import '../widgets/money_text.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Income',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Center(
              child: Material(
                color: scheme.ctaFill,
                borderRadius: AppRadius.mdAll,
                child: InkWell(
                  borderRadius: AppRadius.mdAll,
                  onTap: () => _showAddSheet(context),
                  child: AppTapTarget(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 18, color: scheme.ctaText),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Add Income',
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
        ],
      ),
      body: Column(
        children: [
          // Summary card — solid surface + 1px border
          Container(
            margin: const EdgeInsets.all(AppSpacing.lg),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: AppRadius.mdAll,
              border: Border.all(color: scheme.border),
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
                        style: TextStyle(
                          color: scheme.muted,
                          fontSize: AppType.caption,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: MoneyText(
                          thisPeriodTotal,
                          currency: currency,
                          decimals: true,
                          color: scheme.ink,
                          size: AppType.title,
                          weight: FontWeight.bold,
                        ),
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
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 72,
                      color: scheme.muted.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No income recorded',
                      style: TextStyle(
                        fontSize: AppType.headline,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Use Add Income to log your salary, freelance, or any income.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.muted,
                        fontSize: AppType.label,
                      ),
                    ),
                  ],
                ),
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
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.key.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: AppType.label,
                                  color: scheme.muted,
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
                                  currency: currency,
                                  decimals: true,
                                  weight: FontWeight.bold,
                                  size: AppType.label,
                                  color: scheme.success,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.mdAll,
                          side: BorderSide(color: scheme.border),
                        ),
                        child: Column(
                          children: entry.value
                              .map(
                                (inc) => _IncomeTile(
                                  income: inc,
                                  currency: currency,
                                ),
                              )
                              .toList(),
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: AppType.body,
        ),
      ),
      subtitle: Text(
        '${DateFormat('d MMM y').format(income.date)}${income.note.isNotEmpty ? ' · ${income.note}' : ''}',
        style: TextStyle(fontSize: AppType.caption, color: scheme.muted),
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: MoneyText(
                  income.amount,
                  currency: currency,
                  decimals: true,
                  color: scheme.success,
                  weight: FontWeight.bold,
                  size: AppType.body,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(Icons.edit_outlined, size: 18, color: scheme.muted),
              tooltip: 'Edit income',
              onPressed: () => _edit(context),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              style: IconButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            IconButton(
              icon: Icon(Icons.close, size: 18, color: scheme.muted),
              tooltip: 'Delete income',
              onPressed: () => _delete(context, ref),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              style: IconButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.muted.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _editing ? 'Edit Income' : 'Log Income',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  color: scheme.muted,
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Source chips
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _sources.map((src) {
                final selected = _selectedSource == src;
                return ChoiceChip(
                  label: Text(src),
                  selected: selected,
                  selectedColor: scheme.ctaFill,
                  labelStyle: TextStyle(
                    color: selected ? scheme.ctaText : null,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (_) => setState(() => _selectedSource = src),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Amount ($currency)',
                prefixIcon: const Icon(Icons.attach_money),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.mdAll,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Date — mirrors the expense pickers (calendar icon + formatted
            // day) so income can be logged for the day it was received.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  DateFormat('d MMM yyyy').format(_date),
                  style: TextStyle(color: scheme.primary),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: scheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.mdAll,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _pickDate,
              ),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _noteCtrl,
              decoration: InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: const Icon(Icons.note_outlined),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.mdAll,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: scheme.error, fontSize: AppType.label),
              ),
            ],
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.ctaFill,
                  foregroundColor: scheme.ctaText,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.mdAll,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_saving) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Text(
                      _editing ? 'Update' : 'Save',
                      style: const TextStyle(
                        fontSize: AppType.headline,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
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

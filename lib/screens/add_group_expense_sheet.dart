import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/split_group.dart';
import '../models/group_expense.dart';
import '../providers/group_expense_provider.dart';
import '../providers/app_settings_provider.dart';
import '../utils/constants.dart';
import '../utils/date_extension.dart';
import '../utils/participant_display.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../utils/validation.dart';
import '../widgets/money_text.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_list_row.dart';
import '../widgets/ui/app_sheet.dart';
import '../widgets/unsaved_changes.dart';

class AddGroupExpenseSheet extends ConsumerStatefulWidget {
  final SplitGroup group;

  const AddGroupExpenseSheet({super.key, required this.group});

  @override
  ConsumerState<AddGroupExpenseSheet> createState() =>
      _AddGroupExpenseSheetState();
}

class _AddGroupExpenseSheetState extends ConsumerState<AddGroupExpenseSheet> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _uuid = const Uuid();

  late String _paidBy;
  // Payer at open time; the dropdown is pre-filled, so only a change counts.
  late String _initialPaidBy;
  bool _equalSplit = true;
  late DateTime _date;
  // Date (date-only) at open time; only a move away from it counts as input
  // for the unsaved-changes guard.
  late DateTime _initialDate;
  late Map<String, TextEditingController> _shareCtrls;
  String? _errorMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _paidBy = widget.group.participants.isEmpty
        ? ''
        : widget.group.participants.first.id;
    _initialPaidBy = _paidBy;
    final now = DateTime.now();
    _date = dateOnly(now);
    _initialDate = _date;
    _shareCtrls = {
      for (final p in widget.group.participants) p.id: TextEditingController(),
    };
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    for (final c in _shareCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onAmountChanged() {
    if (!_equalSplit) return;
    final amount = parsePositiveAmount(_amountCtrl.text) ?? 0;
    final participants = widget.group.participants;
    if (amount > 0 && participants.isNotEmpty) {
      final shares = splitEvenly(amount, participants.length);
      for (var i = 0; i < participants.length; i++) {
        _shareCtrls[participants[i].id]!.text = shares[i].toStringAsFixed(2);
      }
    } else {
      // A cleared amount must not leave the previous split behind.
      for (final c in _shareCtrls.values) {
        c.clear();
      }
    }
  }

  /// Share amounts to store. Equal split is derived from the total instead of
  /// the controllers so a stale custom entry can never contradict the toggle.
  List<double> _shareAmounts(double amount) {
    final participants = widget.group.participants;
    if (_equalSplit) return splitEvenly(amount, participants.length);
    return [
      for (final p in participants)
        parsePositiveAmount(_shareCtrls[p.id]!.text) ?? 0,
    ];
  }

  double get _totalShares {
    double total = 0;
    for (final c in _shareCtrls.values) {
      total += double.tryParse(c.text.trim()) ?? 0;
    }
    return total;
  }

  Future<void> _save() async {
    if (_saving) return;
    final desc = _descCtrl.text.trim();
    final amount = parsePositiveAmount(_amountCtrl.text);
    if (desc.isEmpty || amount == null) {
      setState(
        () => _errorMessage = 'Please enter a valid description and amount',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid description and amount'),
        ),
      );
      return;
    }

    final shareAmounts = _shareAmounts(amount);
    final shares = [
      for (var i = 0; i < widget.group.participants.length; i++)
        ParticipantShare(
          participantId: widget.group.participants[i].id,
          amount: shareAmounts[i],
        ),
    ];

    if (shares.any((share) => share.amount <= 0)) {
      setState(
        () =>
            _errorMessage = 'Every participant share must be greater than zero',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Every participant share must be greater than zero'),
        ),
      );
      return;
    }

    final diff = (amount - shareAmounts.fold<double>(0, (sum, v) => sum + v))
        .abs();
    if (diff > 0.02) {
      setState(
        () => _errorMessage =
            'Shares must sum to total (difference: ${diff.toStringAsFixed(2)})',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Shares must sum to total (difference: ${diff.toStringAsFixed(2)})',
          ),
        ),
      );
      return;
    }

    final expense = GroupExpense(
      id: _uuid.v4(),
      groupId: widget.group.id,
      description: desc,
      totalAmount: amount,
      paidBy: _paidBy,
      shares: shares,
      date: _date,
      note: _noteCtrl.text.trim(),
    );

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await ref.read(groupExpenseProvider.notifier).addExpense(expense);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        const SnackBar(content: Text('Group expense added')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorMessage = 'Could not save the group expense. Try again.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save the group expense. Try again.'),
          ),
        );
      }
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
      // Date-only: group expenses are displayed and reconciled by day, so a
      // carried time-of-day would be noise (and could break the guard diff).
      setState(() => _date = dateOnly(picked));
    }
  }

  /// Share controllers are deliberately not read: in equal-split mode they are
  /// derived from the amount, so they would always look like input.
  bool _hasInput() {
    if (_descCtrl.text.trim().isNotEmpty ||
        _amountCtrl.text.trim().isNotEmpty ||
        _noteCtrl.text.trim().isNotEmpty) {
      return true;
    }
    if (!_equalSplit) return true;
    if (_paidBy != _initialPaidBy) return true;
    // Picking a different day is input; re-picking today is not.
    return !isSameDay(_date, _initialDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final currency = ref.watch(appSettingsProvider).currency;
    final currencySymbol = currency.isNotEmpty ? currency : '\$';

    final sheet = Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Non-dismissible so drag/barrier cannot bypass the
            // unsaved-changes guard; this is the visible way out and it
            // routes through the guard via maybePop.
            AppSheetHeader(
              title: 'Add Expense',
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
                  TextField(
                    controller: _descCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Description',
                      hintText: 'e.g., Dinner at restaurant',
                      prefixIcon: const Icon(Icons.description_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _onAmountChanged(),
                    decoration: InputDecoration(
                      labelText: 'Amount ($currencySymbol)',
                      prefixIcon: const Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  // Date — mirrors the expense pickers (calendar icon + formatted
                  // day) so a past group bill is recorded on its actual day.
                  AppButton(
                    label: DateFormat('d MMM yyyy').format(_date),
                    icon: Icons.calendar_today,
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onPressed: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _paidBy,
                    decoration: InputDecoration(
                      labelText: 'Paid by',
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    items: widget.group.participants.map((p) {
                      return DropdownMenuItem(
                        value: p.id,
                        child: Text(participantDisplayName(p.name)),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _paidBy = v!),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Equal Split'),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Custom'),
                        ),
                      ],
                      selected: {_equalSplit},
                      onSelectionChanged: (selection) {
                        setState(() => _equalSplit = selection.first);
                        if (selection.first) _onAmountChanged();
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ...widget.group.participants.map((p) {
                    final color = Color(p.avatarColorValue);
                    return AppListRow(
                      title: participantDisplayName(p.name),
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: color,
                        child: Text(
                          participantInitial(p.name),
                          style: TextStyle(
                            color: Scheme.onAvatar(color),
                            fontWeight: FontWeight.bold,
                            fontSize: AppType.caption,
                          ),
                        ),
                      ),
                      trailing: SizedBox(
                        width: 100,
                        child: TextField(
                          controller: _shareCtrls[p.id],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          readOnly: _equalSplit,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: AppType.body),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      minHeight: 36,
                    );
                  }),
                  if (!_equalSplit)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        'Total: ${formatMoney(_totalShares, currency: currencySymbol, decimals: true)} / ${formatMoney(double.tryParse(_amountCtrl.text.trim()) ?? 0, currency: currencySymbol, decimals: true)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color:
                              (_totalShares -
                                          (double.tryParse(
                                                _amountCtrl.text.trim(),
                                              ) ??
                                              0))
                                      .abs() <
                                  0.02
                              ? scheme.success
                              : scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _noteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Note (optional)',
                      prefixIcon: const Icon(Icons.note_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (_errorMessage != null) ...[
                    Text(
                      _errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  AppButton(
                    label: _saving ? 'Saving…' : 'Add Expense',
                    expand: true,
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

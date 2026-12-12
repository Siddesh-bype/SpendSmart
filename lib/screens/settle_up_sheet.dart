import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/group_expense.dart';
import '../models/split_group.dart';
import '../providers/group_expense_provider.dart';
import '../providers/app_settings_provider.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../utils/participant_display.dart';
import '../widgets/money_text.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_sheet.dart';

class SettleUpSheet extends ConsumerStatefulWidget {
  final GroupExpense expense;
  final SplitGroup group;

  const SettleUpSheet({super.key, required this.expense, required this.group});

  @override
  ConsumerState<SettleUpSheet> createState() => _SettleUpSheetState();
}

class _SettleUpSheetState extends ConsumerState<SettleUpSheet> {
  bool _saving = false;
  String? _error;

  Future<void> _settle() async {
    if (_saving || widget.expense.isSettled) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(groupExpenseProvider.notifier)
          .settleExpense(widget.expense.id);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        const SnackBar(content: Text('Marked as settled')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not settle this expense. Try again.';
      });
    }
  }

  Future<void> _unsettle() async {
    // Settling only flips a flag, so undoing it is the same shape: no amounts
    // or shares change, and balances recompute from the active expenses.
    if (_saving || !widget.expense.isSettled) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(groupExpenseProvider.notifier)
          .unsettleExpense(widget.expense.id);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        const SnackBar(content: Text('Marked as unsettled')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not unsettle this expense. Try again.';
      });
    }
  }

  String _participantName(String id) {
    final match = widget.group.participants
        .where((p) => p.id == id)
        .firstOrNull;
    return participantDisplayName(match?.name);
  }

  /// Net effect of the expense for one participant: the payer is out the
  /// whole total but credited their own share back, everyone else is out
  /// exactly their share. Settling stores no amount, so these rows are derived
  /// from the same expense object the provider keeps and cannot disagree with
  /// what is saved.
  Widget _shareRow(
    ParticipantShare share,
    GroupExpense expense,
    String paidByName,
    String currency,
    SchemeTheme scheme,
  ) {
    final net = share.participantId == expense.paidBy
        ? expense.totalAmount - share.amount
        : -share.amount;
    final getsBack = net >= 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _participantName(share.participantId),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.muted, fontSize: AppType.label),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            getsBack
                ? 'gets back ${formatMoney(net, currency: currency, decimals: true)}'
                : 'owes $paidByName ${formatMoney(net.abs(), currency: currency, decimals: true)}',
            style: TextStyle(
              color: getsBack ? scheme.success : scheme.error,
              fontSize: AppType.label,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expense = widget.expense;
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final currency = ref.watch(appSettingsProvider).currency;
    final paidByName = _participantName(expense.paidBy);

    final shareIds = {for (final s in expense.shares) s.participantId};
    final displayShares = [
      ...expense.shares,
      for (final p in widget.group.participants)
        if (!shareIds.contains(p.id))
          ParticipantShare(participantId: p.id, amount: 0),
    ];

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSheetHeader(title: 'Settle Expense', showGrabber: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        color: scheme.primary,
                        size: 48,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        expense.description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.muted,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        formatMoney(
                          expense.totalAmount,
                          currency: currency,
                          decimals: true,
                        ),
                        style: TextStyle(
                          fontSize: AppType.display,
                          fontWeight: FontWeight.bold,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Paid by $paidByName',
                        style: TextStyle(
                          color: scheme.muted,
                          fontSize: AppType.label,
                        ),
                      ),
                      if (displayShares.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Divider(
                          height: AppStroke.hairline,
                          thickness: AppStroke.hairline,
                          color: scheme.border,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        for (final share in displayShares)
                          _shareRow(
                            share,
                            expense,
                            paidByName,
                            currency,
                            scheme,
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                // A settled expense has exactly one action left. Rendering the dead
                // "Already settled" CTA above a live Unsettle button made the
                // disabled control look like the primary one.
                if (!expense.isSettled)
                  AppButton(
                    label: _saving ? 'Saving…' : 'Mark as Settled',
                    expand: true,
                    onPressed: _saving ? null : _settle,
                  )
                else
                  AppButton(
                    label: 'Unsettle',
                    variant: AppButtonVariant.danger,
                    expand: true,
                    onPressed: _saving ? null : _unsettle,
                  ),
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  expand: true,
                  onPressed: _saving ? null : () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

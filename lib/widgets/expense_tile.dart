import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../models/expense.dart';
import '../providers/app_settings_provider.dart';
import '../providers/expense_category_provider.dart';
import '../utils/date_extension.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import 'money_text.dart';

/// A single ledger entry.
///
/// Not a card: a continuous hairline rail runs down the list at [_railX] and
/// each entry hangs a short category-coloured tick off it. Amounts are
/// right-aligned in tabular figures so they stack into one column.
class ExpenseTile extends ConsumerWidget {
  /// Distance from the tile's left edge to the centre of the rail.
  static const double _railX = 20;

  /// Leading slot the tick is centred in, so tick centre == [_railX].
  static const double _tickSlot = _railX * 2;
  static const double _tickHeight = 24;

  final Expense expense;
  final VoidCallback? onEdit;
  final VoidCallback?
  onDelete; // Parent handles delete + undo so ref is always valid

  const ExpenseTile({
    super.key,
    required this.expense,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(appSettingsProvider).currency;
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final hairline = theme.dividerTheme.thickness ?? 1;
    final category = catalog.resolve(expense);
    final categoryColor = category.themeColor(scheme);

    return Stack(
      children: [
        // The rail. Sits behind the Slidable so it stays put while a row
        // slides, and spans the full tile height so entries share one line.
        Positioned(
          top: 0,
          bottom: 0,
          left: _railX - hairline / 2,
          width: hairline,
          child: ColoredBox(color: scheme.border),
        ),
        Slidable(
          key: ValueKey(expense.id),
          // startActionPane appears on a right swipe (Edit).
          startActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.25,
            children: [
              SlidableAction(
                onPressed: (_) {
                  HapticFeedback.lightImpact();
                  // Close Slidable FIRST, then open sheet
                  Slidable.of(context)?.close();
                  Future.microtask(() => onEdit?.call());
                },
                backgroundColor: scheme.primary,
                foregroundColor: scheme.ctaText,
                icon: Icons.edit_outlined,
                label: 'Edit',
              ),
            ],
          ),
          // endActionPane appears on a left swipe (Delete).
          // No DismissiblePane: a full swipe would hide the row before the
          // fire-and-forget delete finished, and a failed delete left it gone.
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.25,
            children: [
              SlidableAction(
                onPressed: (_) {
                  HapticFeedback.mediumImpact();
                  onDelete?.call();
                },
                backgroundColor: scheme.error,
                foregroundColor: scheme.ctaText,
                icon: Icons.delete_outline,
                label: 'Delete',
              ),
            ],
          ),
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onEdit?.call();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.only(
                  right: AppSpacing.lg,
                  top: AppSpacing.md,
                  bottom: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: _tickSlot,
                      child: Center(
                        child: Container(
                          width: 3,
                          height: _tickHeight,
                          decoration: BoxDecoration(
                            color: categoryColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                    Icon(category.icon, size: 18, color: scheme.muted),
                    const SizedBox(width: AppSpacing.md),
                    // Expanded, so the amount (non-flex) is measured at its
                    // intrinsic width first and the title yields instead.
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            expense.title,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatLedgerTimestamp(expense.date),
                            style: theme.textTheme.labelMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    // A non-flex child lays out at its intrinsic width, so the
                    // amount sits on the row's trailing edge: every amount in
                    // the list shares one right margin. As a `Flexible` it was
                    // given half the row and floated at the midpoint.
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 148),
                      child: MoneyText(
                        expense.amount,
                        currency: cur,
                        decimals: true,
                        size: AppType.headline,
                        weight: FontWeight.w700,
                        color: scheme.ink,
                        autoShrink: true,
                        shrinkAlignment: Alignment.centerRight,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

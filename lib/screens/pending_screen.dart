import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/expense_provider.dart';
import '../providers/app_settings_provider.dart';
import '../providers/merchant_memory_provider.dart';
import '../providers/service_provider.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../services/category_classifier.dart';
import '../services/ai_financial_advisor_service.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../widgets/empty_state.dart';

class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen> {
  bool _isAnalyzing = false;

  @override
  Widget build(BuildContext context) {
    final pending = ref
        .watch(expenseProvider)
        .where((e) => e.isUncategorized)
        .toList();
    final scheme = SchemeTheme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pending Categorization',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (pending.isNotEmpty)
            IconButton(
              tooltip: 'Auto-Categorize',
              onPressed: _isAnalyzing
                  ? null
                  : () async {
                      await _runAiAutoCategorize(context, pending);
                    },
              icon: _isAnalyzing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.auto_awesome, color: scheme.primary),
            ),
        ],
      ),
      body: pending.isEmpty
          ? EmptyState(
              icon: Icons.check_circle_outline,
              iconColor: scheme.success,
              title: 'All caught up!',
              subtitle: 'No pending transactions to categorize.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: scheme.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: scheme.warning.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.info_outline,
                            color: scheme.warning,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${pending.length} transaction${pending.length > 1 ? 's' : ''} need${pending.length == 1 ? 's' : ''} review',
                                style: TextStyle(
                                  color: scheme.ink,
                                  fontWeight: FontWeight.bold,
                                  fontSize: AppType.label,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Tap "Auto-Categorize" or select a category manually.',
                                style: TextStyle(
                                  color: scheme.muted,
                                  fontSize: AppType.caption,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).padding.bottom +
                          AppSpacing.lg,
                    ),
                    itemCount: pending.length,
                    itemBuilder: (_, i) => _PendingTile(
                      key: ValueKey(pending[i].id),
                      expense: pending[i],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _runAiAutoCategorize(BuildContext context, List<Expense> pending) async {
    if (_isAnalyzing) return;
    setState(() => _isAnalyzing = true);
    HapticFeedback.mediumImpact();

    try {
      // Let the busy spinner paint before the synchronous classifier runs;
      // without this yield the frame never rebuilds on long lists.
      await Future<void>.delayed(Duration.zero);
      if (!mounted || !context.mounted) return;

      final storage = ref.read(storageServiceProvider);
      final suggestions = AiFinancialAdvisorService.categorizePendingExpenses(
        expenses: pending,
        storageService: storage,
      );

      final confidentSuggestions = suggestions.where(
        (s) => (s.confidence == AiConfidence.high || s.confidence == AiConfidence.medium) && s.category != Category.other,
      ).toList();

      if (!mounted || !context.mounted) return;

      if (confidentSuggestions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No confident category matches found for remaining merchants. Please assign manually.'),
          ),
        );
        return;
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) => _AiBatchCategorizeSheet(
          suggestions: confidentSuggestions,
          onApplyAll: () async {
            final messenger = ScaffoldMessenger.of(context);
            final expensesNotifier = ref.read(expenseProvider.notifier);
            final merchantsNotifier = ref.read(merchantNotifierProvider.notifier);

            // Snapshot each suggested expense's current category before
            // anything changes, so Undo can restore it exactly.
            final previousById =
                <String, ({Category category, bool isUncategorized})>{};
            final currentById = {
              for (final expense in ref.read(expenseProvider))
                expense.id: expense,
            };
            for (final s in confidentSuggestions) {
              final previous = currentById[s.expenseId];
              if (previous != null) {
                previousById[s.expenseId] = (
                  category: previous.category,
                  isUncategorized: previous.isUncategorized,
                );
              }
            }

            // Snapshot each affected merchant's previous learned category
            // BEFORE anything is applied, so Undo can restore merchant
            // memory too: re-save the previous category, or remove the
            // entry when there was none. MerchantMemory stores a plain
            // built-in Category (no customCategoryId), so Category? is
            // the whole previous state; null means "no entry existed".
            final previousMerchantByMerchant = <String, Category?>{};
            for (final s in confidentSuggestions) {
              previousMerchantByMerchant.putIfAbsent(
                s.merchant,
                () => storage.getMerchantMemory(s.merchant)?.category,
              );
            }
            final appliedMerchants = <String>{};

            final undoById =
                <String, ({Category category, bool isUncategorized})>{};
            int applied = 0;
            var failed = 0;
            var merchantFailed = 0;
            for (final s in confidentSuggestions) {
              final previous = previousById[s.expenseId];
              try {
                final saved = await expensesNotifier.categorizeExpense(
                  s.expenseId,
                  s.category,
                );
                // The expense may have been deleted meanwhile: count it as
                // failed instead of over-reporting the batch summary.
                if (!saved) {
                  failed++;
                  continue;
                }
              } catch (_) {
                failed++;
                continue;
              }
              // The expense is categorized from here on, so it is counted and
              // made undoable even when only the merchant reminder write fails.
              applied++;
              if (previous != null) undoById[s.expenseId] = previous;
              try {
                await merchantsNotifier.correctMerchant(s.merchant, s.category);
                appliedMerchants.add(s.merchant);
              } catch (_) {
                merchantFailed++;
              }
            }

            if (sheetContext.mounted) Navigator.pop(sheetContext);
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  failed == 0 && merchantFailed == 0
                      ? 'Successfully auto-categorized $applied transaction${applied == 1 ? '' : 's'}!'
                      : merchantFailed == 0
                      ? '$applied categorized, $failed could not be saved. Try again for the rest.'
                      : failed == 0
                      ? '$applied categorized, but $merchantFailed merchant reminder${merchantFailed == 1 ? '' : 's'} could not be saved.'
                      : '$applied categorized, $failed could not be saved, and $merchantFailed merchant reminder${merchantFailed == 1 ? '' : 's'} failed to update.',
                ),
                duration: undoById.isEmpty
                    ? const Duration(seconds: 4)
                    : const Duration(seconds: 8),
                action: undoById.isEmpty
                    ? null
                    : SnackBarAction(
                        label: 'Undo',
                        onPressed: () async {
                          var restored = 0;
                          for (final entry in undoById.entries) {
                            try {
                              Expense? current;
                              for (final expense
                                  in ref.read(expenseProvider)) {
                                if (expense.id == entry.key) {
                                  current = expense;
                                  break;
                                }
                              }
                              if (current == null) continue;
                              await expensesNotifier.updateExpense(
                                current.copyWith(
                                  category: entry.value.category,
                                  isUncategorized:
                                      entry.value.isUncategorized,
                                ),
                              );
                              restored++;
                            } catch (_) {
                              // Keep undoing the rest; the count below
                              // reports only what was actually restored.
                            }
                          }
                          // Restore merchant memory for every merchant
                          // this batch actually re-taught. Best-effort and
                          // independent of the expense count above, so the
                          // Undo messages stay exactly as they were.
                          for (final entry
                              in previousMerchantByMerchant.entries) {
                            if (!appliedMerchants.contains(entry.key)) {
                              continue;
                            }
                            try {
                              final previousCategory = entry.value;
                              if (previousCategory == null) {
                                await storage.deleteMerchantMemory(entry.key);
                              } else {
                                await merchantsNotifier.correctMerchant(
                                  entry.key,
                                  previousCategory,
                                );
                              }
                            } catch (_) {
                              // Keep restoring the rest; a merchant rule
                              // that stays is reported nowhere, matching
                              // the expense count's best-effort undo.
                            }
                          }
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                restored == 0
                                    ? 'Could not undo the auto-categorization.'
                                    : restored < undoById.length
                                    ? 'Undid $restored auto-categorization${restored == 1 ? '' : 's'}; ${undoById.length - restored} could not be restored.'
                                    : 'Undid $restored auto-categorization${restored == 1 ? '' : 's'}.',
                              ),
                            ),
                          );
                        },
                      ),
              ),
            );
          },
        ),
      );
    } catch (e) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auto-categorization failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }
}

class _AiBatchCategorizeSheet extends StatefulWidget {
  final List<AiCategorySuggestion> suggestions;
  final Future<void> Function() onApplyAll;

  const _AiBatchCategorizeSheet({
    required this.suggestions,
    required this.onApplyAll,
  });

  @override
  State<_AiBatchCategorizeSheet> createState() =>
      _AiBatchCategorizeSheetState();
}

class _AiBatchCategorizeSheetState extends State<_AiBatchCategorizeSheet> {
  bool _applying = false;

  Future<void> _applyAll() async {
    if (_applying) return;
    setState(() => _applying = true);
    try {
      await widget.onApplyAll();
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.suggestions;
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final highConfidenceCount = suggestions.where((s) => s.confidence == AiConfidence.high).length;

    return Container(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            AppSpacing.lg,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.auto_awesome, color: scheme.primary, size: 20),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AI Categorization Results', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    Text(
                      '$highConfidenceCount high confidence, ${suggestions.length - highConfidenceCount} moderate match',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          Expanded(
            child: ListView.separated(
              itemCount: suggestions.length,
              separatorBuilder: (_, index) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final s = suggestions[idx];
                final isHigh = s.confidence == AiConfidence.high;
                final confidenceColor =
                    isHigh ? scheme.success : scheme.warning;
                final catColor = scheme.categoryColors[s.category.index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: catColor.withValues(alpha: 0.15),
                    child: Icon(s.category.icon, color: catColor, size: 18),
                  ),
                  title: Text(s.merchant, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${s.rationale} · ${isHigh ? 'High confidence' : 'Moderate match'}',
                    style: theme.textTheme.labelSmall,
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: confidenceColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: confidenceColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      s.category.displayName,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        fontWeight: FontWeight.bold,
                        color: confidenceColor,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _applying
                  ? null
                  : () async {
                      await _applyAll();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.ctaFill,
                foregroundColor: scheme.ctaText,
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              ),
              icon: _applying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline, size: 18),
              label: Text(
                _applying
                    ? 'Applying...'
                    : 'Apply All (${suggestions.length} Transactions)',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingTile extends ConsumerWidget {
  final Expense expense;
  const _PendingTile({super.key, required this.expense});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(appSettingsProvider).currency;
    final scheme = SchemeTheme.of(context);

    // Run instant heuristic check to see if AI has a high/medium suggestion for this item
    final storage = ref.watch(storageServiceProvider);
    final memoryCategory = storage.lookupMerchantCategory(expense.title);
    final quickClassify = CategoryClassifier.classify(expense.title);
    final suggestedCategory = memoryCategory ?? (quickClassify.category != Category.other ? quickClassify.category : null);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdAll,
        side: BorderSide(color: scheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    expense.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: AppType.body,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$cur${NumberFormat('#,##0.##').format(expense.amount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: scheme.ink,
                    fontSize: AppType.headline,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('MMM dd, yyyy  hh:mm a').format(expense.date),
              style: TextStyle(color: scheme.muted, fontSize: AppType.caption),
            ),
            if (suggestedCategory != null) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () => _categorize(context, ref, suggestedCategory),
                borderRadius: BorderRadius.circular(8),
                child: AppTapTarget(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: scheme.primary.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 13, color: scheme.primary),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'AI Suggestion: ${suggestedCategory.displayName}',
                            style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.bold,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· Tap to apply',
                          style: TextStyle(fontSize: AppType.caption, color: scheme.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Select Category:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: AppType.label),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: Category.values
                  .map(
                    (cat) {
                      final catColor = scheme.categoryColors[cat.index];
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _categorize(context, ref, cat),
                        child: AppTapTarget(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: catColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(cat.icon, size: 14, color: catColor),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    cat.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: catColor,
                                      fontSize: AppType.caption,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _categorize(
    BuildContext context,
    WidgetRef ref,
    Category cat,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final expenses = ref.read(expenseProvider.notifier);
    final merchants = ref.read(merchantNotifierProvider.notifier);
    try {
      final saved = await expenses.categorizeExpense(expense.id, cat);
      if (!saved) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${expense.title} no longer exists. Nothing was saved.',
            ),
          ),
        );
        return;
      }
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save ${expense.title}. Check your entries and try again.')),
      );
      return;
    }
    // The expense is saved and has left the list, so a merchant-memory
    // failure must not claim the whole save failed.
    try {
      await merchants.correctMerchant(expense.title, cat);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${expense.title} -> ${cat.displayName}. Expense saved, but the merchant rule could not be updated.',
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text('${expense.title} -> ${cat.displayName}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

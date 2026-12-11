import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/app_settings_provider.dart';
import '../providers/custom_category_provider.dart';
import '../providers/budget_provider.dart';
import '../providers/daily_goal_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/group_expense_provider.dart';
import '../providers/group_provider.dart';
import '../providers/income_provider.dart';
import '../providers/lending_provider.dart';
import '../providers/merchant_memory_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/recurring_expense_provider.dart';
import '../providers/service_provider.dart';
import '../services/tabular_import_service.dart';
import '../services/export_service.dart';
import '../services/pdf_export_service.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../utils/validation.dart';
import '../widgets/section_header.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_list_row.dart';
import '../widgets/ui/app_sheet.dart';
import '../widgets/unsaved_changes.dart';
import 'pdf_import_screen.dart';
import 'insights_screen.dart';
import 'lending_screen.dart';
import 'report_screen.dart';
import 'backup_screen.dart';
import 'category_manager_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// Guards the CSV/PDF import-export handlers against double-taps: a second
  /// tap mid-operation would re-open the picker or re-run an export.
  bool _dataBusy = false;

  /// Which guarded action turned [_dataBusy] on, so its tile can show a
  /// spinner instead of every tile merely looking disabled.
  String? _dataBusyAction;

  void _setDataBusy(String action) {
    setState(() {
      _dataBusy = true;
      _dataBusyAction = action;
    });
  }

  void _clearDataBusy() {
    if (!mounted) return;
    setState(() {
      _dataBusy = false;
      _dataBusyAction = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          // ── App info card ──────────────────────────────────────────
          const _AppInfoCard(),
          const SizedBox(height: AppSpacing.xl),

          const SectionHeader(title: 'Preferences'),
          _tileGroup([
            _tile(
              icon: Icons.payments_outlined,
              title: 'Currency',
              subtitle: settings.currency,
              showDivider: true,
              onTap: () => _editCurrency(context, ref, settings.currency),
            ),
            _tile(
              icon: Icons.account_balance_wallet,
              title: 'Monthly Budget',
              // Zero is the app-wide "unset" sentinel, not a real budget.
              subtitle: settings.monthlyBudget > 0
                  ? '${settings.currency}${settings.monthlyBudget.toStringAsFixed(0)}'
                  : 'Not set',
              showDivider: true,
              onTap: () => _editBudget(context, ref, settings.monthlyBudget),
            ),
            _tile(
              icon: Icons.calendar_month_outlined,
              title: 'Starting Day of Month',
              subtitle:
                  'Starts on the ${settings.startingDayOfMonth}${_ordinal(settings.startingDayOfMonth)}',
              onTap: () =>
                  _editStartingDay(context, ref, settings.startingDayOfMonth),
            ),
          ]),

          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Appearance'),
          _tileGroup([
            Builder(
              builder: (context) {
                final themeLabel = switch (settings.theme) {
                  'light' => 'Light',
                  'dark' => 'Dark',
                  _ => 'System',
                };
                return _tile(
                  icon: Icons.palette_outlined,
                  title: 'Theme',
                  subtitle: themeLabel,
                  onTap: () => _editTheme(context, ref, settings.theme),
                );
              },
            ),
          ]),

          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Planning'),
          _tileGroup([
            _tile(
              icon: Icons.insights,
              title: 'Spending Insights',
              subtitle: 'Smart tips and spending analysis',
              color: SchemeTheme.of(context).primary,
              showDivider: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const InsightsScreen()),
              ),
            ),
            _tile(
              icon: Icons.people_alt_outlined,
              title: 'Lend & Borrow',
              subtitle: 'Track money you gave or owe',
              color: SchemeTheme.of(context).primary,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LendingScreen()),
              ),
            ),
          ]),

          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Data & Import'),
          _tileGroup([
            _tile(
              icon: Icons.picture_as_pdf,
              title: 'Import Bank Statement (PDF)',
              subtitle: 'Auto-import transactions from your bank PDF',
              color: SchemeTheme.of(context).primary,
              showDivider: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PdfImportScreen()),
              ),
            ),
            _tile(
              icon: Icons.upload_file_rounded,
              title: 'Import CSV / Excel',
              subtitle: 'Import from a bank or SpendSmart CSV or XLSX file',
              color: SchemeTheme.of(context).primary,
              showDivider: true,
              busy: _dataBusyAction == 'importCsv',
              onTap: _dataBusy ? null : () => _importTabular(context, ref),
            ),
            _tile(
              icon: Icons.backup_outlined,
              title: 'Backup & Restore',
              subtitle: 'Create or merge an offline JSON backup',
              color: SchemeTheme.of(context).primary,
              showDivider: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BackupScreen()),
              ),
            ),
            _tile(
              icon: Icons.category_outlined,
              title: 'Manage Categories',
              subtitle: 'Create, rename, archive, or combine categories',
              color: SchemeTheme.of(context).primary,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const CategoryManagerScreen(),
                ),
              ),
            ),
          ]),

          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Export'),
          _tileGroup([
            _tile(
              icon: Icons.assessment_outlined,
              title: 'Report Center',
              subtitle: 'Configure and share date-to-date expense reports',
              color: SchemeTheme.of(context).primary,
              showDivider: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReportScreen()),
              ),
            ),
            _tile(
              icon: Icons.picture_as_pdf,
              title: 'Export to PDF',
              subtitle: 'Professional expense report with charts',
              color: SchemeTheme.of(context).muted,
              showDivider: true,
              busy: _dataBusyAction == 'exportPdf',
              onTap: _dataBusy
                  ? null
                  : () => _exportPDF(context, ref, settings.currency),
            ),
            _tile(
              icon: Icons.table_chart,
              title: 'Export to CSV',
              subtitle: 'Save expenses as a spreadsheet',
              color: SchemeTheme.of(context).muted,
              showDivider: true,
              busy: _dataBusyAction == 'exportCsv',
              onTap: _dataBusy ? null : () => _exportCSV(context, ref),
            ),
            _tile(
              icon: Icons.share_rounded,
              title: 'Share CSV Report',
              subtitle: 'Send expense data via WhatsApp, email, etc.',
              color: SchemeTheme.of(context).muted,
              busy: _dataBusyAction == 'shareCsv',
              onTap: _dataBusy ? null : () => _shareCSV(context, ref),
            ),
          ]),

          // Safe-area padding replaces the old 160px FAB spacer.
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Danger Zone'),
          AppCard(
            padding: EdgeInsets.zero,
            borderColor: SchemeTheme.of(context).error.withValues(alpha: 0.6),
            child: Column(
              children: [
                _tile(
                  icon: Icons.delete_forever_outlined,
                  title: 'Erase all data',
                  subtitle: 'Permanently delete all local data',
                  busy: _dataBusyAction == 'erase',
                  onTap: _dataBusy
                      ? null
                      : () => _confirmEraseAll(context, ref),
                  danger: true,
                ),
              ],
            ),
          ),
          SizedBox(
            height: AppSpacing.lg + MediaQuery.of(context).padding.bottom,
          ),
        ],
      ),
    );
  }

  /// One section's rows on a single flat card, divided by hairlines.
  Widget _tileGroup(List<Widget> tiles) => AppCard(
    padding: EdgeInsets.zero,
    child: Column(children: tiles),
  );

  /// Settings list row. [danger] is the destructive variant: an error-tinted
  /// card outline (applied by the caller) plus an error icon and chevron, so
  /// the danger is never carried by color alone.
  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
    Color? color,
    bool danger = false,
    bool busy = false,
    bool showDivider = false,
  }) {
    return Builder(
      builder: (context) {
        final scheme = SchemeTheme.of(context);
        final iconColor = danger ? scheme.error : (color ?? scheme.primary);

        return AppListRow(
          title: title,
          subtitle: subtitle,
          leading: AppIconTile(icon: icon, color: iconColor),
          trailing: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : danger && onTap != null
              ? Icon(Icons.chevron_right, color: scheme.error)
              : null,
          onTap: onTap,
          showDivider: showDivider,
        );
      },
    );
  }

  /// Confirm sheet for the wipe. Nothing is erased until "Erase everything"
  /// is tapped; Cancel stays the default-focused action.
  Future<void> _confirmEraseAll(BuildContext context, WidgetRef ref) async {
    // Held from the sheet opening until the wipe finishes, so a second tap
    // on the tile (or re-entry before the tile rebuilds as disabled)
    // cannot start a second erase.
    if (_dataBusy) return;
    _setDataBusy('erase');
    try {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          final scheme = SchemeTheme.of(sheetContext);
          return Padding(
            padding: const EdgeInsets.only(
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
                    Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.error,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Erase all data?',
                        style: Theme.of(sheetContext).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: scheme.error,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'This permanently deletes all expenses, budgets, income, '
                  'lendings, recurring rules, split groups, group expenses and '
                  'learned merchant data, goals, notifications and preferences '
                  'stored on this device. '
                  'This cannot be undone.',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                // Kept as a raw ElevatedButton: AppButton has no autofocus,
                // and Cancel must stay the default-focused action.
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    autofocus: true,
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: 'Erase everything',
                  variant: AppButtonVariant.danger,
                  expand: true,
                  onPressed: () => Navigator.pop(sheetContext, true),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
            ),
          );
        },
      );

      if (confirmed != true || !context.mounted) return;

      final failures = <String>[];
      try {
        await ref.read(storageServiceProvider).clearAllData();
      } catch (error) {
        failures.add(error.toString());
      }

      final prefs = ref.read(sharedPreferencesProvider);
      for (final key in const [
        'currency',
        'monthlyBudget',
        'monthlyIncome',
        'theme',
        'onboardingDone',
        'startingDayOfMonth',
        'goal_monthly_limit',
        'goal_enabled',
        'daily_goals',
        'app_notifications_v1',
      ]) {
        try {
          if (prefs.containsKey(key) && !await prefs.remove(key)) {
            failures.add('Could not remove preference "$key"');
          }
        } catch (error) {
          failures.add('$key: $error');
        }
      }

      // Rebuild providers even when one storage operation failed. This prevents
      // the UI from presenting stale in-memory data after a partial wipe.
      ref.invalidate(appSettingsProvider);
      ref.invalidate(expenseProvider);
      ref.invalidate(budgetProvider);
      ref.invalidate(incomeProvider);
      ref.invalidate(lendingProvider);
      ref.invalidate(recurringExpenseProvider);
      ref.invalidate(splitGroupProvider);
      ref.invalidate(groupExpenseProvider);
      ref.invalidate(merchantNotifierProvider);
      ref.invalidate(dailyGoalProvider);
      ref.invalidate(notificationProvider);
      ref.invalidate(customCategoryProvider);

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      if (failures.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Data was partially erased. ${failures.join(' ')}'),
            backgroundColor: SchemeTheme.of(context).error,
          ),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('All data erased')));
      }
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _importTabular(BuildContext context, WidgetRef ref) async {
    if (_dataBusy) return;
    _setDataBusy('importCsv');
    try {
      await _runTabularImport(context, ref);
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _runTabularImport(BuildContext context, WidgetRef ref) async {
    final memoryLookup = ref
        .read(storageServiceProvider)
        .lookupMerchantCategory;
    TabularImportResult? result;
    try {
      result = await TabularImportService.pickAndParse(
        memoryLookup: memoryLookup,
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not read the selected file.'),
          backgroundColor: SchemeTheme.of(context).error,
        ),
      );
      return;
    }

    if (result == null) return;

    if (!context.mounted) return;

    if (result.imported.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errors.isNotEmpty
                ? 'No valid rows found. ${result.errors.first}'
                : 'No valid rows found in the file.',
          ),
          backgroundColor: SchemeTheme.of(context).error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.cardAll),
        ),
      );
      return;
    }

    final skippedInfo = result.skipped > 0
        ? '  ${result.skipped} rows skipped.'
        : '';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import CSV / Excel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Found ${result!.imported.length} transactions to import.$skippedInfo',
            ),
            if (result.errors.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                '${result.errors.length} row(s) had errors and will be skipped.',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: SchemeTheme.of(ctx).warning,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              'Existing or repeated matching transactions will be skipped. Continue?',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          AppButton(label: 'Import', onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    int inserted;
    try {
      inserted = await ref
          .read(expenseProvider.notifier)
          .importExpenses(result.imported);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not import the selected transactions.'),
        ),
      );
      return;
    }

    if (!context.mounted) return;
    final duplicates = result.imported.length - inserted;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported $inserted transaction(s). '
          '${result.skipped} invalid row(s), $duplicates duplicate(s) skipped.',
        ),
        backgroundColor: SchemeTheme.of(context).success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.cardAll),
      ),
    );
  }

  Future<void> _exportPDF(
    BuildContext context,
    WidgetRef ref,
    String currency,
  ) async {
    if (_dataBusy) return;
    _setDataBusy('exportPdf');
    try {
      await _runPdfExport(context, ref, currency);
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _runPdfExport(
    BuildContext context,
    WidgetRef ref,
    String currency,
  ) async {
    final expenses = ref.read(expenseProvider).toList();
    if (expenses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transactions to export')),
      );
      return;
    }
    try {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Generating PDF report...')));
      final path = await PdfExportService.exportToPDF(
        expenses,
        currency: currency,
      );
      if (!context.mounted) return;
      await OpenFilex.open(path);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF export failed. Try again.')),
      );
    }
  }

  Future<void> _exportCSV(BuildContext context, WidgetRef ref) async {
    if (_dataBusy) return;
    _setDataBusy('exportCsv');
    try {
      final expenses = ref.read(expenseProvider);
      if (expenses.isEmpty) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No transactions to export')),
        );
        return;
      }
      final path = await ExportService.exportToCSV(expenses);
      if (!context.mounted) return;
      await OpenFilex.open(path);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('CSV export failed. Try again.')),
      );
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _shareCSV(BuildContext context, WidgetRef ref) async {
    if (_dataBusy) return;
    _setDataBusy('shareCsv');
    try {
      await _runCsvShare(context, ref);
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _runCsvShare(BuildContext context, WidgetRef ref) async {
    final expenses = ref.read(expenseProvider);
    if (expenses.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No transactions to share')));
      return;
    }
    try {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Preparing report...')));
      final path = await ExportService.exportToCSV(expenses);
      await Share.shareXFiles(
        [XFile(path)],
        subject: 'SpendSmart Expense Report',
        text: 'My expense report from SpendSmart',
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share the report. Try again.')),
      );
    }
  }

  /// Shared scaffold for the settings edit sheets: padded column with a bold
  /// title, sheet-specific [content], and a full-width CTA. The CTA runs
  /// [onConfirm] (if given) and pops only when it returns true, so a rejected
  /// value keeps the sheet and the user's input on screen; without one it
  /// just pops.
  Future<void> _showEditSheet(
    BuildContext context, {
    required String title,
    required Widget Function(BuildContext sheetContext) content,
    String buttonLabel = 'Done',
    Future<bool> Function()? onConfirm,
    bool Function()? hasChanges,
  }) async {
    final guardChanges = hasChanges;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: guardChanges == null,
      enableDrag: guardChanges == null,
      builder: (sheetContext) => _SettingsEditSheet(
        title: title,
        content: content,
        buttonLabel: buttonLabel,
        onConfirm: onConfirm,
        hasChanges: guardChanges,
      ),
    );
  }

  void _editCurrency(BuildContext context, WidgetRef ref, String current) {
    _showEditSheet(
      context,
      title: 'Select Currency',
      content: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in ['₹', '\$', '€', '£', '¥'])
            AppListRow(
              title: c,
              // A null trailing would fall back to the automatic chevron.
              trailing: c == current
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : const SizedBox.shrink(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              onTap: () {
                ref.read(appSettingsProvider.notifier).updateCurrency(c);
                Navigator.pop(sheetContext);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _editBudget(
    BuildContext context,
    WidgetRef ref,
    double current,
  ) async {
    final amountField = GlobalKey<_BudgetAmountFieldState>();
    final initialText = current > 0 ? current.toStringAsFixed(0) : '';
    _showEditSheet(
      context,
      title: 'Monthly Budget',
      buttonLabel: 'Save',
      hasChanges: () {
        final raw = (amountField.currentState?.text ?? initialText).trim();
        if (raw == initialText) return false;
        if (current <= 0) return raw.isNotEmpty;
        final parsed = parsePositiveAmount(raw);
        return parsed == null || parsed != current;
      },
      content: (sheetContext) => _BudgetAmountField(
        key: amountField,
        initialText: initialText,
        currency: ref.read(appSettingsProvider).currency,
        showRemove: current > 0,
        onRemove: () async {
          HapticFeedback.mediumImpact();
          await ref.read(appSettingsProvider.notifier).updateBudget(0);
          if (sheetContext.mounted) Navigator.pop(sheetContext);
        },
      ),
      onConfirm: () async {
        final val = parsePositiveAmount(amountField.currentState?.text ?? '');
        if (val == null) {
          amountField.currentState?.setError('Enter a valid monthly budget');
          return false;
        }
        HapticFeedback.mediumImpact();
        await ref.read(appSettingsProvider.notifier).updateBudget(val);
        return true;
      },
    );
  }

  void _editStartingDay(BuildContext context, WidgetRef ref, int current) {
    _showEditSheet(
      context,
      title: 'Starting Day of Month',
      content: (sheetContext) => SizedBox(
        height: 240,
        width: double.maxFinite,
        child: ListView.builder(
          itemCount: 28,
          itemBuilder: (context, index) {
            final day = index + 1;
            return AppListRow(
              title: 'Day $day',
              // A null trailing would fall back to the automatic chevron.
              trailing: day == current
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : const SizedBox.shrink(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              onTap: () {
                ref.read(appSettingsProvider.notifier).updateStartingDay(day);
                Navigator.pop(sheetContext);
              },
            );
          },
        ),
      ),
    );
  }

  void _editTheme(BuildContext context, WidgetRef ref, String current) {
    const options = [
      ('light', 'Light', Icons.wb_sunny_outlined),
      ('dark', 'Dark', Icons.nightlight_outlined),
      ('system', 'System Default', Icons.brightness_auto),
    ];
    _showEditSheet(
      context,
      title: 'Select Theme',
      content: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in options)
            AppListRow(
              title: t.$2,
              leading: AppIconTile(icon: t.$3),
              // A null trailing would fall back to the automatic chevron.
              trailing: current == t.$1
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : const SizedBox.shrink(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              onTap: () {
                ref.read(appSettingsProvider.notifier).updateTheme(t.$1);
                Navigator.pop(sheetContext);
              },
            ),
        ],
      ),
    );
  }

  String _ordinal(int number) {
    if (number >= 11 && number <= 13) return 'th';
    switch (number % 10) {
      case 1:
        return 'st';
      case 2:
        return 'nd';
      case 3:
        return 'rd';
      default:
        return 'th';
    }
  }
}

// ── App info card ──────────────────────────────────────────────────────────────

class _AppInfoCard extends StatefulWidget {
  const _AppInfoCard();

  @override
  State<_AppInfoCard> createState() => _AppInfoCardState();
}

class _AppInfoCardState extends State<_AppInfoCard> {
  late final Future<PackageInfo> _packageInfoFuture;

  @override
  void initState() {
    super.initState();
    _packageInfoFuture = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: AppRadius.cardAll,
            child: Image.asset('assets/images/logo.png', width: 80, height: 80),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('SpendSmart', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          FutureBuilder<PackageInfo>(
            future: _packageInfoFuture, // cached — not recreated on rebuild
            builder: (context, snapshot) => Text(
              'v${snapshot.data?.version ?? '2.1.0'}',
              style: theme.textTheme.labelMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Your personal expense tracker',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Monthly-budget amount field for the settings sheet. Owns its controller and
/// error state so disposal is framework-ordered (State.dispose runs after the
/// TextField unmounts), instead of racing the sheet's pop animation.
class _BudgetAmountField extends StatefulWidget {
  const _BudgetAmountField({
    super.key,
    required this.initialText,
    required this.currency,
    required this.showRemove,
    required this.onRemove,
  });

  final String initialText;
  final String currency;
  final bool showRemove;
  final Future<void> Function() onRemove;

  @override
  State<_BudgetAmountField> createState() => _BudgetAmountFieldState();
}

class _BudgetAmountFieldState extends State<_BudgetAmountField> {
  late final TextEditingController _ctrl;
  String? _error;

  String get text => _ctrl.text;

  void setError(String? error) {
    if (mounted) setState(() => _error = error);
  }

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          onChanged: (v) {
            setState(() {
              _error = v.trim().isEmpty
                  ? null
                  : (parsePositiveAmount(v) == null
                        ? 'Enter a valid monthly budget'
                        : null);
            });
          },
          decoration: InputDecoration(
            labelText: 'Total monthly budget',
            prefixText: '${widget.currency} ',
            errorText: _error,
          ),
        ),
        if (widget.showRemove)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () => widget.onRemove(),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Remove budget'),
            ),
          ),
      ],
    );
  }
}

class _SettingsEditSheet extends StatefulWidget {
  const _SettingsEditSheet({
    required this.title,
    required this.content,
    required this.buttonLabel,
    required this.onConfirm,
    required this.hasChanges,
  });

  final String title;
  final Widget Function(BuildContext sheetContext) content;
  final String buttonLabel;
  final Future<bool> Function()? onConfirm;
  final bool Function()? hasChanges;

  @override
  State<_SettingsEditSheet> createState() => _SettingsEditSheetState();
}

class _SettingsEditSheetState extends State<_SettingsEditSheet> {
  bool _saving = false;

  Future<void> _handleConfirm() async {
    if (_saving) return;
    final onConfirm = widget.onConfirm;
    if (onConfirm == null) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      final shouldPop = await onConfirm();
      if (shouldPop && mounted) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheet = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSheetHeader(
          title: widget.title,
          showGrabber: true,
          onClose: widget.hasChanges != null && !_saving
              ? () => Navigator.of(context).maybePop()
              : null,
        ),
        Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            top: AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              widget.content(context),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: widget.buttonLabel,
                expand: true,
                loading: _saving,
                onPressed: _saving ? null : _handleConfirm,
              ),
            ],
          ),
        ),
      ],
    );
    final hasChanges = widget.hasChanges;
    if (hasChanges == null) return sheet;
    return UnsavedChangesGuard(
      hasChanges: hasChanges,
      isBusy: () => _saving,
      child: sheet,
    );
  }
}

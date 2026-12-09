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
import '../services/csv_import_service.dart';
import '../services/export_service.dart';
import '../services/pdf_export_service.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../utils/validation.dart';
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
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── App info card ──────────────────────────────────────────
          const _AppInfoCard(),
          const SizedBox(height: 24),

          _sectionTitle('Preferences'),
          _tile(
            icon: Icons.payments_outlined,
            title: 'Currency',
            subtitle: Text(settings.currency),
            onTap: () => _editCurrency(context, ref, settings.currency),
          ),
          _tile(
            icon: Icons.account_balance_wallet,
            title: 'Monthly Budget',
            subtitle: Text(
              // Zero is the app-wide "unset" sentinel, not a real budget.
              settings.monthlyBudget > 0
                  ? '${settings.currency}${settings.monthlyBudget.toStringAsFixed(0)}'
                  : 'Not set',
            ),
            onTap: () => _editBudget(context, ref, settings.monthlyBudget),
          ),
          _tile(
            icon: Icons.calendar_month_outlined,
            title: 'Starting Day of Month',
            subtitle: Text(
              'Starts on the ${settings.startingDayOfMonth}${_ordinal(settings.startingDayOfMonth)}',
            ),
            onTap: () =>
                _editStartingDay(context, ref, settings.startingDayOfMonth),
          ),

          const SizedBox(height: 16),
          _sectionTitle('Appearance'),
          Builder(
            builder: (context) {
              final scheme = SchemeTheme.of(context);
              final themeMeta = switch (settings.theme) {
                'light' => (Icons.wb_sunny_outlined, 'Light'),
                'dark' => (Icons.nightlight_outlined, 'Dark'),
                _ => (Icons.brightness_auto, 'System'),
              };
              return _tile(
                icon: Icons.palette_outlined,
                title: 'Theme',
                subtitle: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(themeMeta.$1, size: 14, color: scheme.muted),
                    const SizedBox(width: 4),
                    Text(
                      themeMeta.$2,
                      style: TextStyle(
                        color: scheme.muted,
                        fontSize: AppType.caption,
                      ),
                    ),
                  ],
                ),
                onTap: () => _editTheme(context, ref, settings.theme),
              );
            },
          ),

          const SizedBox(height: 16),
          _sectionTitle('Planning'),
          _tile(
            icon: Icons.insights,
            title: 'Spending Insights',
            subtitle: const Text('Smart tips and spending analysis'),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const InsightsScreen()),
            ),
          ),
          _tile(
            icon: Icons.people_alt_outlined,
            title: 'Lend & Borrow',
            subtitle: const Text('Track money you gave or owe'),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LendingScreen()),
            ),
          ),

          const SizedBox(height: 16),
          _sectionTitle('Data & Import'),
          _tile(
            icon: Icons.picture_as_pdf,
            title: 'Import Bank Statement (PDF)',
            subtitle: const Text('Auto-import transactions from your bank PDF'),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PdfImportScreen()),
            ),
          ),
          _tile(
            icon: Icons.upload_file_rounded,
            title: 'Import CSV',
            subtitle: const Text(
              'Import expenses from a SpendSmart or custom CSV file',
            ),
            color: SchemeTheme.of(context).primary,
            busy: _dataBusyAction == 'importCsv',
            onTap: _dataBusy ? null : () => _importCSV(context, ref),
          ),
          _tile(
            icon: Icons.backup_outlined,
            title: 'Backup & Restore',
            subtitle: const Text('Create or merge an offline JSON backup'),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BackupScreen()),
            ),
          ),
          _tile(
            icon: Icons.category_outlined,
            title: 'Manage Categories',
            subtitle: const Text(
              'Create, rename, archive, or combine categories',
            ),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CategoryManagerScreen()),
            ),
          ),

          const SizedBox(height: 16),
          _sectionTitle('Export'),
          _tile(
            icon: Icons.assessment_outlined,
            title: 'Report Center',
            subtitle: const Text(
              'Configure and share date-to-date expense reports',
            ),
            color: SchemeTheme.of(context).primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReportScreen()),
            ),
          ),
          _tile(
            icon: Icons.picture_as_pdf,
            title: 'Export to PDF',
            subtitle: const Text('Professional expense report with charts'),
            color: SchemeTheme.of(context).muted,
            busy: _dataBusyAction == 'exportPdf',
            onTap: _dataBusy
                ? null
                : () => _exportPDF(context, ref, settings.currency),
          ),
          _tile(
            icon: Icons.table_chart,
            title: 'Export to CSV',
            subtitle: const Text('Save expenses as a spreadsheet'),
            color: SchemeTheme.of(context).muted,
            busy: _dataBusyAction == 'exportCsv',
            onTap: _dataBusy ? null : () => _exportCSV(context, ref),
          ),
          _tile(
            icon: Icons.share_rounded,
            title: 'Share CSV Report',
            subtitle: const Text('Send expense data via WhatsApp, email, etc.'),
            color: SchemeTheme.of(context).muted,
            busy: _dataBusyAction == 'shareCsv',
            onTap: _dataBusy ? null : () => _shareCSV(context, ref),
          ),

          // Safe-area padding replaces the old 160px FAB spacer.
          const SizedBox(height: 16),
          _sectionTitle('Danger Zone'),
          _tile(
            icon: Icons.delete_forever_outlined,
            title: 'Erase all data',
            subtitle: const Text('Permanently delete all local data'),
            busy: _dataBusyAction == 'erase',
            onTap: _dataBusy ? null : () => _confirmEraseAll(context, ref),
            danger: true,
          ),
          SizedBox(height: 16 + MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Builder(
    builder: (context) {
      final scheme = SchemeTheme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            color: scheme.muted,
            fontWeight: FontWeight.bold,
            fontSize: AppType.label,
            letterSpacing: 1.2,
          ),
        ),
      );
    },
  );

  /// Settings list tile. [danger] is the destructive variant: error-tinted
  /// outline plus error text AND icon, so the danger is never carried by
  /// color alone.
  Widget _tile({
    required IconData icon,
    required String title,
    Widget? subtitle,
    VoidCallback? onTap,
    Color? color,
    bool danger = false,
    bool busy = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Builder(
        builder: (context) {
          final scheme = SchemeTheme.of(context);
          final iconColor = danger ? scheme.error : (color ?? scheme.primary);

          return Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: AppRadius.mdAll,
              border: Border.all(
                color: danger
                    ? scheme.error.withValues(alpha: 0.6)
                    : scheme.border,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: danger
                        ? scheme.error.withValues(alpha: 0.12)
                        : scheme.tint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                title: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: danger ? scheme.error : scheme.ink,
                  ),
                ),
                subtitle: subtitle != null
                    ? DefaultTextStyle(
                        style: TextStyle(
                          color: scheme.muted,
                          fontSize: AppType.caption,
                        ),
                        child: subtitle,
                      )
                    : null,
                trailing: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : onTap != null
                    ? Icon(
                        Icons.chevron_right,
                        color: danger ? scheme.error : scheme.muted,
                      )
                    : null,
                onTap: onTap,
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
              ),
            ),
          );
        },
      ),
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
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    autofocus: true,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: scheme.ctaFill,
                      foregroundColor: scheme.ctaText,
                    ),
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: scheme.error,
                      foregroundColor: Theme.of(
                        sheetContext,
                      ).colorScheme.onError,
                    ),
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: const Text(
                      'Erase everything',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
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

  Future<void> _importCSV(BuildContext context, WidgetRef ref) async {
    if (_dataBusy) return;
    _setDataBusy('importCsv');
    try {
      await _runCsvImport(context, ref);
    } finally {
      _clearDataBusy();
    }
  }

  Future<void> _runCsvImport(BuildContext context, WidgetRef ref) async {
    final memoryLookup = ref
        .read(storageServiceProvider)
        .lookupMerchantCategory;
    CsvImportResult? result;
    try {
      result = await CsvImportService.pickAndParse(memoryLookup: memoryLookup);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not read the selected CSV file.'),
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
                : 'No valid rows found in the CSV.',
          ),
          backgroundColor: SchemeTheme.of(context).error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.mdAll,
          ),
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
        title: const Text('Import CSV'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Found ${result!.imported.length} transactions to import.$skippedInfo',
            ),
            if (result.errors.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '${result.errors.length} row(s) had errors and will be skipped.',
                style: TextStyle(
                  fontSize: AppType.caption,
                  color: SchemeTheme.of(context).warning,
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Existing or repeated matching transactions will be skipped. Continue?',
              style: TextStyle(fontSize: AppType.label),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: SchemeTheme.of(context).ctaFill,
              foregroundColor: SchemeTheme.of(context).ctaText,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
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
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c),
              trailing: c == current
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : null,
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
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Day $day'),
              trailing: day == current
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : null,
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(t.$3, color: SchemeTheme.of(sheetContext).primary),
              title: Text(t.$2),
              trailing: current == t.$1
                  ? Icon(
                      Icons.check,
                      color: SchemeTheme.of(sheetContext).primary,
                    )
                  : null,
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
    final scheme = SchemeTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: SchemeTheme.of(context).surface,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: SchemeTheme.of(context).border),
      ),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: SchemeTheme.of(context).primary.withValues(alpha: 0.3),
                  blurRadius: 16,
                  spreadRadius: 2,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/images/logo.png',
                width: 80,
                height: 80,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'SpendSmart',
            style: TextStyle(fontSize: AppType.title, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          FutureBuilder<PackageInfo>(
            future: _packageInfoFuture, // cached — not recreated on rebuild
            builder: (context, snapshot) => Text(
              'v${snapshot.data?.version ?? '2.1.0'}',
              style: TextStyle(color: scheme.muted, fontSize: AppType.caption),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your personal expense tracker',
            style: TextStyle(color: scheme.muted, fontSize: AppType.label),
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
    final scheme = SchemeTheme.of(context);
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
                  widget.title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              if (widget.hasChanges != null)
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
          const SizedBox(height: AppSpacing.lg),
          widget.content(context),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: scheme.ctaFill,
                foregroundColor: scheme.ctaText,
              ),
              onPressed: _saving ? null : _handleConfirm,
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
                    widget.buttonLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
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

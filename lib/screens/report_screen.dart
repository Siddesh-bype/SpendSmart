import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../models/category.dart';
import '../models/report_models.dart';
import '../providers/app_settings_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/expense_category_provider.dart';
import '../services/expense_category_resolver.dart';
import '../services/report_service.dart';
import '../utils/design.dart';
import '../utils/date_extension.dart';
import '../widgets/money_text.dart';
import '../widgets/section_header.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_list_row.dart';
import '../widgets/ui/app_pill.dart';
import '../widgets/ui/app_stat.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  late ReportPreset _preset;
  late ReportDateRange _range;
  Category? _category;
  String? _customCategoryId;
  bool _includeUncategorized = false;
  ReportSortOrder _sortOrder = ReportSortOrder.newestFirst;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsProvider);
    _preset = ReportPreset.currentFinancialPeriod;
    _range = ReportService.resolvePreset(
      _preset,
      now: DateTime.now(),
      startingDayOfMonth: settings.startingDayOfMonth,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final expenses = ref.watch(expenseProvider);
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    final configuration = ReportConfiguration(
      range: _range,
      category: _category,
      customCategoryId: _customCategoryId,
      includeUncategorized: _includeUncategorized,
      sortOrder: _sortOrder,
    );
    final report = ReportService.buildReport(
      expenses,
      configuration,
      catalog: catalog,
    );
    // Uncategorized expenses in the selected range that the current
    // configuration leaves out: only "All categories" with the
    // include-uncategorized switch off excludes them from the report.
    final excludedUncategorizedCount =
        _category == null && _customCategoryId == null && !_includeUncategorized
        ? expenses
              .where(
                (expense) =>
                    expense.isUncategorized && _range.contains(expense.date),
              )
              .length
        : 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Report Center')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          const SectionHeader(title: 'DATE RANGE'),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: ReportPreset.values
                .map(
                  (preset) => AppPill(
                    label: preset.label,
                    selected: _preset == preset,
                    onTap: () =>
                        _selectPreset(preset, settings.startingDayOfMonth),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpacing.md),
          _rangeButton(
            context,
            icon: Icons.date_range_outlined,
            label: _rangeLabel(_range),
            onTap: _chooseCustomRange,
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'FILTERS'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _selectedCategoryValue(catalog),
            decoration: const InputDecoration(
              labelText: 'Category',
              prefixIcon: Icon(Icons.category_outlined),
            ),
            items: [
              const DropdownMenuItem(
                value: 'all',
                child: Text('All categories'),
              ),
              ...Category.values.map(
                (category) => DropdownMenuItem(
                  value: 'builtIn:${category.index}',
                  child: Text(category.displayName),
                ),
              ),
              ...catalog.customCategories
                  .where((category) => !category.archived)
                  .map(
                    (category) => DropdownMenuItem(
                      value: 'custom:${category.id}',
                      child: Text(category.name),
                    ),
                  ),
            ],
            onChanged: (value) => setState(() {
              _category = null;
              _customCategoryId = null;
              if (value != null && value != 'all') {
                if (value.startsWith('custom:')) {
                  _customCategoryId = value.substring('custom:'.length);
                } else {
                  _category = Category
                      .values[int.parse(value.substring('builtIn:'.length))];
                }
              }
            }),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppListRow(
            title: 'Include uncategorized',
            subtitle: 'Include expenses awaiting a category',
            trailing: Switch.adaptive(
              value: _includeUncategorized,
              onChanged: (value) =>
                  setState(() => _includeUncategorized = value),
            ),
            // Tapping the row (including its title) toggles too, as the
            // previous SwitchListTile did.
            onTap: () =>
                setState(() => _includeUncategorized = !_includeUncategorized),
            padding: const EdgeInsets.symmetric(
              horizontal: 0,
              vertical: AppSpacing.xs,
            ),
          ),
          if (excludedUncategorizedCount > 0) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                '$excludedUncategorizedCount uncategorized not included',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<ReportSortOrder>(
            isExpanded: true,
            initialValue: _sortOrder,
            decoration: const InputDecoration(
              labelText: 'Sort order',
              prefixIcon: Icon(Icons.sort),
            ),
            items: ReportSortOrder.values
                .map(
                  (order) =>
                      DropdownMenuItem(value: order, child: Text(order.label)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _sortOrder = value);
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          _previewCard(report, settings.currency),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Share PDF',
                  icon: Icons.picture_as_pdf_outlined,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: report.expenses.isEmpty || _isExporting
                      ? null
                      : () => _sharePdf(report, settings.currency),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppButton(
                  label: 'Share CSV',
                  icon: Icons.table_chart_outlined,
                  expand: true,
                  onPressed: report.expenses.isEmpty || _isExporting
                      ? null
                      : () => _shareCsv(report),
                ),
              ),
            ],
          ),
          if (report.expenses.isEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'No expenses match these settings. Adjust the range or filters to export a report.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _rangeButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) => AppButton(
    label: label,
    icon: icon,
    variant: AppButtonVariant.secondary,
    expand: true,
    onPressed: onTap,
  );

  Widget _previewCard(ReportData report, String currency) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppCardHeader(title: 'REPORT PREVIEW'),
          Builder(
            builder: (context) => Text(
              _rangeLabel(report.configuration.range),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppStatStrip(
            stats: [
              AppStat(
                label: 'Transactions',
                value: '${report.expenses.length}',
              ),
              AppStat(
                label: 'Total',
                value: formatMoney(
                  report.total,
                  currency: currency,
                  decimals: true,
                ),
              ),
              AppStat(
                label: 'Days',
                value: '${report.configuration.range.dayCount}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _selectPreset(ReportPreset preset, int startingDay) {
    if (preset == ReportPreset.custom) {
      _chooseCustomRange();
      return;
    }
    setState(() {
      _preset = preset;
      _range = ReportService.resolvePreset(
        preset,
        now: DateTime.now(),
        startingDayOfMonth: startingDay,
      );
    });
  }

  Future<void> _chooseCustomRange() async {
    final start = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _range.start,
      helpText: 'Select start date',
    );
    if (start == null || !mounted) return;
    final initialEnd = _range.endInclusive.isBefore(start)
        ? start
        : _range.endInclusive;
    final end = await showDatePicker(
      context: context,
      firstDate: start,
      lastDate: DateTime(2100),
      initialDate: initialEnd,
      helpText: 'Select end date',
    );
    if (end == null || !mounted) return;
    setState(() {
      _preset = ReportPreset.custom;
      _range = ReportDateRange(start: start, endInclusive: end);
    });
  }

  Future<void> _sharePdf(ReportData report, String currency) async {
    await _share(
      create: () => ReportService.exportPdf(report, currency: currency),
      subject: 'SpendSmart PDF Expense Report',
      message:
          'SpendSmart expense report for ${_rangeLabel(report.configuration.range)}',
    );
  }

  Future<void> _shareCsv(ReportData report) async {
    await _share(
      create: () => ReportService.exportCsv(report),
      subject: 'SpendSmart CSV Expense Report',
      message:
          'SpendSmart expense report for ${_rangeLabel(report.configuration.range)}',
    );
  }

  Future<void> _share({
    required Future<String> Function() create,
    required String subject,
    required String message,
  }) async {
    setState(() => _isExporting = true);
    try {
      HapticFeedback.lightImpact();
      final path = await create();
      if (!mounted) return;
      final renderObject = context.findRenderObject();
      final shareOrigin = renderObject is RenderBox
          ? renderObject.localToGlobal(Offset.zero) & renderObject.size
          : null;
      await Share.shareXFiles(
        [XFile(path)],
        subject: subject,
        text: message,
        sharePositionOrigin: shareOrigin,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not create the report. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _rangeLabel(ReportDateRange range) =>
      '${displayDateFormat.format(range.start)} – '
      '${displayDateFormat.format(range.endInclusive)}';

  String _selectedCategoryValue(ExpenseCategoryCatalog catalog) {
    if (_customCategoryId != null &&
        catalog.customById(_customCategoryId!)?.archived == false) {
      return 'custom:$_customCategoryId';
    }
    return _category == null ? 'all' : 'builtIn:${_category!.index}';
  }
}

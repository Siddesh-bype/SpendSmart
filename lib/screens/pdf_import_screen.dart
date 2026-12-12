import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../services/pdf_import_service.dart';
import '../services/expense_category_resolver.dart';
import '../providers/expense_provider.dart';
import '../providers/expense_category_provider.dart';
import '../providers/app_settings_provider.dart';
import '../providers/service_provider.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../utils/date_extension.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_list_row.dart';
import '../widgets/ui/app_sheet.dart';

/// Supplies the file a pick produced, or null when the user cancelled.
/// Production uses the platform picker; tests inject a fake so the review
/// flow can be driven without a platform channel.
typedef PdfImportFilePicker = Future<FilePickerResult?> Function();

/// Returns a copy of [expense] categorised as the user picked in the review
/// list. A built-in pick clears any custom category id; a custom pick keeps
/// the [Category.other] fallback with its id stored (the same shape the rest
/// of the app writes). Either way the row is no longer uncategorized,
/// because the user has now chosen its category.
Expense expenseWithPickedCategory(
  Expense expense,
  ResolvedExpenseCategory picked,
) {
  return expense.copyWith(
    category: picked.builtInCategory ?? Category.other,
    customCategoryId: picked.customCategoryId,
    clearCustomCategory: picked.customCategoryId == null,
    isUncategorized: false,
  );
}

class PdfImportScreen extends ConsumerStatefulWidget {
  /// [initialParsed] and [initialUnreadableCount] seed the review list and
  /// [filePicker] replaces the platform picker. Production navigation omits
  /// all three; the seams let widget tests drive the review without a
  /// platform file picker.
  const PdfImportScreen({
    super.key,
    this.initialParsed = const [],
    this.initialUnreadableCount = 0,
    this.filePicker,
  });

  final List<Expense> initialParsed;
  final int initialUnreadableCount;
  final PdfImportFilePicker? filePicker;

  @override
  ConsumerState<PdfImportScreen> createState() => _PdfImportScreenState();
}

class _PdfImportScreenState extends ConsumerState<PdfImportScreen> {
  bool _loading = false;
  bool _importing = false;
  bool _picking = false;
  List<Expense> _parsed = [];
  Set<String> _selected = {};
  int _unreadableCount = 0;
  String? _fileName;
  String? _error;

  @override
  void initState() {
    super.initState();
    _parsed = List.of(widget.initialParsed);
    _selected = _parsed.map((e) => e.id).toSet();
    _unreadableCount = widget.initialUnreadableCount;
  }

  /// Reports a failed pick or parse. With a review on screen the failure is
  /// a snackbar and the review stays; with nothing parsed yet it is the
  /// empty state's inline error, as before.
  void _showPickError(String message) {
    if (!mounted) return;
    if (_parsed.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } else {
      setState(() => _error = message);
    }
  }

  Future<void> _pickAndParse() async {
    if (_picking) return;
    _picking = true;
    // Captured before the picker await — ref is unsafe once this State is gone.
    final memoryLookup = ref
        .read(storageServiceProvider)
        .lookupMerchantCategory;

    try {
      // The picker runs first, before any state is cleared: cancelling it
      // must leave the current review (rows and selection) untouched.
      final pickFiles = widget.filePicker;
      final result = pickFiles != null
          ? await pickFiles()
          : await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['pdf'],
              allowMultiple: false,
            );

      if (result == null || result.files.isEmpty) {
        return; // Cancelled: keep the existing review exactly as it was.
      }

      final picked = result.files.single;
      final path = picked.path;
      if (path == null || path.isEmpty) {
        _showPickError('Could not read the selected PDF.');
        return;
      }
      if (picked.size > PdfImportService.maxPdfBytes) {
        _showPickError('PDF is too large. Choose a file under 10 MB.');
        return;
      }

      // A file was picked. The parsed rows and selection are replaced only
      // after the new parse succeeds, so a failure below leaves the review
      // the user already had intact.
      if (mounted) setState(() => _loading = true);

      final PdfParseResult parsedResult;
      try {
        parsedResult = await PdfImportService.parseBankStatementWithReport(
          File(path),
          memoryLookup: memoryLookup,
        );
      } catch (_) {
        if (!mounted) return;
        setState(() => _loading = false);
        _showPickError(
          'Failed to read this PDF. Try a text-based bank statement.',
        );
        return;
      }

      if (!mounted) return;
      setState(() {
        _fileName = picked.name;
        _parsed = parsedResult.expenses;
        _unreadableCount = parsedResult.unreadableCount;
        _selected = parsedResult.expenses.map((e) => e.id).toSet();
        _loading = false;
        _error = parsedResult.expenses.isEmpty
            ? 'No transactions found in this PDF. Make sure it\'s a bank statement with debit transactions.'
            : null;
      });
    } catch (_) {
      // The picker itself failed (or an injected picker threw).
      if (!mounted) return;
      setState(() => _loading = false);
      _showPickError(
        'Failed to read this PDF. Try a text-based bank statement.',
      );
    } finally {
      _picking = false;
    }
  }

  Future<void> _showCategoryPicker(Expense expense) async {
    final catalog = ref.read(expenseCategoryCatalogProvider);
    final currentKey = catalog.keyOf(expense);
    final picked = await showModalBottomSheet<ResolvedExpenseCategory>(
      context: context,
      builder: (sheetContext) {
        final sheetScheme = SchemeTheme.of(sheetContext);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSheetHeader(
                title: 'Choose category',
                showGrabber: true,
                onClose: () => Navigator.pop(sheetContext),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final category in catalog.selectableCategories)
                      AppListRow(
                        title: category.label,
                        leading: AppIconTile(
                          icon: category.icon,
                          color: category.themeColor(sheetScheme),
                        ),
                        // A null trailing would fall back to the automatic
                        // chevron.
                        trailing: category.key == currentKey
                            ? Icon(Icons.check, color: sheetScheme.primary)
                            : const SizedBox.shrink(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                        onTap: () => Navigator.pop(sheetContext, category),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      final index = _parsed.indexWhere((e) => e.id == expense.id);
      if (index < 0) return;
      _parsed[index] = expenseWithPickedCategory(_parsed[index], picked);
    });
  }

  Future<void> _importSelected() async {
    if (_importing) return;
    setState(() => _importing = true);
    final toImport = _parsed.where((e) => _selected.contains(e.id)).toList();
    int inserted;
    try {
      inserted = await ref
          .read(expenseProvider.notifier)
          .importExpenses(toImport);
    } catch (_) {
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not import the selected transactions.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    final duplicates = toImport.length - inserted;
    setState(() {
      _importing = false;
      _parsed = [];
      _selected = {};
      _unreadableCount = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported $inserted transaction${inserted == 1 ? '' : 's'}. '
          '$duplicates duplicate${duplicates == 1 ? '' : 's'} skipped.',
        ),
        backgroundColor: SchemeTheme.of(context).success,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Bank Statement'),
        actions: [
          if (_parsed.isNotEmpty)
            AppButton(
              label: _selected.length == _parsed.length
                  ? 'Deselect All'
                  : 'Select All',
              variant: AppButtonVariant.ghost,
              onPressed: () => setState(() {
                if (_selected.length == _parsed.length) {
                  _selected.clear();
                } else {
                  _selected = _parsed.map((e) => e.id).toSet();
                }
              }),
            ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: scheme.primary),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Reading PDF...',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: scheme.muted),
                  ),
                ],
              ),
            )
          : _importing
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: scheme.primary),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Importing transactions...',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: scheme.muted),
                  ),
                ],
              ),
            )
          : _parsed.isEmpty
          ? _buildEmptyState(scheme)
          : _buildTransactionList(scheme),
      bottomNavigationBar: _parsed.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: AppButton(
                  label:
                      'Import ${_selected.length} Transaction${_selected.length != 1 ? 's' : ''}',
                  expand: true,
                  loading: _importing,
                  onPressed: (_selected.isEmpty || _importing)
                      ? null
                      : _importSelected,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildEmptyState(SchemeTheme scheme) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.upload_file_rounded,
          iconColor: scheme.primary.withValues(alpha: 0.5),
          title: 'Import Bank Statement',
          subtitle:
              'Pick your bank\'s PDF statement to auto-import debit transactions.\n\nSupported banks: HDFC, SBI, ICICI, Axis, Kotak, Yes Bank',
          action: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  borderColor: scheme.error,
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: scheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _error!,
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: scheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
              AppButton(
                label: 'Select PDF File',
                icon: Icons.upload_file,
                onPressed: _pickAndParse,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'PDF must be text-based (not scanned image)',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionList(SchemeTheme scheme) {
    final byMonth = <String, List<Expense>>{};
    final currency = ref.read(appSettingsProvider).currency;
    final catalog = ref.watch(expenseCategoryCatalogProvider);
    for (final e in _parsed) {
      final key = DateFormat('MMMM yyyy').format(e.date);
      byMonth.putIfAbsent(key, () => []).add(e);
    }

    return Column(
      children: [
        // Summary banner (solid surface + 1px border)
        AppCard(
          margin: const EdgeInsets.all(AppSpacing.lg),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf, color: scheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fileName ?? 'Statement',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      'Found ${_parsed.length} debit transactions - ${_selected.length} selected',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    if (_unreadableCount > 0)
                      Text(
                        '$_unreadableCount line${_unreadableCount == 1 ? '' : 's'} could not be read.',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: scheme.warning),
                      ),
                  ],
                ),
              ),
              AppButton(
                label: 'Change',
                variant: AppButtonVariant.ghost,
                onPressed: _pickAndParse,
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView.builder(
            itemCount: byMonth.length,
            itemBuilder: (_, i) {
              final month = byMonth.keys.elementAt(i);
              final txns = byMonth[month]!;
              final monthTotal = txns.fold(0.0, (a, b) => a + b.amount);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: month,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.xs,
                    ),
                    action: Text(
                      '$currency${NumberFormat('#,##0').format(monthTotal)}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ...txns.map((e) {
                    final resolved = catalog.resolve(e);
                    final catColor = resolved.themeColor(scheme);
                    return CheckboxListTile(
                      value: _selected.contains(e.id),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _selected.add(e.id);
                        } else {
                          _selected.remove(e.id);
                        }
                      }),
                      activeColor: scheme.primary,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      title: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              resolved.icon,
                              size: 16,
                              color: catColor,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              e.title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(left: 42),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                displayDateFormat.format(e.date),
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Semantics(
                                  button: true,
                                  label: 'Change category for ${e.title}',
                                  child: InkWell(
                                    borderRadius: AppRadius.smAll,
                                    onTap: () => _showCategoryPicker(e),
                                    child: AppTapTarget(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: catColor.withValues(
                                            alpha: 0.1,
                                          ),
                                          borderRadius: AppRadius.smAll,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              resolved.label,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(color: catColor),
                                            ),
                                            Icon(
                                              Icons.arrow_drop_down,
                                              size: 16,
                                              color: catColor,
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
                      ),
                      secondary: Text(
                        '$currency${NumberFormat('#,##0.##').format(e.amount)}',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: scheme.error,
                        ),
                      ),
                    );
                  }),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

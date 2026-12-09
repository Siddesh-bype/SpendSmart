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
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Choose category',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final category in catalog.selectableCategories)
                    ListTile(
                      leading: Icon(
                        category.icon,
                        color: category.themeColor(
                          SchemeTheme.of(sheetContext),
                        ),
                      ),
                      title: Text(category.label),
                      trailing: category.key == currentKey
                          ? Icon(
                              Icons.check,
                              color: SchemeTheme.of(sheetContext).primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(sheetContext, category),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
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
        title: const Text(
          'Import Bank Statement',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_parsed.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                if (_selected.length == _parsed.length) {
                  _selected.clear();
                } else {
                  _selected = _parsed.map((e) => e.id).toSet();
                }
              }),
              child: Text(
                _selected.length == _parsed.length
                    ? 'Deselect All'
                    : 'Select All',
                style: TextStyle(color: scheme.primary),
              ),
            ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: scheme.primary),
                  const SizedBox(height: 16),
                  Text('Reading PDF...', style: TextStyle(color: scheme.muted)),
                ],
              ),
            )
          : _importing
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: scheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Importing transactions...',
                    style: TextStyle(color: scheme.muted),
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
                padding: const EdgeInsets.all(16),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: scheme.ctaFill,
                    foregroundColor: scheme.ctaText,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.mdAll,
                    ),
                  ),
                  onPressed: (_selected.isEmpty || _importing)
                      ? null
                      : _importSelected,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_importing) ...[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Flexible(
                        child: Text(
                          'Import ${_selected.length} Transaction${_selected.length != 1 ? 's' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppType.headline,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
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
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: scheme.error),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: scheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: scheme.error,
                            fontSize: AppType.label,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.ctaFill,
                  foregroundColor: scheme.ctaText,
                  minimumSize: const Size(200, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                ),
                icon: Icon(Icons.upload_file, color: scheme.ctaText),
                label: Text(
                  'Select PDF File',
                  style: TextStyle(
                    fontSize: AppType.headline,
                    color: scheme.ctaText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: _pickAndParse,
              ),
              const SizedBox(height: 16),
              Text(
                'PDF must be text-based (not scanned image)',
                style: TextStyle(
                  color: scheme.muted,
                  fontSize: AppType.caption,
                ),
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
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: AppRadius.mdAll,
            border: Border.all(color: scheme.border),
          ),
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fileName ?? 'Statement',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: scheme.ink,
                      ),
                    ),
                    Text(
                      'Found ${_parsed.length} debit transactions - ${_selected.length} selected',
                      style: TextStyle(
                        color: scheme.muted,
                        fontSize: AppType.caption,
                      ),
                    ),
                    if (_unreadableCount > 0)
                      Text(
                        '$_unreadableCount line${_unreadableCount == 1 ? '' : 's'} could not be read.',
                        style: TextStyle(
                          color: scheme.warning,
                          fontSize: AppType.caption,
                        ),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _pickAndParse,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.primary,
                  minimumSize: const Size(64, 44),
                ),
                child: const Text('Change'),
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          month,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: scheme.muted,
                            fontSize: AppType.label,
                          ),
                        ),
                        Text(
                          '$currency${NumberFormat('#,##0').format(monthTotal)}',
                          style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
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
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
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
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              e.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: AppType.body,
                                color: scheme.ink,
                              ),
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
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: scheme.muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Semantics(
                                  button: true,
                                  label: 'Change category for ${e.title}',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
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
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              resolved.label,
                                              style: TextStyle(
                                                fontSize: AppType.micro,
                                                color: catColor,
                                              ),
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
                        style: TextStyle(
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

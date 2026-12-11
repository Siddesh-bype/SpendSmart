import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../utils/validation.dart';
import 'category_classifier.dart';

/// Isolate entry points: must stay top-level and take sendable args only.
/// The CSV tokenizer auto-detects the delimiter (`CsvDecoder` with a null
/// [fieldDelimiter] probes comma/semicolon/tab), which covers the TSV and
/// European-CSV exports some banks produce.
List<List<Object?>> _decodeCsv(String text) => const CsvDecoder(
  skipEmptyLines: true,
).convert(text).map((r) => r.cast<Object?>()).toList();

/// Decodes an xlsx workbook in the background and returns every sheet's rows
/// as plain values (String / num / DateTime / null), keeping only the sheet
/// that actually looks like a transaction table.
List<List<Object?>> _decodeXlsx(Uint8List bytes) {
  final workbook = Excel.decodeBytes(bytes);
  List<List<Object?>>? firstRows;
  for (final sheet in workbook.tables.values) {
    final rows = sheet.rows.map((r) => r.map(_xlsxCellValue).toList()).toList();
    firstRows ??= rows;
    if (TabularImportService._findHeader(rows) != null) return rows;
  }
  return firstRows ?? const [];
}

Object? _xlsxCellValue(Data? cell) {
  final value = cell?.value;
  return switch (value) {
    null => null,
    // The package's own TextSpan renders its plain text via toString().
    TextCellValue(:final value) => value.toString(),
    IntCellValue(:final value) => value,
    DoubleCellValue(:final value) => value,
    BoolCellValue(:final value) => value,
    DateCellValue() => value.asDateTimeLocal(),
    DateTimeCellValue() => value.asDateTimeLocal(),
    // Formula cells carry no readable value here (the package exposes the
    // formula text, not the cached result), and time cells are not dates.
    _ => null,
  };
}

class TabularImportResult {
  final List<Expense> imported;
  final int skipped;
  final List<String> errors;

  const TabularImportResult({
    required this.imported,
    required this.skipped,
    required this.errors,
  });
}

/// Column positions in a transaction table; -1 means the column is absent.
/// [amountIsDebit] marks split debit/credit layouts, where an empty amount
/// cell means "this row is a credit" rather than a malformed debit.
typedef _Columns = ({
  int date,
  int title,
  int amount,
  bool amountIsDebit,
  int id,
  int category,
  int source,
  int manual,
  int note,
});

/// Imports bank-statement-style tables: CSV/TSV text and XLSX workbooks.
///
/// The row parser is shared, so a file only needs a date, a description and
/// a debit/withdrawal amount column under any of the usual bank spellings
/// (HDFC "Withdrawal Amt.", ICICI "Transaction Remarks", SBI "Debit", …).
/// A header row is searched for in the first rows of the sheet, so exports
/// with a preamble (account name, statement period, …) still import.
///
/// Category resolution per row, first hit wins:
/// 1. an explicit `category` column holding an exact category name — the
///    user typed it, so it beats every guess;
/// 2. [MerchantCategoryLookup], the categories the user has taught the app;
/// 3. the keyword rules, run over the category column when it holds free
///    text ("Groceries"), then over the title;
/// 4. `Category.other`, flagged `isUncategorized` for the pending queue.
class TabularImportService {
  static const _maxBytes = 5 * 1024 * 1024;

  /// How far into a sheet to look for the column header row. Bank exports
  /// prepend a few statement-meta rows before the table starts.
  static const _headerScanLimit = 25;

  static final _dateFormats = [
    DateFormat('yyyy-MM-dd HH:mm:ss'),
    DateFormat('yyyy-MM-dd'),
    DateFormat('dd/MM/yyyy HH:mm:ss'),
    DateFormat('dd/MM/yyyy HH:mm'),
    DateFormat('dd/MM/yyyy'),
    DateFormat('dd/MM/yy'),
    DateFormat('MM/dd/yyyy'),
    DateFormat('MM/dd/yy'),
    DateFormat('dd-MM-yyyy'),
    DateFormat('dd-MM-yy'),
    DateFormat('MM-dd-yyyy'),
    DateFormat('yyyy/MM/dd'),
    DateFormat('dd.MM.yyyy'),
    DateFormat('dd.MM.yy'),
    DateFormat('dd-MMM-yyyy'),
    DateFormat('d-MMM-yyyy'),
    DateFormat('dd-MMM-yy'),
    DateFormat('d-MMM-yy'),
    DateFormat('dd MMM yyyy'),
    DateFormat('d MMM yyyy'),
    DateFormat('dd MMM yy'),
    DateFormat('d MMM yy'),
    DateFormat('MMM dd, yyyy'),
    DateFormat('MMMM dd, yyyy'),
    DateFormat('yyyyMMdd'),
  ];

  /// [memoryLookup] is consulted before the keyword rules; see the class doc.
  static Future<TabularImportResult?> pickAndParse({
    MerchantCategoryLookup? memoryLookup,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'tsv', 'txt', 'xlsx', 'xls'],
      withData: false,
    );

    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    final name = file.name.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';

    // The legacy binary .xls format cannot be read by a pure-Dart parser.
    if (ext == 'xls') {
      return const TabularImportResult(
        imported: [],
        skipped: 0,
        errors: [
          'This is an old Excel (.xls) file. '
              'Save it as .xlsx or .csv, then import it again.',
        ],
      );
    }

    if (file.size > _maxBytes) {
      return const TabularImportResult(
        imported: [],
        skipped: 0,
        errors: ['File is too large. Choose a file under 5 MB.'],
      );
    }

    Uint8List? bytes;
    try {
      bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
    } on FileSystemException {
      bytes = null;
    }
    if (bytes == null) {
      return const TabularImportResult(
        imported: [],
        skipped: 0,
        errors: ['Could not read the selected file.'],
      );
    }

    final isXlsx = ext == 'xlsx';
    final List<List<Object?>> rows;
    try {
      rows = isXlsx
          ? await compute(_decodeXlsx, bytes)
          : await compute(_decodeCsv, _decodeText(bytes));
    } catch (_) {
      return TabularImportResult(
        imported: const [],
        skipped: 0,
        errors: [
          isXlsx
              ? 'This file is not a valid Excel workbook.'
              : 'File is not valid CSV.',
        ],
      );
    }
    return _parseRows(
      rows,
      memoryLookup: memoryLookup,
      source: isXlsx ? 'xlsx' : 'csv',
    );
  }

  /// Parses [csvString] into expenses. Text-only entry point (tests and
  /// round-tripping a SpendSmart export).
  static TabularImportResult parse(
    String csvString, {
    MerchantCategoryLookup? memoryLookup,
  }) {
    final List<List<Object?>> rows;
    try {
      rows = _decodeCsv(csvString);
    } catch (_) {
      return const TabularImportResult(
        imported: [],
        skipped: 0,
        errors: ['File is not valid CSV.'],
      );
    }
    return _parseRows(rows, memoryLookup: memoryLookup, source: 'csv');
  }

  /// Parses raw file [bytes] according to [extension] (`csv`/`tsv`/`txt` for
  /// text, `xlsx` for a workbook). Synchronous decode; `pickAndParse` runs
  /// the same work in an isolate.
  static TabularImportResult parseBytes(
    List<int> bytes, {
    String extension = 'csv',
    MerchantCategoryLookup? memoryLookup,
  }) {
    final isXlsx = extension.toLowerCase() == 'xlsx';
    final List<List<Object?>> rows;
    try {
      rows = isXlsx
          ? _decodeXlsx(Uint8List.fromList(bytes))
          : _decodeCsv(_decodeText(Uint8List.fromList(bytes)));
    } catch (_) {
      return TabularImportResult(
        imported: const [],
        skipped: 0,
        errors: [
          isXlsx
              ? 'This file is not a valid Excel workbook.'
              : 'File is not valid CSV.',
        ],
      );
    }
    return _parseRows(
      rows,
      memoryLookup: memoryLookup,
      source: isXlsx ? 'xlsx' : 'csv',
    );
  }

  /// Decodes text file bytes, tolerating the encodings bank and spreadsheet
  /// exports actually use: UTF-8 (with or without BOM), UTF-16LE, and the
  /// Windows-1252/ANSI encoding Excel writes for "CSV (Comma delimited)".
  static String _decodeText(Uint8List bytes) {
    var b = bytes;
    if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) {
      b = b.sublist(3);
    } else if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
      return _decodeUtf16Le(b.sublist(2));
    }
    try {
      return _stripBom(utf8.decode(b));
    } on FormatException {
      // Not valid UTF-8: fall back to a byte-per-char decode rather than
      // rejecting the file outright. Accented characters in titles may be
      // mojibake, but amounts and dates — the load-bearing fields — survive.
      return _stripBom(latin1.decode(b));
    }
  }

  /// Minimal UTF-16LE decode (surrogate pairs included). Only used when a
  /// file carries the FF FE BOM; `dart:convert` has no utf16 codec here.
  static String _decodeUtf16Le(Uint8List b) {
    final buffer = StringBuffer();
    for (var i = 0; i + 1 < b.length; i += 2) {
      final unit = b[i] | (b[i + 1] << 8);
      if (unit >= 0xD800 && unit <= 0xDBFF && i + 3 < b.length) {
        final low = b[i + 2] | (b[i + 3] << 8);
        if (low >= 0xDC00 && low <= 0xDFFF) {
          buffer.write(
            String.fromCharCode(
              0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00),
            ),
          );
          i += 2;
          continue;
        }
      }
      buffer.writeCharCode(unit);
    }
    return _stripBom(buffer.toString());
  }

  static String _stripBom(String text) =>
      text.startsWith('\uFEFF') ? text.substring(1) : text;

  // --- Row parsing -------------------------------------------------------

  static TabularImportResult _parseRows(
    List<List<Object?>> rows, {
    MerchantCategoryLookup? memoryLookup,
    required String source,
  }) {
    final header = _findHeader(rows);
    if (header == null) {
      if (rows.isEmpty || rows.every((r) => _isBlankRow(r))) {
        return const TabularImportResult(
          imported: [],
          skipped: 0,
          errors: ['The file has no data rows.'],
        );
      }
      final first = rows.firstWhere((r) => !_isBlankRow(r));
      final found = first
          .map(_normalizeHeader)
          .where((h) => h.isNotEmpty)
          .join(', ');
      return TabularImportResult(
        imported: const [],
        skipped: 0,
        errors: [
          'Missing required columns. Need a Date, a description and a '
              'Debit/Withdrawal/Amount column.${found.isEmpty ? '' : ' Found: $found.'}',
        ],
      );
    }

    final (headerRow: headerIdx, cols: cols) = header;
    final imported = <Expense>[];
    final errors = <String>[];
    var skipped = 0;

    for (var i = headerIdx + 1; i < rows.length; i++) {
      final row = rows[i];
      if (_isBlankRow(row)) continue;

      try {
        final amountCell = _cell(row, cols.amount);
        // Credit row in a split debit/credit layout: the debit cell is
        // legitimately empty, so skip it without counting it as an error.
        if (cols.amountIsDebit && _text(amountCell).isEmpty) continue;
        final amount = _parseAmount(amountCell);
        if (amount == null) {
          skipped++;
          errors.add('Row ${i + 1}: invalid amount');
          continue;
        }

        final title = _unescapeCell(_text(_cell(row, cols.title)));
        if (title.isEmpty) {
          skipped++;
          errors.add('Row ${i + 1}: empty title');
          continue;
        }

        final date = _parseDate(_cell(row, cols.date));
        if (date == null) {
          skipped++;
          errors.add('Row ${i + 1}: unrecognised date');
          continue;
        }

        final rawCategory = _text(_cell(row, cols.category));
        final (category, isUncategorized) = _resolveCategory(
          rawCategory: rawCategory,
          title: title,
          memoryLookup: memoryLookup,
        );

        final idText = _text(_cell(row, cols.id));
        final rowSource = _text(_cell(row, cols.source));
        final isManual = cols.manual >= 0
            ? _text(_cell(row, cols.manual)).toLowerCase() == 'true'
            : true;
        final note = _unescapeCell(_text(_cell(row, cols.note)));

        imported.add(
          Expense(
            id: idText.isNotEmpty ? idText : const Uuid().v4(),
            title: title,
            amount: amount,
            category: category,
            date: date,
            note: note,
            isManual: isManual,
            isUncategorized: isUncategorized,
            source: rowSource.isEmpty ? source : rowSource,
          ),
        );
      } catch (_) {
        skipped++;
        errors.add('Row ${i + 1}: could not be imported');
      }
    }

    return TabularImportResult(
      imported: imported,
      skipped: skipped,
      errors: errors,
    );
  }

  // --- Header matching ---------------------------------------------------

  /// Finds the first row in the scan window that has all three required
  /// columns, so statement files with a meta preamble above the table work.
  static ({int headerRow, _Columns cols})? _findHeader(
    List<List<Object?>> rows,
  ) {
    final limit = rows.length < _headerScanLimit
        ? rows.length
        : _headerScanLimit;
    for (var r = 0; r < limit; r++) {
      if (_isBlankRow(rows[r])) continue;
      final headers = rows[r].map(_normalizeHeader).toList();
      final cols = _matchColumns(headers);
      if (cols != null) return (headerRow: r, cols: cols);
    }
    return null;
  }

  static _Columns? _matchColumns(List<String> headers) {
    bool hasToken(String header, String token) =>
        header.split(' ').contains(token);
    int exact(Set<String> names) => headers.indexWhere(names.contains);
    int token(String token) => headers.indexWhere((h) => hasToken(h, token));

    // Date: exact bank aliases, then any header carrying a `date` word.
    var dateIdx = exact({
      'date',
      'txn date',
      'transaction date',
      'posting date',
      'value date',
      'val date',
      'tran date',
      'trans date',
    });
    if (dateIdx < 0) dateIdx = token('date');

    // Title: the narration/description spellings banks use.
    var titleIdx = exact({
      'title',
      'merchant',
      'description',
      'narration',
      'particulars',
      'transaction particulars',
      'transaction details',
      'transaction remarks',
      'remarks',
      'remark',
      'details',
      'payee',
    });
    if (titleIdx < 0) {
      for (final word in [
        'narration',
        'particulars',
        'remarks',
        'merchant',
        'payee',
        'description',
      ]) {
        titleIdx = token(word);
        if (titleIdx >= 0) break;
      }
    }

    // Amount: the debit/withdrawal column, never a deposit/credit/balance
    // one. HDFC writes "Withdrawal Amt.", ICICI appends "(INR )" — after
    // normalisation only the token survives, so match on tokens.
    var amountIdx = exact({
      'debit amount',
      'withdrawal amount',
      'debit',
      'withdrawal',
      'withdrawals',
      'amt',
      'amount',
      'amount inr',
      'amount rs',
    });
    bool isCreditColumn(String h) =>
        hasToken(h, 'deposit') ||
        hasToken(h, 'credit') ||
        hasToken(h, 'balance');
    if (amountIdx < 0) {
      amountIdx = headers.indexWhere(
        (h) =>
            (hasToken(h, 'withdrawal') ||
                hasToken(h, 'withdrawals') ||
                hasToken(h, 'withdraw')) &&
            !isCreditColumn(h),
      );
    }
    if (amountIdx < 0) {
      amountIdx = headers.indexWhere(
        (h) => hasToken(h, 'debit') && !isCreditColumn(h),
      );
    }

    if (dateIdx < 0 || titleIdx < 0 || amountIdx < 0) return null;

    // A plain "Amount" column is generic (an empty cell there is a broken
    // row); a Debit/Withdrawal column is one half of a debit/credit pair,
    // where an empty cell simply means the row is a credit.
    const debitNames = {
      'debit amount',
      'withdrawal amount',
      'debit',
      'withdrawal',
      'withdrawals',
    };
    final amountIsDebit =
        debitNames.contains(headers[amountIdx]) ||
        hasToken(headers[amountIdx], 'withdrawal') ||
        hasToken(headers[amountIdx], 'withdrawals') ||
        hasToken(headers[amountIdx], 'withdraw') ||
        hasToken(headers[amountIdx], 'debit');

    return (
      date: dateIdx,
      title: titleIdx,
      amount: amountIdx,
      amountIsDebit: amountIsDebit,
      id: exact({'id', 'transaction id', 'reference id', 'ref no'}),
      category: exact({'category'}),
      source: exact({'source'}),
      manual: exact({'manual', 'is manual'}),
      note: exact({'note', 'notes'}),
    );
  }

  /// Lowercases and strips everything but letters/digits/spaces, so
  /// `Withdrawal Amount (INR )`, `Withdrawal Amt.` and `Chq./Ref.No.` reduce
  /// to comparable words: `withdrawal amount inr`, `withdrawal amt`,
  /// `chq ref no`.
  static String _normalizeHeader(Object? cell) {
    var h = cell?.toString() ?? '';
    h = h.replaceAll('\uFEFF', '');
    h = h.toLowerCase();
    h = h.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
    return h.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool _isBlankRow(List<Object?> row) =>
      row.every((c) => c == null || c.toString().trim().isEmpty);

  static Object? _cell(List<Object?> row, int index) =>
      index < 0 || index >= row.length ? null : row[index];

  static String _text(Object? cell) =>
      cell == null ? '' : cell.toString().trim();

  // --- Value parsing -----------------------------------------------------

  static DateTime? _parseDate(Object? cell) {
    if (cell is DateTime) {
      return DateTime(cell.year, cell.month, cell.day);
    }
    final text = _text(cell);
    if (text.isEmpty) return null;
    // Strict formats first: they reject impossible dates (2026-02-30)
    // instead of rolling them into the next month.
    for (final format in _dateFormats) {
      try {
        return _normalizeYear(format.parseStrict(text));
      } catch (_) {}
    }
    // ISO 8601 variants no format above covers ('T' separator, offsets).
    // DateTime.tryParse silently normalizes out-of-range days, so only
    // trust it when the leading yyyy-MM-dd part is a real calendar date.
    final iso = DateTime.tryParse(text);
    if (iso != null) {
      final datePart = text.split(RegExp(r'[T ]')).first;
      try {
        DateFormat('yyyy-MM-dd').parseStrict(datePart);
        return _normalizeYear(iso);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Two-digit years parse into years like 26 AD; bank statements mean 2026.
  static DateTime _normalizeYear(DateTime date) => date.year < 100
      ? DateTime(2000 + date.year, date.month, date.day)
      : DateTime(date.year, date.month, date.day);

  static double? _parseAmount(Object? cell) {
    if (cell is num) {
      final value = cell.toDouble();
      if (value == 0 || !value.isFinite || value.abs() > maxMoneyAmount) {
        return null;
      }
      return value.abs();
    }
    var text = _text(cell);
    if (text.isEmpty) return null;
    // Strip the Dr/Cr accounting suffix and the Indian "/-" marker, both of
    // which banks append to amounts ("250.50 Dr", "250/-").
    text = text.replaceFirst(
      RegExp(r'\s*(?:dr|cr)\.?$', caseSensitive: false),
      '',
    );
    text = text.replaceFirst(RegExp(r'\s*/-$'), '');
    text = text.replaceFirst(
      RegExp(r'^(?:rs\.?|inr|₹|\$|€|£|¥)\s*', caseSensitive: false),
      '',
    );
    // Signed exports mark debits as negative (or in parentheses); they are
    // expenses all the same, so import the magnitude.
    return parseSignedAmount(text)?.abs();
  }

  /// Undoes `ExportService.sanitizeCell` so a round-trip through our own
  /// export does not accumulate apostrophes on every pass.
  static String _unescapeCell(String value) =>
      value.length > 1 &&
          value.startsWith("'") &&
          _formulaStart.hasMatch(value.substring(1))
      ? value.substring(1)
      : value;

  static final _formulaStart = RegExp(r'^[=+\-@\t\r]');

  /// See the class doc for the resolution order. Returns the category and
  /// the `isUncategorized` flag: only a step-4 fallback leaves a row for
  /// the user.
  static (Category, bool) _resolveCategory({
    required String rawCategory,
    required String title,
    required MerchantCategoryLookup? memoryLookup,
  }) {
    final explicit = CategoryClassifier.exactCategory(rawCategory);
    if (explicit != null) return (explicit, false);

    final remembered = memoryLookup?.call(title);
    if (remembered != null) return (remembered, false);

    if (rawCategory.trim().isNotEmpty) {
      final labelled = CategoryClassifier.classify(rawCategory);
      if (labelled.isConfident) return (labelled.category, false);
    }

    return resolveImportedCategory(title, memoryLookup);
  }
}

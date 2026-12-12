import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/services/export_service.dart';
import 'package:spendsmart/services/pdf_export_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

Expense _expense(
  String id,
  String title,
  double amount, {
  bool uncategorized = false,
  Category category = Category.food,
}) => Expense(
  id: id,
  title: title,
  amount: amount,
  category: category,
  date: DateTime(2026, 7, 10),
  isManual: true,
  isUncategorized: uncategorized,
  source: 'test',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_export_');
    // Both exporters write through path_provider; there is no plugin in tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await tempDir.delete(recursive: true);
  });

  test('CSV and PDF exports agree on an uncategorized expense', () async {
    final expenses = [
      _expense('coffee', 'Coffee', 100),
      _expense(
        'mystery',
        'Mystery charge',
        50,
        uncategorized: true,
        category: Category.other,
      ),
    ];

    // An explicit (empty) catalog keeps the exporters off Hive.
    final csvPath = await ExportService.exportToCSV(
      expenses,
      customCategories: const [],
    );
    final rows = const CsvDecoder().convert(
      await File(csvPath).readAsString(),
    );
    final dataRows = rows.skip(1).toList();
    expect(dataRows, hasLength(2));
    expect(
      dataRows.map((row) => row[2]),
      containsAll(['Coffee', 'Mystery charge']),
    );
    final csvTotal = dataRows.fold<double>(
      0,
      (sum, row) => sum + double.parse(row[3].toString()),
    );
    expect(csvTotal, 150);

    final pdfPath = await PdfExportService.exportToPDF(
      expenses,
      currency: 'Rs ',
      customCategories: const [],
    );
    // The mock may be bypassed when a host-platform path_provider
    // implementation is registered, so remove the files wherever they landed.
    addTearDown(() async {
      for (final path in [csvPath, pdfPath]) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    });
    final document = PdfDocument(
      inputBytes: await File(pdfPath).readAsBytes(),
    );
    final pdfText = PdfTextExtractor(document).extractText();
    document.dispose();

    expect(pdfText, contains('Mystery charge'));
    expect(pdfText, contains('Uncategorized'));
    // Same count and total as the CSV: two transactions, 150.00 overall.
    expect(pdfText, contains('150.00'));
  });
}

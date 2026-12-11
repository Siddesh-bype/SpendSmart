import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/services/export_service.dart';
import 'package:spendsmart/services/tabular_import_service.dart';

void main() {
  test('CSV parser accepts the documented Posting Date alias', () {
    final result = TabularImportService.parse('''
 Posting Date ,Description,Withdrawal Amount
2026-07-10,Coffee Shop,250.50
2026-02-30,Impossible Date,100
''');

    expect(result.errors, hasLength(1));
    expect(result.skipped, 1);
    expect(result.imported.single.date, DateTime(2026, 7, 10));
    expect(result.imported.single.title, 'Coffee Shop');
    expect(result.imported.single.amount, 250.50);
  });

  test('CSV parser accepts explicit aliases and skips malformed rows', () {
    final result = TabularImportService.parse('''
Transaction Date,Merchant,Debit Amount
2026-07-10,Coffee Shop,250.50
2026-02-30,Impossible Date,100
2026-07-10,Missing Amount
''');

    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'Coffee Shop');
    expect(result.imported.single.amount, 250.50);
    // The impossible date is an error; the row with no Debit Amount cell is
    // a credit row in a split debit/credit layout, skipped silently.
    expect(result.skipped, 1);
  });

  test('CSV parser does not accept loosely matching required headers', () {
    final result = TabularImportService.parse('''
Update,Paid By,Total
2026-07-10,Someone,100
''');

    expect(result.imported, isEmpty);
    expect(result.errors.single, contains('Missing required columns'));
  });

  test('a formula title survives an export/import round trip unchanged', () {
    const evil = '=1+1';
    final cell = ExportService.sanitizeCell(evil);
    expect(cell, "'$evil");

    final result = TabularImportService.parse(
      'Date,Title,Amount\n2026-07-10,"$cell",100\n',
    );
    expect(result.imported.single.title, evil);
  });

  test('a title that legitimately starts with an apostrophe is preserved', () {
    final result = TabularImportService.parse(
      "Date,Title,Amount\n2026-07-10,\"'Tis a shop\",100\n",
    );
    expect(result.imported.single.title, "'Tis a shop");
  });

  test('an explicit category name beats merchant memory', () {
    final result = TabularImportService.parse(
      'Date,Title,Amount,Category\n2026-07-10,Uber trip,100,Food\n',
      memoryLookup: (_) => Category.bills,
    );

    expect(result.imported.single.category, Category.food);
    expect(result.imported.single.isUncategorized, isFalse);
  });

  test('merchant memory beats the keyword rules', () {
    final result = TabularImportService.parse(
      'Date,Title,Amount\n2026-07-10,Swiggy dinner,100\n',
      memoryLookup: (_) => Category.bills,
    );

    expect(result.imported.single.category, Category.bills);
    expect(result.imported.single.isUncategorized, isFalse);
  });

  test('signed and parenthesised debit amounts import as expenses', () {
    // The regression: bank exports that mark debits negative (or in
    // accounting parentheses) were all rejected as "invalid amount".
    final result = TabularImportService.parse('''
Date,Title,Amount
2026-07-10,Coffee Shop,-250.50
2026-07-11,Groceries,(350.00)
2026-07-12,Top Up,100
''');

    expect(result.errors, isEmpty);
    expect(result.imported, hasLength(3));
    expect(result.imported[0].amount, 250.50);
    expect(result.imported[1].amount, 350.00);
    expect(result.imported[2].amount, 100);
  });

  test('HDFC statement columns import (Withdrawal Amt. as the amount)', () {
    final result = TabularImportService.parse('''
Date,Narration,Chq./Ref.No.,Value Dt,Withdrawal Amt.,Deposit Amt.,Closing Balance
10/07/2026,UPI-SWIGGY,123,10/07/2026,250.50,,10000.00
11/07/2026,SALARY CREDIT,,11/07/2026,,50000.00,60000.00
''');

    expect(result.errors, isEmpty);
    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'UPI-SWIGGY');
    expect(result.imported.single.amount, 250.50);
    expect(result.imported.single.date, DateTime(2026, 7, 10));
  });

  test('ICICI statement columns import (remarks title, INR amounts)', () {
    final result = TabularImportService.parse('''
S.No.,Value Date,Transaction Date,Cheque Number,Transaction Remarks,Withdrawal Amount (INR ),Deposit Amount (INR ),Balance (INR )
1,10/07/2026,10/07/2026,,UPI/SWIGGY,250.50,,10000.00
''');

    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'UPI/SWIGGY');
    expect(result.imported.single.amount, 250.50);
  });

  test('SBI statement columns import (Txn Date, Debit)', () {
    final result = TabularImportService.parse('''
Txn Date,Value Date,Description,Ref No./Cheque No.,Debit,Credit,Balance
10/07/2026,10/07/2026,UPI-SWIGGY,123,250.50,,10000.00
''');

    expect(result.imported, hasLength(1));
    expect(result.imported.single.amount, 250.50);
  });

  test('a preamble above the header row is skipped', () {
    final result = TabularImportService.parse('''
Account Statement
Account No: 50100234567890
Period: 01/07/2026 to 31/07/2026

Date,Description,Debit
10/07/2026,Coffee Shop,250.50
''');

    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'Coffee Shop');
  });

  test('month-name and slash-separated dates parse', () {
    for (final (input, expected) in [
      ('10-Jul-2026', DateTime(2026, 7, 10)),
      ('10 Jul 2026', DateTime(2026, 7, 10)),
      ('2026/07/10', DateTime(2026, 7, 10)),
      ('10.07.2026', DateTime(2026, 7, 10)),
    ]) {
      final result = TabularImportService.parse(
        'Date,Title,Amount\n$input,Coffee,100\n',
      );
      expect(result.imported.single.date, expected, reason: 'date "$input"');
    }
  });

  test('two-digit years are in this century, not year 26', () {
    final result = TabularImportService.parse(
      'Date,Title,Amount\n10/07/26,Coffee,100\n',
    );
    expect(result.imported.single.date, DateTime(2026, 7, 10));
  });

  test('Dr-suffixed and rupee-marked amounts parse', () {
    final result = TabularImportService.parse('''
Date,Title,Amount
2026-07-10,Coffee,250.50 Dr
2026-07-11,Tea,100/-
2026-07-12,Snacks,"Rs. 1,250.00"
''');

    expect(result.errors, isEmpty);
    expect(result.imported, hasLength(3));
    expect(result.imported[0].amount, 250.50);
    expect(result.imported[1].amount, 100);
    expect(result.imported[2].amount, 1250);
  });

  test('semicolon-delimited CSV imports', () {
    final result = TabularImportService.parse(
      'Date;Description;Debit\n10/07/2026;Coffee Shop;250.50\n',
    );

    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'Coffee Shop');
  });

  test('an invalid xlsx payload reports a workbook error', () {
    final result = TabularImportService.parseBytes([
      1,
      2,
      3,
    ], extension: 'xlsx');

    expect(result.imported, isEmpty);
    expect(result.errors.single, contains('not a valid Excel workbook'));
  });

  test('an xlsx workbook with HDFC-style columns imports', () {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.updateCell(CellIndex.indexByString('A1'), TextCellValue('Date'));
    sheet.updateCell(CellIndex.indexByString('B1'), TextCellValue('Narration'));
    sheet.updateCell(
      CellIndex.indexByString('C1'),
      TextCellValue('Withdrawal Amt.'),
    );
    sheet.updateCell(
      CellIndex.indexByString('A2'),
      DateCellValue(year: 2026, month: 7, day: 10),
    );
    sheet.updateCell(
      CellIndex.indexByString('B2'),
      TextCellValue('UPI-SWIGGY'),
    );
    sheet.updateCell(CellIndex.indexByString('C2'), DoubleCellValue(250.50));

    final bytes = excel.save()!;
    final result = TabularImportService.parseBytes(bytes, extension: 'xlsx');

    expect(result.errors, isEmpty);
    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'UPI-SWIGGY');
    expect(result.imported.single.amount, 250.50);
    expect(result.imported.single.date, DateTime(2026, 7, 10));
    expect(result.imported.single.source, 'xlsx');
  });

  test('an xlsx sheet with a preamble above the header imports', () {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    // Statement-meta rows above the table, as bank workbooks write them.
    sheet.updateCell(
      CellIndex.indexByString('A1'),
      TextCellValue('Account Statement'),
    );
    sheet.updateCell(
      CellIndex.indexByString('A2'),
      TextCellValue('Period: 01/07/2026 to 31/07/2026'),
    );
    sheet.updateCell(CellIndex.indexByString('A3'), TextCellValue('Date'));
    sheet.updateCell(
      CellIndex.indexByString('B3'),
      TextCellValue('Description'),
    );
    sheet.updateCell(CellIndex.indexByString('C3'), TextCellValue('Debit'));
    sheet.updateCell(
      CellIndex.indexByString('A4'),
      TextCellValue('10/07/2026'),
    );
    sheet.updateCell(
      CellIndex.indexByString('B4'),
      TextCellValue('Coffee Shop'),
    );
    sheet.updateCell(CellIndex.indexByString('C4'), IntCellValue(250));

    final bytes = excel.save()!;
    final result = TabularImportService.parseBytes(bytes, extension: 'xlsx');

    expect(result.imported, hasLength(1));
    expect(result.imported.single.title, 'Coffee Shop');
    expect(result.imported.single.amount, 250);
  });
}

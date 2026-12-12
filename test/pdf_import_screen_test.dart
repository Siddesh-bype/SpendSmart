import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/pdf_import_screen.dart';
import 'package:spendsmart/services/expense_category_resolver.dart';
import 'package:spendsmart/services/pdf_import_service.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

/// Storage fake: the review list only needs the custom-category list (for
/// the catalog provider) and the merchant lookup the picker captures.
class _FakeStorage extends StorageService {
  _FakeStorage(this._customCategories);

  final List<CustomCategory> _customCategories;

  @override
  List<CustomCategory> getAllCustomCategories() =>
      List.of(_customCategories);

  @override
  Category? lookupMerchantCategory(String rawMerchant) => null;
}

Expense _expense({
  Category category = Category.other,
  bool isUncategorized = true,
  String? customCategoryId,
}) => Expense(
  id: 'e1',
  title: 'Mystery Merchant',
  amount: 250,
  category: category,
  date: DateTime(2026, 7, 10),
  isManual: false,
  isUncategorized: isUncategorized,
  source: 'PDF Import',
  customCategoryId: customCategoryId,
);

final _petCare = CustomCategory(
  id: 'cc-pet',
  name: 'Pet care',
  iconCodePoint: Icons.pets_outlined.codePoint,
  colorValue: 0xFF6A4C93,
);

Future<void> _pumpScreen(
  WidgetTester tester, {
  List<Expense> initialParsed = const [],
  int initialUnreadableCount = 0,
  PdfImportFilePicker? filePicker,
  List<CustomCategory> customCategories = const [],
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(
          _FakeStorage(customCategories),
        ),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: PdfImportScreen(
          // Fresh State per pump: initial* values are read once in
          // initState, so re-pumping into the same element would keep the
          // previous screen's state.
          key: UniqueKey(),
          initialParsed: initialParsed,
          initialUnreadableCount: initialUnreadableCount,
          filePicker: filePicker,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('PdfImportService.parseText unreadable counting (2.26)', () {
    test('counts garbage and invalid lines, not blanks, headers or credits', () {
      final result = PdfImportService.parseText(
        [
          'Date Description Amount',
          '   ',
          '10/07/2026 Coffee Shop 250.00 Dr',
          '11/07/2026 Swiggy 350.00 Dr',
          '10/07/2026 Salary -50000.00 Cr',
          'not a transaction at all \$\$\$',
          '30/02/2026 Invalid Date 100.00 Dr',
          '??? garbage ???',
        ].join('\n'),
      );

      expect(result.expenses, hasLength(2));
      expect(result.unreadableCount, 3);
      expect(result.skippedLines, result.unreadableCount);
    });

    test('a fully readable statement reports zero unreadable lines', () {
      final result = PdfImportService.parseText(
        '10/07/2026 Coffee Shop 250.00 Dr',
      );

      expect(result.expenses, hasLength(1));
      expect(result.unreadableCount, 0);
    });
  });

  group('expenseWithPickedCategory (2.27)', () {
    test('a built-in pick clears the custom id and the uncategorized flag', () {
      final catalog = ExpenseCategoryCatalog.empty();
      final food = catalog.selectableCategories.firstWhere(
        (c) => c.builtInCategory == Category.food,
      );

      final updated = expenseWithPickedCategory(
        _expense(customCategoryId: 'gone'),
        food,
      );

      expect(updated.category, Category.food);
      expect(updated.customCategoryId, isNull);
      expect(updated.isUncategorized, isFalse);
    });

    test('a custom pick stores its id with the Other fallback', () {
      final catalog = ExpenseCategoryCatalog([_petCare]);
      final picked = catalog.selectableCategories.firstWhere((c) => c.isCustom);

      final updated = expenseWithPickedCategory(_expense(), picked);

      expect(updated.customCategoryId, 'cc-pet');
      expect(updated.category, Category.other);
      expect(updated.isUncategorized, isFalse);
      expect(catalog.resolve(updated).label, 'Pet care');
    });
  });

  testWidgets('banner reports unreadable lines only when some were skipped', (
    tester,
  ) async {
    await _pumpScreen(tester, initialParsed: [_expense()]);

    expect(find.textContaining('could not be read'), findsNothing);

    await _pumpScreen(
      tester,
      initialParsed: [_expense()],
      initialUnreadableCount: 3,
    );

    expect(find.textContaining('3 lines could not be read'), findsOneWidget);
  });

  testWidgets('tapping a reviewed category opens the picker and applies it', (
    tester,
  ) async {
    await _pumpScreen(tester, initialParsed: [_expense()]);

    expect(find.text('Other'), findsOneWidget);

    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();

    expect(find.text('Choose category'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    // The sheet is gone, the chip shows the pick, and the tap did not
    // toggle the row's checkbox selection.
    expect(find.text('Choose category'), findsNothing);
    expect(find.text('Food'), findsOneWidget);
    expect(find.textContaining('- 1 selected'), findsOneWidget);
  });

  testWidgets('a custom category can be picked for a reviewed row', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      initialParsed: [_expense()],
      customCategories: [_petCare],
    );

    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pet care'));
    await tester.pumpAndSettle();

    expect(find.text('Pet care'), findsOneWidget);
  });

  testWidgets('cancelling Change keeps the review and its selection', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      initialParsed: [_expense()],
      filePicker: () async => null,
    );

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();

    expect(find.text('Mystery Merchant'), findsOneWidget);
    expect(find.textContaining('- 1 selected'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('an oversize new file keeps the review and shows an error', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      initialParsed: [_expense()],
      filePicker: () async => FilePickerResult([
        PlatformFile(
          name: 'huge.pdf',
          path: 'huge.pdf',
          size: PdfImportService.maxPdfBytes + 1,
        ),
      ]),
    );

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();

    expect(find.text('Mystery Merchant'), findsOneWidget);
    expect(find.textContaining('too large'), findsOneWidget);
  });
}

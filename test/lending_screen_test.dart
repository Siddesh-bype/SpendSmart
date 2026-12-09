import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/lending.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/lending_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

Lending _lending(
  String id,
  String friend,
  double amount, {
  bool gave = true,
  bool settled = false,
  String note = '',
}) => Lending(
  id: id,
  friendName: friend,
  amount: amount,
  isIGave: gave,
  date: DateTime(2026, 1, 1),
  note: note,
  isSettled: settled,
);

void main() {
  late _FakeStorage storage;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storage = _FakeStorage([
      _lending('1', 'Asha', 100),
      _lending('2', 'Ben', 40),
      _lending('3', 'Asha', 25, settled: true),
    ]);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  IconButton exportButton(WidgetTester tester) => tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.picture_as_pdf_rounded),
  );

  testWidgets('search narrows the outstanding summary', (tester) async {
    await pumpScreen(tester);
    expect(find.text('₹140'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'asha');
    await tester.pump();

    expect(find.text('₹140'), findsNothing);
    expect(find.text('₹100'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'nobody');
    await tester.pump();

    expect(find.text('₹100'), findsNothing);
  });

  testWidgets('Settled filter does not zero the outstanding summary', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.text('Settled'));
    await tester.pumpAndSettle();

    // The status filter changes the list, not the money still outstanding.
    expect(find.text('₹140'), findsOneWidget);
  });

  testWidgets('export is disabled when the filter matches nothing', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(exportButton(tester).onPressed, isNotNull);

    await tester.enterText(find.byType(TextField).first, 'nobody');
    await tester.pump();

    expect(exportButton(tester).onPressed, isNull);
  });

  testWidgets('delete skips the dialog and Undo restores the entry', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Entry actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(MaterialBanner), findsOneWidget);
    expect(storage.lendings.any((entry) => entry.id == '1'), isFalse);

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();

    expect(storage.lendings.any((entry) => entry.id == '1'), isTrue);
    expect(find.byType(MaterialBanner), findsNothing);
  });

  testWidgets('editing a settled entry stores the picked date and keeps it '
      'settled', (tester) async {
    await pumpScreen(tester);

    // Entry '3' is the settled one; settled rows only show under the filter.
    await tester.tap(find.text('Settled'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Entry actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    // Fixture date is 2026-01-01; the sheet must open on it, not today.
    final dateButton = find.widgetWithText(OutlinedButton, '1 Jan 2026');
    expect(dateButton, findsOneWidget);
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(OutlinedButton, '20 Jan 2026'),
      findsOneWidget,
    );

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    final stored = storage.lendings.singleWhere((entry) => entry.id == '3');
    expect(stored.date, DateTime(2026, 1, 20));
    expect(stored.isSettled, isTrue);
    expect(stored.friendName, 'Asha');
    expect(stored.amount, 25);
  });

  testWidgets('a new entry stores the picked date instead of today', (
    tester,
  ) async {
    await pumpScreen(tester);
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final pickedDay = today.day <= 15 ? 20 : 10;
    final picked = DateTime(today.year, today.month, pickedDay);

    await tester.tap(find.byTooltip('Record lending'));
    await tester.pumpAndSettle();

    final dateButton = find.widgetWithText(
      OutlinedButton,
      DateFormat('d MMM yyyy').format(todayOnly),
    );
    expect(dateButton, findsOneWidget);
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('$pickedDay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Sheet fields after the search box: name, amount, note.
    await tester.enterText(find.byType(TextField).at(1), 'Carlos');
    await tester.enterText(find.byType(TextField).at(2), '75');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final stored = storage.lendings.singleWhere(
      (entry) => entry.friendName == 'Carlos',
    );
    expect(stored.date, picked);
    expect(stored.isSettled, isFalse);
  });
}

class _FakeStorage extends StorageService {
  _FakeStorage(this.lendings);

  final List<Lending> lendings;

  @override
  List<Lending> getAllLendings() => List.of(lendings);

  @override
  Future<void> saveLending(Lending lending) async {
    lendings.removeWhere((entry) => entry.id == lending.id);
    lendings.add(lending);
  }

  @override
  Future<void> deleteLending(String id) async {
    lendings.removeWhere((entry) => entry.id == id);
  }
}

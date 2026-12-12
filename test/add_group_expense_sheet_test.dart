import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/group_expense.dart';
import 'package:spendsmart/models/split_group.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/add_group_expense_sheet.dart';
import 'package:spendsmart/services/storage_service.dart';

SplitGroup _group(int participants) => SplitGroup(
  id: 'g',
  name: 'Trip',
  participants: [
    for (var i = 0; i < participants; i++)
      Participant(
        id: 'p$i',
        name: 'Person $i',
        avatarColorValue: 0xFF000000 + i,
      ),
  ],
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late _FakeStorage storage;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storage = _FakeStorage();
  });

  Future<void> pumpSheet(WidgetTester tester, SplitGroup group) async {
    // Tall enough that the save button and the toggle are hit-testable.
    tester.view.physicalSize = const Size(500, 1600);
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
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => AddGroupExpenseSheet(group: group),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  // TextFields render in build order: description, amount, one share field per
  // participant, then note.
  TextField shareField(WidgetTester tester, int index) =>
      tester.widget<TextField>(find.byType(TextField).at(2 + index));

  String shareText(WidgetTester tester, int index) =>
      shareField(tester, index).controller!.text;

  testWidgets('tapping Equal Split recalculates custom two-way shares', (
    tester,
  ) async {
    await pumpSheet(tester, _group(2));
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pump();

    await tester.tap(find.text('Custom'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(2), '100');
    await tester.enterText(find.byType(TextField).at(3), '0');
    await tester.pump();
    expect(shareText(tester, 0), '100');
    expect(shareText(tester, 1), '0');

    await tester.tap(find.text('Equal Split'));
    await tester.pump();

    expect(shareText(tester, 0), '50.00');
    expect(shareText(tester, 1), '50.00');
  });

  testWidgets('tapping Equal Split distributes a remainder across three', (
    tester,
  ) async {
    await pumpSheet(tester, _group(3));
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pump();

    await tester.tap(find.text('Custom'));
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.enterText(find.byType(TextField).at(2 + i), '10');
    }
    await tester.pump();

    await tester.tap(find.text('Equal Split'));
    await tester.pump();

    expect(shareText(tester, 0), '33.34');
    expect(shareText(tester, 1), '33.33');
    expect(shareText(tester, 2), '33.33');
  });

  testWidgets('saving in equal split mode ignores stale share amounts', (
    tester,
  ) async {
    await pumpSheet(tester, _group(2));
    await tester.enterText(find.byType(TextField).at(0), 'Dinner');
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pump();

    // Amounts an earlier custom entry could have left behind while the flag
    // says Equal Split: the save path must derive the shares, not read them.
    shareField(tester, 0).controller!.text = '100';
    shareField(tester, 1).controller!.text = '0';

    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Expense'));
    await tester.pumpAndSettle();

    final saved = storage.groupExpenses.single;
    expect(saved.totalAmount, 100);
    expect(saved.shares.map((share) => share.amount), [50.0, 50.0]);
  });

  testWidgets('a picked date is stored instead of today', (tester) async {
    await pumpSheet(tester, _group(2));
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    // A mid-month day the calendar renders once (leading/trailing days of
    // adjacent months only repeat small/large numbers at the edges).
    final pickedDay = today.day <= 15 ? 20 : 10;
    final picked = DateTime(today.year, today.month, pickedDay);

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
    expect(
      find.widgetWithText(
        OutlinedButton,
        DateFormat('d MMM yyyy').format(picked),
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).at(0), 'Dinner');
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pump();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Expense'));
    await tester.pumpAndSettle();

    expect(storage.groupExpenses.single.date, picked);
  });
}

class _FakeStorage extends StorageService {
  final List<GroupExpense> groupExpenses = [];

  @override
  List<GroupExpense> getAllGroupExpenses() => List.of(groupExpenses);

  @override
  Future<void> saveGroupExpense(GroupExpense expense) async {
    groupExpenses.removeWhere((e) => e.id == expense.id);
    groupExpenses.add(expense);
  }
}

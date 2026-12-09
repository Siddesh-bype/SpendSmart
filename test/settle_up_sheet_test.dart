import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/group_expense.dart';
import 'package:spendsmart/models/split_group.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/settle_up_sheet.dart';
import 'package:spendsmart/services/storage_service.dart';

void main() {
  testWidgets('settle sheet shows each participant net share', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final group = SplitGroup(
      id: 'g',
      name: 'Trip',
      participants: [
        Participant(id: 'a', name: 'Asha', avatarColorValue: 0xFF123456),
        Participant(id: 'b', name: 'Ben', avatarColorValue: 0xFF654321),
      ],
      createdAt: DateTime(2026, 1, 1),
    );
    final expense = GroupExpense(
      id: 'e',
      groupId: 'g',
      description: 'Dinner',
      totalAmount: 100,
      paidBy: 'a',
      shares: [
        ParticipantShare(participantId: 'a', amount: 40),
        ParticipantShare(participantId: 'b', amount: 60),
      ],
      date: DateTime(2026, 1, 1),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SettleUpSheet(expense: expense, group: group),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Payer is out 100 but credited their own 40 back; Ben is out his 60.
    expect(find.text('gets back ₹60'), findsOneWidget);
    expect(find.text('owes Asha ₹60'), findsOneWidget);
    expect(find.text('₹100'), findsOneWidget);
  });

  testWidgets('unsettling flips the flag through the provider and closes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final group = SplitGroup(
      id: 'g',
      name: 'Trip',
      participants: [
        Participant(id: 'a', name: 'Asha', avatarColorValue: 0xFF123456),
        Participant(id: 'b', name: 'Ben', avatarColorValue: 0xFF654321),
      ],
      createdAt: DateTime(2026, 1, 1),
    );
    final settled = GroupExpense(
      id: 'e',
      groupId: 'g',
      description: 'Dinner',
      totalAmount: 100,
      paidBy: 'a',
      shares: [
        ParticipantShare(participantId: 'a', amount: 40),
        ParticipantShare(participantId: 'b', amount: 60),
      ],
      date: DateTime(2026, 1, 1),
      isSettled: true,
    );
    final storage = _SettleStorage([settled]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) =>
                        SettleUpSheet(expense: settled, group: group),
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

    await tester.tap(find.text('Unsettle'));
    await tester.pumpAndSettle();

    // Un-settling is a flag flip: no amounts change and the sheet closes.
    expect(storage.groupExpenses.single.isSettled, isFalse);
    expect(storage.groupExpenses.single.totalAmount, 100);
    expect(find.text('Unsettle'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

class _SettleStorage extends StorageService {
  _SettleStorage(this.groupExpenses);

  final List<GroupExpense> groupExpenses;

  @override
  List<GroupExpense> getAllGroupExpenses() => List.of(groupExpenses);

  @override
  Future<void> saveGroupExpense(GroupExpense expense) async {
    final index = groupExpenses.indexWhere((e) => e.id == expense.id);
    if (index == -1) {
      groupExpenses.add(expense);
    } else {
      groupExpenses[index] = expense;
    }
  }
}

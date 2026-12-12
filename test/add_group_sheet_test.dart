import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/models/group_expense.dart';
import 'package:spendsmart/models/split_group.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/add_group_sheet.dart';
import 'package:spendsmart/services/storage_service.dart';

SplitGroup _trip() => SplitGroup(
  id: 'trip',
  name: 'Trip',
  participants: [
    Participant(id: 'a', name: 'Asha', avatarColorValue: 0xFF123B5D),
    Participant(id: 'b', name: 'Ben', avatarColorValue: 0xFF0F766E),
    Participant(id: 'c', name: 'Cara', avatarColorValue: 0xFF9AB8EE),
  ],
  createdAt: DateTime(2026, 1, 1),
);

GroupExpense _hotel() => GroupExpense(
  id: 'expense',
  groupId: 'trip',
  description: 'Hotel',
  totalAmount: 100,
  paidBy: 'a',
  shares: [
    ParticipantShare(participantId: 'a', amount: 50),
    ParticipantShare(participantId: 'b', amount: 50),
  ],
  date: DateTime(2026, 1, 1),
);

void main() {
  late _FakeStorage storage;

  setUp(() {
    storage = _FakeStorage(groups: [_trip()]);
  });

  Future<void> pumpSheet(WidgetTester tester, {SplitGroup? group}) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => AddGroupSheet(existingGroup: group),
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

  testWidgets('removing a member who has an expense is refused', (
    tester,
  ) async {
    storage.groupExpenses.add(_hotel());
    await pumpSheet(tester, group: _trip());

    // Participant rows render in order; Asha (index 0) paid the expense.
    await tester.tap(find.byTooltip('Remove participant').at(0));
    await tester.pump();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(find.text("Delete Asha's expenses first"), findsWidgets);
    // Still open and nothing written: the group keeps all three members.
    expect(find.text('Save Changes'), findsOneWidget);
    expect(storage.groups.single.participants.map((p) => p.id), [
      'a',
      'b',
      'c',
    ]);
  });

  testWidgets('a settled expense still blocks removing its payer', (
    tester,
  ) async {
    // Settling is reversible (un-settling is a flag flip), so a settled
    // expense must protect its participant exactly like an active one.
    storage.groupExpenses.add(_hotel().copyWith(isSettled: true));
    await pumpSheet(tester, group: _trip());

    await tester.tap(find.byTooltip('Remove participant').at(0));
    await tester.pump();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(find.text("Delete Asha's expenses first"), findsWidgets);
    expect(storage.groups.single.participants.map((p) => p.id), [
      'a',
      'b',
      'c',
    ]);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('removing a member no expense references saves the group', (
    tester,
  ) async {
    storage.groupExpenses.add(_hotel());
    await pumpSheet(tester, group: _trip());

    // Cara (index 2) is neither the payer nor a shareholder.
    await tester.tap(find.byTooltip('Remove participant').at(2));
    await tester.pump();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(storage.groups.single.participants.map((p) => p.id), ['a', 'b']);
  });
}

class _FakeStorage extends StorageService {
  _FakeStorage({List<SplitGroup>? groups})
    : groups = groups ?? [],
      groupExpenses = [];

  final List<SplitGroup> groups;
  final List<GroupExpense> groupExpenses;

  @override
  List<SplitGroup> getAllSplitGroups() => List.of(groups);

  @override
  Future<void> saveSplitGroup(SplitGroup group) async {
    groups.removeWhere((g) => g.id == group.id);
    groups.add(group);
  }

  @override
  List<GroupExpense> getAllGroupExpenses() => List.of(groupExpenses);

  @override
  Future<void> saveGroupExpense(GroupExpense expense) async {
    groupExpenses.removeWhere((e) => e.id == expense.id);
    groupExpenses.add(expense);
  }
}

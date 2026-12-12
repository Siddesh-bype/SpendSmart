import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/group_expense.dart';
import 'package:spendsmart/models/split_group.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/group_detail_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

/// In-memory groups/expenses (same fake shape as `add_group_sheet_test`):
/// the detail screen reads both lists through its providers.
class _FakeStorage extends StorageService {
  _FakeStorage({required this.groups, required this.groupExpenses});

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

/// Bounded settle instead of `pumpAndSettle`.
Future<void> _settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

void main() {
  // 1.22 widget half: restored/legacy groups can carry blank participant
  // names. Rendering must never index `name[0]` on an empty string, and
  // blank names must show placeholders instead of empty labels.
  testWidgets('empty participant names render Unknown with ? initial', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final group = SplitGroup(
      id: 'g1',
      name: 'Trip',
      participants: [
        Participant(id: 'empty', name: '', avatarColorValue: 0xFF123B5D),
        Participant(id: 'blank', name: '   ', avatarColorValue: 0xFF0F766E),
        Participant(id: 'asha', name: 'Asha', avatarColorValue: 0xFF9AB8EE),
      ],
      createdAt: DateTime(2026, 1, 1),
    );
    final expenses = [
      // Unsettled expense paid by the empty-named participant.
      GroupExpense(
        id: 'ge1',
        groupId: 'g1',
        description: 'Hotel',
        totalAmount: 100,
        paidBy: 'empty',
        date: DateTime(2026, 1, 15),
        shares: [
          ParticipantShare(participantId: 'empty', amount: 50),
          ParticipantShare(participantId: 'asha', amount: 50),
        ],
      ),
      // Settled expense paid by the whitespace-only participant.
      GroupExpense(
        id: 'ge2',
        groupId: 'g1',
        description: 'Dinner',
        totalAmount: 60,
        paidBy: 'blank',
        date: DateTime(2026, 1, 16),
        isSettled: true,
        shares: [
          ParticipantShare(participantId: 'blank', amount: 30),
          ParticipantShare(participantId: 'asha', amount: 30),
        ],
      ),
    ];
    final storage = _FakeStorage(groups: [group], groupExpenses: expenses);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: GroupDetailScreen(group: group),
        ),
      ),
    );
    await _settleFrames(tester);

    // The RangeError path: no exception while building chips or rows.
    expect(tester.takeException(), isNull);

    // Blank names render the placeholder label and avatar initial.
    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('?'), findsWidgets);
    expect(find.text('Asha'), findsWidgets);

    // Both expense rows render; their payer labels use the same fallback.
    expect(find.text('Hotel'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.textContaining('Unknown payer paid'), findsWidgets);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

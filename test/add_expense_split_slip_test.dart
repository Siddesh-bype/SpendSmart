import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/models/lending.dart';
import 'package:spendsmart/models/merchant_memory.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/merchant_memory_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/add_expense_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

/// Expense writes succeed; lending writes can be made to fail, which is the
/// one path that leaves the form live with an already-persisted expense.
///
/// The screen also reads custom categories and merchant memory. Those are
/// faked empty here (the real getters read Hive boxes this test never opens):
/// [getAllCustomCategories] returns none and merchant lookups miss, matching
/// a fresh install with no history.
class _SplitStorage extends StorageService {
  final List<Expense> expenses = [];
  final List<Lending> lendings = [];
  bool failLendings = true;
  int lendingAttempts = 0;

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  Future<void> saveExpense(Expense expense) async {
    expenses
      ..removeWhere((e) => e.id == expense.id)
      ..add(expense);
  }

  @override
  Future<void> saveExpenses(Iterable<Expense> toSave) async {
    for (final expense in toSave) {
      await saveExpense(expense);
    }
  }

  @override
  List<Lending> getAllLendings() => List.of(lendings);

  @override
  Future<void> saveLending(Lending lending) async {
    lendingAttempts++;
    if (failLendings) throw StateError('lending store unavailable');
    lendings
      ..removeWhere((e) => e.id == lending.id)
      ..add(lending);
  }

  @override
  List<CustomCategory> getAllCustomCategories() => const [];

  @override
  Category? lookupMerchantCategory(String rawMerchant) => null;

  @override
  Future<void> saveMerchantMemory(
    String merchantName,
    Category category,
  ) async {}
}

/// `MerchantMemoryNotifier.build` reads the Hive merchant box directly, so
/// the notifier itself is faked empty (same pattern as
/// `pending_screen_test`); lookups still flow through the storage override
/// above and always miss.
class _EmptyMerchantNotifier extends MerchantMemoryNotifier {
  @override
  List<MerchantMemory> build() => const [];

  @override
  Future<void> correctMerchant(String name, Category category) async {}
}

/// Bounded settle: pumps 100ms steps until no frame is scheduled, failing
/// loudly after 10 fake seconds instead of hanging in `pumpAndSettle`.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

void main() {
  testWidgets('a failed split slip never saves the expense twice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'currency': '₹'});
    final prefs = await SharedPreferences.getInstance();
    final storage = _SplitStorage();
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(storage),
          merchantNotifierProvider.overrideWith(_EmptyMerchantNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AddExpenseScreen(),
        ),
      ),
    );
    await settleFrames(tester);

    await tester.enterText(find.byType(TextField).first, '100');
    await tester.enterText(
      find.widgetWithText(TextField, 'Merchant / Title'),
      'Dinner',
    );
    await tester.pump();
    await tester.tap(find.text('Food'));
    await settleFrames(tester);

    await tester.tap(find.text('Split with friend'));
    await settleFrames(tester);
    await tester.enterText(
      find.widgetWithText(TextField, "Friend's Name"),
      'Asha',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Their share (₹)'),
      '40',
    );
    await tester.pump();

    // First save: the expense lands, the slip fails, the form stays open.
    await tester.tap(find.text('Save Expense'));
    await settleFrames(tester);
    expect(
      find.text('Expense saved, but the split slip could not be added'),
      findsOneWidget,
    );
    expect(storage.expenses, hasLength(1));

    // Second save while the slip is still outstanding must retry only the
    // slip: the old handler minted a new id and double-counted the expense.
    await tester.tap(find.text('Save Expense'));
    await settleFrames(tester);
    expect(storage.expenses, hasLength(1));
    expect(storage.lendingAttempts, 2);
    expect(storage.lendings, isEmpty);

    // Once the store recovers the retry succeeds and the form closes.
    storage.failLendings = false;
    await tester.tap(find.text('Save Expense'));
    await settleFrames(tester);

    expect(storage.expenses, hasLength(1));
    expect(storage.lendings, hasLength(1));
    expect(storage.lendings.single.friendName, 'Asha');
    expect(storage.lendings.single.amount, 40);
    expect(find.byType(AddExpenseScreen), findsNothing);

    // Let every queued snackbar timer expire so none is pending at test end.
    await tester.pump(const Duration(seconds: 15));
    await settleFrames(tester);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

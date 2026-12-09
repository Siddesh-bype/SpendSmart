import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/add_expense_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/widgets/unsaved_changes.dart';

class _EmptyStorage extends StorageService {
  @override
  List<Expense> getAllExpenses() => const [];

  @override
  List<CustomCategory> getAllCustomCategories() => const [];
}

void main() {
  testWidgets('Add Expense asks before back discards typed input', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(_EmptyStorage()),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: AddExpenseScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '250');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.text('Your input will be lost.'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(AddExpenseScreen), findsOneWidget);
  });

  testWidgets('the guard ignores back while a save is in flight', (
    tester,
  ) async {
    var busy = true;
    await tester.pumpWidget(
      MaterialApp(
        home: UnsavedChangesGuard(
          hasChanges: () => true,
          isBusy: () => busy,
          child: const Scaffold(body: Text('form')),
        ),
      ),
    );

    // A write is running: back must neither discard nor pop, or the save's own
    // background pop would land on the discard dialog and strand the sheet.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('form'), findsOneWidget);

    // Once the write finishes the ordinary guard behaviour returns.
    busy = false;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

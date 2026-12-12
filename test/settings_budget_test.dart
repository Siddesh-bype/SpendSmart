import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/settings_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _NoopStorageService extends StorageService {
  @override
  Future<void> init() async {}
}

class _EmptyStorageService extends StorageService {
  @override
  Future<void> init() async {}

  @override
  List<Expense> getAllExpenses() => const [];
}

void main() {
  testWidgets('an invalid budget keeps the edit sheet open', (tester) async {
    SharedPreferences.setMockInitialValues({'monthlyBudget': 1000.0});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(_NoopStorageService()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Monthly Budget'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // The rejected value stays on screen with its inline error.
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Enter a valid monthly budget'), findsOneWidget);
    expect(prefs.getDouble('monthlyBudget'), 1000.0);

    // A valid value still closes the sheet and persists.
    await tester.enterText(find.byType(TextField), '2500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(prefs.getDouble('monthlyBudget'), 2500.0);
  });

  testWidgets('an empty CSV export says there is nothing to export', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(_EmptyStorageService()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The export tile sits below the fold in a lazy list, so it is not built
    // (hence not findable) until the list scrolls to it.
    await tester.scrollUntilVisible(find.text('Export to CSV'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export to CSV'));
    await tester.pumpAndSettle();

    expect(find.text('No transactions to export'), findsOneWidget);
    expect(find.text('CSV export failed. Try again.'), findsNothing);
  });

  testWidgets('Remove budget zeroes the monthly budget', (tester) async {
    SharedPreferences.setMockInitialValues({'monthlyBudget': 1000.0});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          storageServiceProvider.overrideWithValue(_NoopStorageService()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Monthly Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Remove budget'), findsOneWidget);

    await tester.tap(find.text('Remove budget'));
    // Bounded pumps: the sheet pops right after the (mock-backed) write.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (!tester.binding.hasScheduledFrame) break;
    }

    expect(prefs.getDouble('monthlyBudget'), 0);
    expect(find.text('Remove budget'), findsNothing);
    expect(find.text('Not set'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));
}

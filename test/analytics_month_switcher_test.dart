import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/analytics_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/financial_period.dart';
import 'package:spendsmart/utils/theme.dart';

class _FakeStorage extends StorageService {
  _FakeStorage(this.expenses);

  final List<Expense> expenses;

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  List<CustomCategory> getAllCustomCategories() => const [];
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'startingDayOfMonth': 1,
      'currency': '₹',
    });
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pumpAnalytics(
    WidgetTester tester, {
    required List<Expense> expenses,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(_FakeStorage(expenses)),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AnalyticsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('month switcher reaches history older than the recent window', (
    tester,
  ) async {
    final currentPeriod = FinancialPeriod.containing(DateTime.now(), 1);
    final oldPeriod = currentPeriod.shifted(-8);
    final storage = _FakeStorage([
      Expense(
        id: 'old-1',
        title: 'Old purchase',
        amount: 1234,
        category: Category.food,
        date: oldPeriod.start.add(const Duration(days: 1)),
        isManual: true,
        isUncategorized: false,
        source: 'manual',
      ),
    ]);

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
          home: const AnalyticsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    // Recent periods are empty, but the switcher must still be there: it
    // is the only way back to the period that holds the expense.
    expect(find.byTooltip('Previous month'), findsOneWidget);
    expect(
      find.text(DateFormat('MMMM yyyy').format(oldPeriod.start)),
      findsNothing,
    );

    for (var i = 0; i < 8; i++) {
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text(DateFormat('MMMM yyyy').format(oldPeriod.start)),
      findsOneWidget,
    );
    expect(find.text('₹1,234'), findsWidgets);
  });

  testWidgets('empty Categories tab shows the shared empty state', (
    tester,
  ) async {
    await pumpAnalytics(tester, expenses: const []);

    expect(find.byTooltip('Previous month'), findsOneWidget);

    await tester.tap(find.text('Categories'));
    // Step through the tab animation a frame at a time so the incoming
    // page is built and laid out (a single 500ms pump draws one frame).
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('No categories yet'), findsOneWidget);
    expect(
      find.text('Add expenses to see your spending breakdown here.'),
      findsOneWidget,
    );
  });
}

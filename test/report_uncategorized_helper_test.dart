import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/report_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _ReportStorage extends StorageService {
  _ReportStorage(this.expenses);

  final List<Expense> expenses;

  @override
  List<Expense> getAllExpenses() => List.of(expenses);

  @override
  List<CustomCategory> getAllCustomCategories() => const [];
}

Expense _expense(String id, DateTime date, {required bool uncategorized}) =>
    Expense(
      id: id,
      title: id,
      amount: 10,
      category: Category.food,
      date: date,
      isManual: true,
      isUncategorized: uncategorized,
      source: 'test',
    );

void main() {
  testWidgets(
    'All categories reports how many uncategorized expenses are left out',
    (tester) async {
      final now = DateTime.now();
      final storage = _ReportStorage([
        _expense('categorized', now, uncategorized: false),
        _expense('pending-1', now, uncategorized: true),
        _expense('pending-2', now, uncategorized: true),
        // Outside the default (current financial period) range: not counted.
        _expense(
          'old-pending',
          now.subtract(const Duration(days: 400)),
          uncategorized: true,
        ),
      ]);
      SharedPreferences.setMockInitialValues({'startingDayOfMonth': 1});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            storageServiceProvider.overrideWithValue(storage),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ReportScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 uncategorized not included'), findsOneWidget);

      // Including them hides the helper.
      await tester.ensureVisible(find.text('Include uncategorized'));
      await tester.tap(find.text('Include uncategorized'));
      await tester.pumpAndSettle();

      expect(find.textContaining('uncategorized not included'), findsNothing);
    },
  );
}

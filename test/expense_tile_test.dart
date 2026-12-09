import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/expense_category_provider.dart';
import 'package:spendsmart/services/expense_category_resolver.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/expense_tile.dart';

Expense _expense() => Expense(
  id: 'expense',
  title: 'Coffee',
  amount: 120,
  category: Category.food,
  date: DateTime(2026, 7, 10),
  isManual: true,
  isUncategorized: false,
  source: 'test',
);

Future<void> _pumpTile(
  WidgetTester tester, {
  required VoidCallback onDelete,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        expenseCategoryCatalogProvider.overrideWithValue(
          const ExpenseCategoryCatalog.empty(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ExpenseTile(expense: _expense(), onDelete: onDelete),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a full swipe does not delete and keeps the row', (tester) async {
    // The regression: DismissiblePane removed the row before the
    // fire-and-forget delete finished, so a failure left it hidden.
    var deletes = 0;
    await _pumpTile(tester, onDelete: () => deletes++);

    await tester.drag(find.byType(ExpenseTile), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(deletes, 0);
    expect(find.text('Coffee'), findsOneWidget);
  });

  testWidgets('the Delete action still fires once', (tester) async {
    var deletes = 0;
    await _pumpTile(tester, onDelete: () => deletes++);

    // Open the action pane without a dismissal-sized swipe.
    await tester.drag(find.byType(ExpenseTile), const Offset(-120, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(deletes, 1);
  });
}

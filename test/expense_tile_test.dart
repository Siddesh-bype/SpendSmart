import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/expense_category_provider.dart';
import 'package:spendsmart/services/expense_category_resolver.dart';
import 'package:spendsmart/utils/date_extension.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/expense_tile.dart';
import 'package:spendsmart/widgets/money_text.dart';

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

  testWidgets(
    'amounts share one trailing edge and dates use the compact form',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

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
              body: Column(
                children: [
                  ExpenseTile(expense: _expense(), onDelete: () {}),
                  ExpenseTile(
                    expense: Expense(
                      id: 'large',
                      title: 'Sofa',
                      amount: 2340.5,
                      category: Category.shopping,
                      date: DateTime(2026, 7, 10),
                      isManual: true,
                      isUncategorized: false,
                      source: 'test',
                    ),
                    onDelete: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final small = find.text(formatMoney(120, currency: '₹', decimals: true));
      final large = find.text(
        formatMoney(2340.5, currency: '₹', decimals: true),
      );
      expect(small, findsOneWidget);
      expect(large, findsOneWidget);
      // A flexed amount was laid out in half the row and floated mid-screen;
      // both amounts must end on the row's 16dp trailing padding.
      expect(tester.getRect(small).right, closeTo(360 - 16, 0.5));
      expect(tester.getRect(large).right, closeTo(360 - 16, 0.5));

      // The subtitle comes from the shared compact timestamp helper.
      expect(
        find.text(formatLedgerTimestamp(DateTime(2026, 7, 10))),
        findsWidgets,
      );
    },
  );

  // The tile sits in a PageView here, mirroring MainScaffold's tab pager:
  // horizontal drags on the tile must be claimed by the Slidable, never by
  // the pager behind it.
  testWidgets(
    'tile swipes do not turn the enclosing PageView page',
    (tester) async {
      var deletes = 0;
      var edits = 0;
      final controller = PageController();
      addTearDown(controller.dispose);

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
            home: PageView(
              controller: controller,
              children: [
                Scaffold(
                  body: ExpenseTile(
                    expense: _expense(),
                    onDelete: () => deletes++,
                    onEdit: () => edits++,
                  ),
                ),
                const Scaffold(body: Center(child: Text('Second page'))),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.page, 0);

      Future<void> steppedPumps() async {
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (!tester.binding.hasScheduledFrame) break;
        }
      }

      // Left swipe opens the Delete pane; the pager must stay on page 0.
      await tester.drag(find.byType(ExpenseTile), const Offset(-160, 0));
      await steppedPumps();
      expect(controller.page, 0);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await steppedPumps();
      expect(deletes, 1);
      expect(controller.page, 0);

      // Right swipe opens the Edit pane; the pager must still stay put.
      await tester.drag(find.byType(ExpenseTile), const Offset(320, 0));
      await steppedPumps();
      expect(controller.page, 0);
      expect(find.text('Edit'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await steppedPumps();
      expect(edits, 1);
      expect(deletes, 1);
      expect(controller.page, 0);
    },
    timeout: const Timeout(Duration(seconds: 40)),
  );
}

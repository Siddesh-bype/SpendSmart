import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/category_manager_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _FakeStorage extends StorageService {
  _FakeStorage(this.categories);

  final List<CustomCategory> categories;

  @override
  List<CustomCategory> getAllCustomCategories() => List.of(categories);

  @override
  Future<void> saveCustomCategory(CustomCategory category) async {
    categories.removeWhere((c) => c.id == category.id);
    categories.add(category);
  }
}

/// Bounded settle instead of `pumpAndSettle`.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  throw StateError('widget tree did not settle within 10 fake seconds');
}

CustomCategory _subscriptions() => CustomCategory(
  id: 'cc1',
  name: 'Subscriptions',
  iconCodePoint: Icons.repeat.codePoint,
  colorValue: 0xFF9AB8EE,
);

Future<void> _pumpManager(
  WidgetTester tester,
  _FakeStorage storage,
) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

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
        home: const CategoryManagerScreen(),
      ),
    ),
  );
  await settleFrames(tester);
}

void main() {
  testWidgets('duplicate name keeps the Add category dialog open with an error', (
    tester,
  ) async {
    final storage = _FakeStorage([_subscriptions()]);
    await _pumpManager(tester, storage);

    await tester.tap(find.text('Add category'));
    await settleFrames(tester);

    await tester.enterText(find.byType(TextField).first, 'subscriptions');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settleFrames(tester);

    // Validation is inline: the dialog stays up with the error showing,
    // and nothing was written.
    expect(find.widgetWithText(AlertDialog, 'Add category'), findsOneWidget);
    expect(
      find.text('A category with this name already exists.'),
      findsOneWidget,
    );
    expect(storage.categories, hasLength(1));
    expect(storage.categories.single.name, 'Subscriptions');
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('renaming to its own name (any case) is allowed', (tester) async {
    final storage = _FakeStorage([_subscriptions()]);
    await _pumpManager(tester, storage);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await settleFrames(tester);
    await tester.tap(find.text('Rename'));
    await settleFrames(tester);
    expect(
      find.widgetWithText(AlertDialog, 'Rename category'),
      findsOneWidget,
    );

    // The category's own name is excluded from the duplicate check, so
    // re-entering it (here in a different case) must save, not error.
    await tester.enterText(find.byType(TextField).first, 'subscriptions');
    await tester.pump();
    await tester.tap(find.text('Save'));
    // Stepped pumps through the full exit animation: closing must not throw
    // (the dialog State now owns the controller's disposal).
    await settleFrames(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(storage.categories, hasLength(1));
    expect(storage.categories.single.name, 'subscriptions');
  }, timeout: const Timeout(Duration(seconds: 40)));
}

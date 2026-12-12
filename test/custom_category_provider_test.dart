import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/models/budget.dart';
import 'package:spendsmart/models/custom_category.dart';
import 'package:spendsmart/models/expense.dart';
import 'package:spendsmart/providers/custom_category_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/services/storage_service.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_categories_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(CategoryAdapter());
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(ExpenseAdapter());
    if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(BudgetAdapter());
    if (!Hive.isAdapterRegistered(9)) {
      Hive.registerAdapter(CustomCategoryAdapter());
    }
    await Hive.openBox<Expense>(StorageService.expenseBoxName);
    await Hive.openBox<Budget>(StorageService.budgetBoxName);
    await Hive.openBox<CustomCategory>(StorageService.customCategoryBoxName);
    storage = StorageService();
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  ProviderContainer container() => ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );

  CustomCategory category(String id, String name) => CustomCategory(
        id: id,
        name: name,
        iconCodePoint: 0xe3b0,
        colorValue: 0xFF9AB8EE,
      );

  Expense expense(String id, String? customCategoryId) => Expense(
        id: id,
        title: 'Expense',
        amount: 12,
        category: Category.other,
        date: DateTime(2026, 1, 1),
        isManual: true,
        isUncategorized: false,
        source: 'test',
        customCategoryId: customCategoryId,
      );

  test('adds, renames, and archives a custom category', () async {
    final ref = container();
    addTearDown(ref.dispose);
    final notifier = ref.read(customCategoryProvider.notifier);

    await notifier.add(name: '  Subscriptions  ');
    final created = ref.read(customCategoryProvider).single;
    expect(created.name, 'Subscriptions');

    await notifier.rename(created, 'Recurring');
    expect(ref.read(customCategoryProvider).single.name, 'Recurring');

    await notifier.archive(ref.read(customCategoryProvider).single);
    expect(ref.read(customCategoryProvider).single.archived, isTrue);
    expect(storage.getAllCustomCategories().single.name, 'Recurring');
  });

  test('rejects duplicate active names case-insensitively', () async {
    final ref = container();
    addTearDown(ref.dispose);
    final notifier = ref.read(customCategoryProvider.notifier);
    await notifier.add(name: 'Subscriptions');

    await expectLater(
      notifier.add(name: ' subscriptions '),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('merge migrates linked expenses and archives the source', () async {
    final source = category('source', 'Old');
    final destination = category('destination', 'New');
    await storage.saveCustomCategory(source);
    await storage.saveCustomCategory(destination);
    await storage.saveExpense(expense('linked', source.id));
    await storage.saveExpense(expense('unrelated', null));
    await storage.saveBudget(
      Budget(
        category: Category.other,
        customCategoryId: source.id,
        monthlyLimit: 100,
      ),
    );

    final ref = container();
    addTearDown(ref.dispose);
    await ref.read(customCategoryProvider.notifier).merge(source, destination);

    expect(
      storage.expenseBox.get('linked')!.customCategoryId,
      destination.id,
    );
    final merged = storage.customCategoryBox.get(source.id)!;
    expect(merged.archived, isTrue);
    expect(merged.mergedIntoId, destination.id);
    final migratedBudget = storage.getAllBudgets().single;
    expect(migratedBudget.customCategoryId, destination.id);
    expect(migratedBudget.monthlyLimit, 100);
  });

  test('rejects a merge that would create a loop', () async {
    final source = category('source', 'Old');
    final destination = category('destination', 'New');
    destination.mergedIntoId = source.id;
    await storage.saveCustomCategory(source);
    await storage.saveCustomCategory(destination);

    final ref = container();
    addTearDown(ref.dispose);
    await expectLater(
      ref.read(customCategoryProvider.notifier).merge(source, destination),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('delete is blocked while a budget references the category', () async {
    // The regression: deleting left a dangling budget.customCategoryId, and
    // backup validation then failed on every subsequent backup attempt.
    final c = category('cat', 'Budgeted');
    await storage.saveCustomCategory(c);
    await storage.saveBudget(
      Budget(
        category: Category.other,
        customCategoryId: c.id,
        monthlyLimit: 100,
      ),
    );

    final ref = container();
    addTearDown(ref.dispose);
    await expectLater(
      ref.read(customCategoryProvider.notifier).delete(c),
      throwsA(isA<StateError>()),
    );
    // Nothing was deleted.
    expect(storage.customCategoryBox.get(c.id), isNotNull);
    expect(storage.getAllBudgets(), hasLength(1));

    // Once the budget is gone, deletion succeeds.
    await storage.deleteBudget(storage.getAllBudgets().single);
    await ref.read(customCategoryProvider.notifier).delete(c);
    expect(storage.customCategoryBox.get(c.id), isNull);
  });

  test('unarchive clears archived', () async {
    final c = category('cat', 'Subscriptions');
    await storage.saveCustomCategory(c.copyWith(archived: true));
    final ref = container();
    addTearDown(ref.dispose);

    await ref.read(customCategoryProvider.notifier).unarchive(c);

    expect(ref.read(customCategoryProvider).single.archived, isFalse);
    expect(storage.customCategoryBox.get(c.id)!.archived, isFalse);
  });

  test('unarchive refuses a merged category', () async {
    final merged = category('merged', 'Old')
      ..archived = true
      ..mergedIntoId = 'target';
    await storage.saveCustomCategory(merged);
    final ref = container();
    addTearDown(ref.dispose);

    await expectLater(
      ref.read(customCategoryProvider.notifier).unarchive(merged),
      throwsA(isA<StateError>()),
    );
    expect(storage.customCategoryBox.get('merged')!.archived, isTrue);
  });

  test('unarchive refuses a name an active category already uses', () async {
    await storage.saveCustomCategory(category('active', 'Subscriptions'));
    final old = category('old', 'Subscriptions')..archived = true;
    await storage.saveCustomCategory(old);
    final ref = container();
    addTearDown(ref.dispose);

    await expectLater(
      ref.read(customCategoryProvider.notifier).unarchive(old),
      throwsA(isA<ArgumentError>()),
    );
    expect(storage.customCategoryBox.get('old')!.archived, isTrue);
  });

  test('delete is blocked while another category merges into it', () async {
    // Deleting the merge target breaks backup validation, which requires the
    // target to exist.
    final target = category('target', 'New');
    final source = category('source', 'Old')
      ..archived = true
      ..mergedIntoId = target.id;
    await storage.saveCustomCategory(target);
    await storage.saveCustomCategory(source);
    final ref = container();
    addTearDown(ref.dispose);

    await expectLater(
      ref.read(customCategoryProvider.notifier).delete(target),
      throwsA(isA<StateError>()),
    );
    expect(storage.customCategoryBox.get(target.id), isNotNull);
  });

  test('delete succeeds when nothing references the category', () async {
    final c = category('cat', 'Unused');
    await storage.saveCustomCategory(c);
    final ref = container();
    addTearDown(ref.dispose);

    await ref.read(customCategoryProvider.notifier).delete(c);

    expect(storage.customCategoryBox.get(c.id), isNull);
  });

  group('validateCategoryName', () {
    test('rejects empty and duplicate names', () {
      final categories = [category('a', 'Subscriptions')];

      expect(
        validateCategoryName('   ', categories),
        'Category name is required.',
      );
      expect(
        validateCategoryName(' subscriptions ', categories),
        'A category with this name already exists.',
      );
    });

    test('excludeId lets a category keep its own name', () {
      final categories = [category('a', 'Subscriptions')];

      expect(
        validateCategoryName('Subscriptions', categories, excludeId: 'a'),
        isNull,
      );
    });
  });
}

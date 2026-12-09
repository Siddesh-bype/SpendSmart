import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/models/budget.dart';
import 'package:spendsmart/models/category.dart';
import 'package:spendsmart/providers/budget_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/services/storage_service.dart';

void main() {
  test('deleting a budget removes the stored row and refreshes state', () async {
    final food = Budget(category: Category.food, monthlyLimit: 200);
    final bills = Budget(category: Category.bills, monthlyLimit: 500);
    final storage = _FakeBudgetStorage([food, bills]);
    final container = ProviderContainer(
      overrides: [storageServiceProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);

    expect(container.read(budgetProvider), hasLength(2));

    await container.read(budgetProvider.notifier).deleteBudget(food);

    expect(storage.budgets, [bills]);
    expect(
      container.read(budgetProvider).map((budget) => budget.category),
      [Category.bills],
    );
  });

  test('copyWith keeps category identity and alert threshold', () {
    // The budget screen saves an edit through copyWith; a fresh Budget would
    // orphan the old Hive key and reset the alert threshold.
    final original = Budget(
      category: Category.food,
      monthlyLimit: 200,
      alertAt: 0.6,
    );

    final edited = original.copyWith(monthlyLimit: 350);

    expect(edited.category, Category.food);
    expect(edited.customCategoryId, isNull);
    expect(edited.alertAt, 0.6);
    expect(edited.monthlyLimit, 350);
  });
}

class _FakeBudgetStorage extends StorageService {
  _FakeBudgetStorage(Iterable<Budget> initial) : budgets = [...initial];

  final List<Budget> budgets;

  @override
  List<Budget> getAllBudgets() => List.of(budgets);

  @override
  Future<void> saveBudget(Budget budget) async {
    budgets.removeWhere((stored) => _sameKey(stored, budget));
    budgets.add(budget);
  }

  @override
  Future<void> deleteBudget(Budget budget) async {
    budgets.removeWhere((stored) => _sameKey(stored, budget));
  }

  // Mirrors StorageService._budgetKey: category for built-ins, custom id for
  // custom categories.
  bool _sameKey(Budget a, Budget b) =>
      a.customCategoryId == b.customCategoryId && a.category == b.category;
}

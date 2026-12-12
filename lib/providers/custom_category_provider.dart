import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/custom_category.dart';
import '../models/budget.dart';
import '../services/storage_service.dart';
import 'expense_provider.dart';
import 'budget_provider.dart';
import 'service_provider.dart';

final customCategoryProvider = NotifierProvider<CustomCategoryNotifier,
    List<CustomCategory>>(CustomCategoryNotifier.new);

/// Returns the user-facing error for [name], or null when it is acceptable.
///
/// Dialogs call this before popping so a rejected name keeps the form and the
/// typed text on screen; the notifier throws the same message so a race
/// between the check and the save still fails loudly.
String? validateCategoryName(
  String name,
  List<CustomCategory> categories, {
  String? excludeId,
}) {
  final normalized = name.trim();
  if (normalized.isEmpty) return 'Category name is required.';
  final duplicate = categories.any(
    (value) =>
        value.id != excludeId &&
        !value.archived &&
        value.name.toLowerCase() == normalized.toLowerCase(),
  );
  if (duplicate) return 'A category with this name already exists.';
  return null;
}

/// Returns the user-facing error for combining [source] into [destination],
/// or null when the merge is valid.
String? validateCategoryMerge(
  CustomCategory source,
  CustomCategory destination,
  List<CustomCategory> categories,
) {
  if (source.id == destination.id) {
    return 'Choose two different categories.';
  }
  final byId = {for (final c in categories) c.id: c};
  final liveSource = byId[source.id];
  if (source.archived ||
      source.mergedIntoId != null ||
      liveSource == null ||
      liveSource.archived ||
      liveSource.mergedIntoId != null) {
    return 'Only active categories can be combined.';
  }
  final liveDestination = byId[destination.id];
  if (destination.archived ||
      liveDestination == null ||
      liveDestination.archived) {
    return 'Only active categories can be combined.';
  }
  if (_wouldCreateMergeLoop(source.id, destination.id, categories)) {
    return 'That combination would create a category loop.';
  }
  return null;
}

bool _wouldCreateMergeLoop(
  String sourceId,
  String destinationId,
  List<CustomCategory> categories,
) {
  final byId = {for (final value in categories) value.id: value};
  final visited = <String>{};
  var current = destinationId;
  while (visited.add(current)) {
    if (current == sourceId) return true;
    final next = byId[current]?.mergedIntoId;
    if (next == null) return false;
    current = next;
  }
  return true;
}

class CustomCategoryNotifier extends Notifier<List<CustomCategory>> {
  @override
  List<CustomCategory> build() =>
      ref.watch(storageServiceProvider).getAllCustomCategories();

  void _reload() {
    state = ref.read(storageServiceProvider).getAllCustomCategories();
  }

  Future<void> add({
    required String name,
    int iconCodePoint = 0xe3b0,
    int colorValue = 0xFF9AB8EE,
  }) async {
    final normalized = name.trim();
    final error = validateCategoryName(name, state);
    if (error != null) throw ArgumentError(error);
    await ref.read(storageServiceProvider).saveCustomCategory(
          CustomCategory(
            id: const Uuid().v4(),
            name: normalized,
            iconCodePoint: iconCodePoint,
            colorValue: colorValue,
          ),
        );
    _reload();
  }

  Future<void> rename(CustomCategory category, String name) async {
    final normalized = name.trim();
    final error = validateCategoryName(name, state, excludeId: category.id);
    if (error != null) throw ArgumentError(error);
    final updated = category.copyWith(name: normalized);
    await ref.read(storageServiceProvider).saveCustomCategory(updated);
    _reload();
  }

  Future<void> archive(CustomCategory category) async {
    final updated = category.copyWith(archived: true);
    await ref.read(storageServiceProvider).saveCustomCategory(updated);
    _reload();
  }

  Future<void> unarchive(CustomCategory category) async {
    if (category.mergedIntoId != null) {
      throw StateError('A merged category cannot be restored.');
    }
    // Restoring an archived category must not shadow an active one with the
    // same name; add/rename enforce the same rule.
    final error = validateCategoryName(
      category.name,
      state,
      excludeId: category.id,
    );
    if (error != null) throw ArgumentError(error);
    await ref
        .read(storageServiceProvider)
        .saveCustomCategory(category.copyWith(archived: false));
    _reload();
  }

  Future<void> delete(CustomCategory category) async {
    final storage = ref.read(storageServiceProvider);
    final isReferenced = storage.expenseBox.values.any(
      (expense) => expense.customCategoryId == category.id,
    );
    if (isReferenced) {
      throw StateError('Archive this category instead of deleting it.');
    }
    // A budget pointing at a deleted category would permanently fail backup
    // validation, so block deletion the same way expenses do.
    final isBudgeted = storage
        .getAllBudgets()
        .any((budget) => budget.customCategoryId == category.id);
    if (isBudgeted) {
      throw StateError(
        'Remove or reassign this category\'s budget before deleting it.',
      );
    }
    // A merged category still points here; deleting the target would break
    // backup validation, which requires merge targets to exist.
    final isMergeTarget = storage
        .getAllCustomCategories()
        .any((value) => value.mergedIntoId == category.id);
    if (isMergeTarget) {
      throw StateError(
        'Another category is combined into this one. Restore or reassign it first.',
      );
    }
    await storage.deleteCustomCategory(category.id);
    _reload();
  }

  Future<void> merge(CustomCategory source, CustomCategory destination) async {
    final error = validateCategoryMerge(source, destination, state);
    if (error != null) throw ArgumentError(error);
    final storage = ref.read(storageServiceProvider);
    final affected = storage.expenseBox.values
        .where((expense) => expense.customCategoryId == source.id)
        .map(
          (expense) => expense.copyWith(customCategoryId: destination.id),
        )
        .toList();
    if (affected.isNotEmpty) {
      await storage.saveExpenses(affected);
      final verified = affected.every(
        (expense) => storage.expenseBox.get(expense.id)?.customCategoryId == destination.id,
      );
      if (!verified) throw StateError('Could not verify category merge.');
    }
    await _migrateBudget(storage, source.id, destination.id);
    final archivedSource = source.copyWith(
      archived: true,
      mergedIntoId: destination.id,
    );
    await storage.saveCustomCategory(archivedSource);
    _reload();
    ref.invalidate(expenseProvider);
    ref.invalidate(budgetProvider);
  }

  Future<void> _migrateBudget(
    StorageService storage,
    String sourceId,
    String destinationId,
  ) async {
    final budgets = storage.getAllBudgets();
    Budget? sourceBudget;
    Budget? destinationBudget;
    for (final budget in budgets) {
      if (budget.customCategoryId == sourceId) sourceBudget = budget;
      if (budget.customCategoryId == destinationId) {
        destinationBudget = budget;
      }
    }
    if (sourceBudget == null) return;
    if (destinationBudget == null) {
      await storage.saveBudget(
        sourceBudget.copyWith(customCategoryId: destinationId),
      );
    } else {
      await storage.saveBudget(
        destinationBudget.copyWith(
          monthlyLimit:
              destinationBudget.monthlyLimit + sourceBudget.monthlyLimit,
          alertAt: destinationBudget.alertAt < sourceBudget.alertAt
              ? destinationBudget.alertAt
              : sourceBudget.alertAt,
        ),
      );
    }
    await storage.deleteBudget(sourceBudget);
  }
}

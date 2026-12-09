import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/custom_category.dart';
import '../providers/custom_category_provider.dart';
import '../utils/constants.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../widgets/empty_state.dart';

class _CategoryDraft {
  const _CategoryDraft({
    required this.name,
    required this.iconCodePoint,
    required this.colorValue,
  });

  final String name;
  final int iconCodePoint;
  final int colorValue;
}

class CategoryManagerScreen extends ConsumerWidget {
  const CategoryManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(customCategoryProvider);
    final scheme = SchemeTheme.of(context);
    final active = categories.where((value) => !value.archived).toList();
    final archived = categories.where((value) => value.archived).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreate(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.paddingOf(context).bottom + 72,
        ),
        children: [
          Text(
            'Create categories that fit your life. Existing expenses keep their stable category id when you rename or combine categories.',
            style: TextStyle(color: scheme.muted),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (active.isEmpty)
            const EmptyState(
              icon: Icons.category_outlined,
              title: 'No custom categories yet',
              subtitle:
                  'Tap "Add category" to create your first custom category.',
            )
          else
            for (final category in active)
              _CategoryTile(
                category: category,
                archived: false,
                onMenuAction: (value) =>
                    _onMenuAction(context, ref, category, value),
              ),
          if (archived.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('ARCHIVED', style: TextStyle(color: scheme.muted, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.sm),
            for (final category in archived)
              _CategoryTile(
                category: category,
                archived: true,
                onMenuAction: (value) =>
                    _onMenuAction(context, ref, category, value),
              ),
          ],
        ],
      ),
    );
  }

  void _onMenuAction(
    BuildContext context,
    WidgetRef ref,
    CustomCategory category,
    String value,
  ) {
    if (value == 'rename') _showRename(context, ref, category);
    if (value == 'merge') _showMerge(context, ref, category);
    if (value == 'archive') _confirmArchive(context, ref, category);
    if (value == 'restore') _restore(context, ref, category);
    if (value == 'delete') _confirmDelete(context, ref, category);
  }

  Future<void> _showCreate(BuildContext context, WidgetRef ref) async {
    final draft = await _categoryDialog(context, ref);
    if (draft == null || !context.mounted) return;
    try {
      await ref.read(customCategoryProvider.notifier).add(
            name: draft.name,
            iconCodePoint: draft.iconCodePoint,
            colorValue: draft.colorValue,
          );
    } catch (error) {
      if (context.mounted) _error(context, error.toString());
    }
  }

  Future<void> _showRename(
    BuildContext context,
    WidgetRef ref,
    CustomCategory category,
  ) async {
    final value = await _textDialog(
      context,
      ref,
      'Rename category',
      'Category name',
      initialValue: category.name,
      excludeId: category.id,
    );
    if (value == null || !context.mounted) return;
    try {
      HapticFeedback.lightImpact();
      await ref.read(customCategoryProvider.notifier).rename(category, value);
    } catch (error) {
      if (context.mounted) _error(context, error.toString());
    }
  }

  Future<void> _showMerge(
    BuildContext context,
    WidgetRef ref,
    CustomCategory source,
  ) async {
    final choices = ref
        .read(customCategoryProvider)
        .where((value) => !value.archived && value.id != source.id)
        .toList();
    if (choices.isEmpty) {
      _error(context, 'Add another active custom category first.');
      return;
    }
    String? pickerError;
    final destination = await showDialog<CustomCategory>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => SimpleDialog(
          title: Text('Combine ${source.name} into…'),
          children: [
            if (pickerError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Text(
                  pickerError!,
                  style: TextStyle(
                    color: SchemeTheme.of(dialogContext).error,
                    fontSize: AppType.label,
                  ),
                ),
              ),
            for (final choice in choices)
              SimpleDialogOption(
                onPressed: () {
                  final error = validateCategoryMerge(
                    source,
                    choice,
                    ref.read(customCategoryProvider),
                  );
                  if (error != null) {
                    setDialogState(() => pickerError = error);
                    return;
                  }
                  Navigator.pop(dialogContext, choice);
                },
                child: Text(choice.name),
              ),
          ],
        ),
      ),
    );
    if (destination == null || !context.mounted) return;
    String? confirmError;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Combine categories?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'New selections will use ${destination.name}. Existing ${source.name} records remain readable and the source category will be archived.',
              ),
              if (confirmError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  confirmError!,
                  style: TextStyle(
                    color: SchemeTheme.of(dialogContext).error,
                    fontSize: AppType.label,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final error = validateCategoryMerge(
                  source,
                  destination,
                  ref.read(customCategoryProvider),
                );
                if (error != null) {
                  setDialogState(() => confirmError = error);
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Combine'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      HapticFeedback.mediumImpact();
      await ref.read(customCategoryProvider.notifier).merge(source, destination);
    } catch (error) {
      if (context.mounted) _error(context, 'Could not combine categories: $error');
    }
  }

  Future<void> _confirmArchive(
    BuildContext context,
    WidgetRef ref,
    CustomCategory category,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Archive category?'),
        content: Text('Archive ${category.name}? Existing records remain intact.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Archive')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final notifier = ref.read(customCategoryProvider.notifier);
    try {
      HapticFeedback.mediumImpact();
      await notifier.archive(category);
    } catch (error) {
      if (context.mounted) _error(context, error.toString());
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${category.name} archived.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            // Restoring re-checks the name; a collision must surface, not
            // become an unhandled async error.
            try {
              await notifier.unarchive(category);
            } catch (error) {
              if (context.mounted) _error(context, error.toString());
            }
          },
        ),
      ),
    );
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    CustomCategory category,
  ) async {
    try {
      await ref.read(customCategoryProvider.notifier).unarchive(category);
    } catch (error) {
      if (context.mounted) _error(context, error.toString());
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    CustomCategory category,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text('Delete ${category.name}? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(customCategoryProvider.notifier).delete(category);
    } catch (error) {
      if (context.mounted) _error(context, error.toString());
    }
  }

  Future<String?> _textDialog(
    BuildContext context,
    WidgetRef ref,
    String title,
    String label, {
    String? initialValue,
    String? excludeId,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        ref: ref,
        title: title,
        label: label,
        initialValue: initialValue,
        excludeId: excludeId,
      ),
    );
  }

  Future<_CategoryDraft?> _categoryDialog(
    BuildContext context,
    WidgetRef ref,
  ) {
    return showDialog<_CategoryDraft>(
      context: context,
      builder: (_) => _CategoryDialog(ref: ref),
    );
  }

  void _error(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Rename dialog content. Owns its controller so disposal happens with the
/// widget State, after the exit animation has finished rebuilding it.
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.ref,
    required this.title,
    required this.label,
    this.initialValue,
    this.excludeId,
  });

  final WidgetRef ref;
  final String title;
  final String label;
  final String? initialValue;
  final String? excludeId;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final error = validateCategoryName(
              _controller.text,
              widget.ref.read(customCategoryProvider),
              excludeId: widget.excludeId,
            );
            if (error != null) {
              setState(() => _errorText = error);
              return;
            }
            Navigator.pop(context, _controller.text);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Add-category dialog content. Owns its controller so disposal happens
/// with the widget State, after the exit animation has finished
/// rebuilding it.
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.ref});

  final WidgetRef ref;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _controller;
  var _iconCodePoint = Icons.category.codePoint;
  var _colorValue = 0xFF9AB8EE;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const iconChoices = customCategoryIcons;
    const colorChoices = [
      (0xFF9AB8EE, 'Sky blue'),
      (0xFF7ED6A5, 'Mint green'),
      (0xFFFFB86B, 'Warm amber'),
      (0xFFE98BAA, 'Rose pink'),
      (0xFFC3A6FF, 'Soft lavender'),
      (0xFF6ED0D8, 'Teal'),
    ];
    String iconLabel(IconData icon) {
      if (icon == Icons.category) return 'General';
      if (icon == Icons.repeat) return 'Recurring';
      if (icon == Icons.home_work_outlined) return 'Home and work';
      if (icon == Icons.school_outlined) return 'Education';
      if (icon == Icons.pets_outlined) return 'Pets';
      if (icon == Icons.fitness_center_outlined) return 'Fitness';
      if (icon == Icons.flight_takeoff_outlined) return 'Travel';
      if (icon == Icons.devices_other_outlined) return 'Devices';
      return 'Category icon';
    }

    return AlertDialog(
      title: const Text('Add category'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Category name',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text('Icon'),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                for (final icon in iconChoices)
                  Semantics(
                    button: true,
                    selected: icon.codePoint == _iconCodePoint,
                    label: iconLabel(icon),
                    child: IconButton(
                      tooltip: iconLabel(icon),
                      style: IconButton.styleFrom(
                        backgroundColor: icon.codePoint == _iconCodePoint
                            ? SchemeTheme.of(context).primary.withValues(alpha: 0.16)
                            : null,
                      ),
                      onPressed: () => setState(
                        () => _iconCodePoint = icon.codePoint,
                      ),
                      icon: Icon(icon),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text('Color'),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final (color, colorLabel) in colorChoices)
                  Semantics(
                    button: true,
                    selected: color == _colorValue,
                    label: colorLabel,
                    child: InkWell(
                      onTap: () => setState(() => _colorValue = color),
                      borderRadius: BorderRadius.circular(22),
                      child: AppTapTarget(
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Color(color),
                            shape: BoxShape.circle,
                            border: color == _colorValue
                                ? Border.all(
                                    color: SchemeTheme.of(context).ink,
                                    width: 3,
                                  )
                                : null,
                          ),
                          child: color == _colorValue
                              ? Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Scheme.onAvatar(Color(color)),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final error = validateCategoryName(
              _controller.text,
              widget.ref.read(customCategoryProvider),
            );
            if (error != null) {
              setState(() => _errorText = error);
              return;
            }
            Navigator.pop(
              context,
              _CategoryDraft(
                name: _controller.text,
                iconCodePoint: _iconCodePoint,
                colorValue: _colorValue,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// One row for a category, active or archived. Both sections share it so the
/// subtitle and the menu are decided in one place.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.archived,
    required this.onMenuAction,
  });

  final CustomCategory category;
  final bool archived;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: scheme.border),
      ),
      child: ListTile(
        leading: Builder(
          builder: (context) {
            final catColor = scheme.readableOnSurface(category.color);
            final tint = Color.alphaBlend(
              catColor.withValues(alpha: 0.16),
              scheme.surface,
            );
            final fg = scheme.readableOnSurface(catColor, on: tint);
            return CircleAvatar(
              backgroundColor: catColor.withValues(alpha: 0.16),
              child: Icon(category.icon, color: fg),
            );
          },
        ),
        title: Text(category.name),
        subtitle: Text(
          archived
              ? (category.mergedIntoId == null
                  ? 'Archived'
                  : 'Combined into another category')
              : 'Custom category',
        ),
        trailing: PopupMenuButton<String>(
          onSelected: onMenuAction,
          itemBuilder: (_) => archived
              ? [
                  // Restore is hidden for merged categories: unarchive throws,
                  // and their identity now belongs to the merge target.
                  if (category.mergedIntoId == null)
                    const PopupMenuItem(value: 'restore', child: Text('Restore')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ]
              : const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'merge', child: Text('Combine into…')),
                  PopupMenuItem(value: 'archive', child: Text('Archive')),
                ],
        ),
      ),
    );
  }
}

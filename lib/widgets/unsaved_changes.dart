import 'package:flutter/material.dart';

/// Asks before back navigation throws away typed input. Returns true when the
/// user chose to discard.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Discard changes?'),
      content: const Text('Your input will be lost.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Keep editing'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard ?? false;
}

/// Guards a route or sheet that holds unsaved input.
///
/// [hasChanges] is a callback rather than a bool because several fields never
/// rebuild the surrounding route while typing, so a value captured at build
/// time could be stale at the moment back is pressed. PopScope only governs
/// back navigation; a sheet's drag/barrier dismissal is route-level and still
/// pops the route directly, bypassing PopScope, so guarded sheets must be
/// shown with `isDismissible: false, enableDrag: false` and keep a visible
/// close control that calls maybePop.
class UnsavedChangesGuard extends StatelessWidget {
  final bool Function() hasChanges;
  final bool Function()? isBusy;
  final Widget child;

  const UnsavedChangesGuard({
    super.key,
    required this.hasChanges,
    this.isBusy,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Always route the attempt through the callback so it decides at pop
      // time, even for a field that never called setState.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // A save in flight must not be interrupted: prompting here would
        // put the guard's dialog on top, and the save's own pop would pop
        // the dialog instead of the sheet. Returning lets the save
        // complete and pop the sheet itself.
        if (isBusy?.call() == true) return;
        if (!hasChanges()) {
          Navigator.pop(context);
          return;
        }
        if (await confirmDiscardChanges(context) && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: child,
    );
  }
}

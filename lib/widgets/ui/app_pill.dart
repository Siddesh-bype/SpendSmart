import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/design.dart';
import '../../utils/theme.dart';

/// A selectable filter pill. Replaces the mix of `FilterChip`, `ChoiceChip`
/// and hand-rolled `Container`s that each picked their own radius and colors.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
    this.count,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final int? count;

  /// Accent for the selected state; defaults to the brand primary.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final accent = color ?? scheme.primary;
    final foreground = selected ? accent : scheme.muted;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.10) : scheme.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? accent : scheme.border,
            width: AppStroke.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final labelText = Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              );
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs + 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 16, color: foreground),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      // A pill inside a bounded run (Wrap, Row) must give the
                      // label room to ellipsize; inside an unbounded one
                      // (horizontal scroller) a Flexible would assert.
                      if (constraints.hasBoundedWidth)
                        Flexible(child: labelText)
                      else
                        labelText,
                      if (count != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          '$count',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

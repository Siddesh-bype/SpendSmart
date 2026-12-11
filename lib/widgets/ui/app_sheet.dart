import 'package:flutter/material.dart';

import '../../utils/design.dart';
import '../../utils/theme.dart';

/// The grabber at the top of a sheet. Purely decorative: guarded sheets turn
/// dragging off, so the handle is only shown by sheets that can be dragged.
class AppSheetGrabber extends StatelessWidget {
  const AppSheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(top: AppSpacing.sm),
        decoration: BoxDecoration(
          color: scheme.muted.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Sheet title block: title, optional one-line subtitle, and a close action.
///
/// One header for every sheet keeps the close target, spacing and title weight
/// identical, and gives guarded sheets a visible way out that is not a drag.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
    this.showGrabber = true,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.xl,
      AppSpacing.sm,
      AppSpacing.sm,
      AppSpacing.md,
    ),
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final bool showGrabber;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showGrabber) const AppSheetGrabber(),
        Padding(
          padding: padding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.ink,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
              if (onClose != null)
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Close',
                  icon: Icon(Icons.close_rounded, color: scheme.muted),
                ),
            ],
          ),
        ),
        Container(height: AppStroke.hairline, color: scheme.border),
      ],
    );
  }
}

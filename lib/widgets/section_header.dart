import 'package:flutter/material.dart';

import '../utils/design.dart';
import '../utils/theme.dart';
import 'shrink_text.dart';

/// A section title with optional subtitle and trailing action.
/// Replaces the repeated "bold Text + SizedBox" pattern across screens —
/// the trailing gap is baked in, so no SizedBox at the call site.
///
/// Usage:
/// ```dart
/// SectionHeader(
///   title: 'Recent Transactions',
///   action: TextButton(onPressed: _seeAll, child: const Text('See all')),
/// )
/// ```
///
/// Pass [onTap] to make the heading itself interactive (e.g. a collapsible
/// section); the action widget stays a separate hit target.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  final VoidCallback? onTap;

  /// Outer padding. Defaults to the trailing gap the call sites relied on.
  final EdgeInsetsGeometry padding;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.onTap,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.md),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One line at every text scale: a heading that wraps to two lines
        // pushes the section's content down and reads as a different weight
        // than its neighbours.
        ShrinkText(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.muted),
          ),
        ],
      ],
    );

    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: onTap == null
                ? heading
                : InkWell(
                    onTap: onTap,
                    borderRadius: AppRadius.smAll,
                    child: heading,
                  ),
          ),
          if (action != null) ...[
            const SizedBox(width: AppSpacing.sm),
            action!,
          ],
        ],
      ),
    );
  }
}

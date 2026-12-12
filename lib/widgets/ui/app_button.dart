import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/design.dart';
import '../../utils/theme.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

/// The one button shape in the app.
///
/// Wraps the Material buttons so existing widgets/tests keep working, but
/// applies the editorial rules in one place: 12dp radius, 48dp height, no
/// elevation, compact leading icon.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.expand = false,
    this.loading = false,
    this.height = 48,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool expand;
  final bool loading;
  final double height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final enabled = onPressed != null && !loading;
    final child = _ButtonLabel(
      label: label,
      icon: icon,
      loading: loading,
      color: _foreground(scheme),
    );
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, height)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: AppRadius.buttonAll),
      ),
      elevation: const WidgetStatePropertyAll(0),
    );

    final button = switch (variant) {
      AppButtonVariant.primary => ElevatedButton(
        onPressed: enabled ? onPressed : null,
        style: style,
        child: child,
      ),
      AppButtonVariant.secondary => OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: style.copyWith(
          side: WidgetStatePropertyAll(
            BorderSide(color: scheme.border, width: AppStroke.hairline),
          ),
          foregroundColor: WidgetStatePropertyAll(scheme.ink),
        ),
        child: child,
      ),
      AppButtonVariant.ghost => TextButton(
        onPressed: enabled ? onPressed : null,
        style: style,
        child: child,
      ),
      AppButtonVariant.danger => ElevatedButton(
        onPressed: enabled ? onPressed : null,
        style: style.copyWith(
          backgroundColor: WidgetStatePropertyAll(scheme.error),
          foregroundColor: WidgetStatePropertyAll(scheme.ctaText),
        ),
        child: child,
      ),
    };

    final wrapped = expand
        ? SizedBox(width: double.infinity, child: button)
        : button;
    if (semanticLabel == null) return wrapped;
    return Semantics(button: true, label: semanticLabel, child: wrapped);
  }

  Color _foreground(SchemeTheme scheme) => switch (variant) {
    AppButtonVariant.primary => scheme.ctaText,
    AppButtonVariant.secondary => scheme.ink,
    AppButtonVariant.ghost => scheme.primary,
    AppButtonVariant.danger => scheme.ctaText,
  };
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({
    required this.label,
    required this.icon,
    required this.loading,
    required this.color,
  });

  final String label;
  final IconData? icon;
  final bool loading;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2.2, color: color),
      );
    }
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: text),
      ],
    );
  }
}

/// A compact 44dp circular action, used in headers and card corners.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.tonal = false,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool tonal;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final tint = color ?? scheme.ink;
    final button = Material(
      color: tonal ? scheme.tint : Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onPressed!();
              },
        child: SizedBox(
          width: AppTapTarget.min,
          height: AppTapTarget.min,
          child: Icon(icon, size: 20, color: tint),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

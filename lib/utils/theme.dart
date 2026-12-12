import 'package:flutter/material.dart';
import 'constants.dart';
import 'design.dart';

class AppTheme {
  static ThemeData get lightTheme => _build(SchemeTheme.light);

  static ThemeData get darkTheme => _build(SchemeTheme.dark);

  static ThemeData _build(SchemeTheme tokens) {
    final isDark = tokens == SchemeTheme.dark;
    final textTheme = AppType.textTheme(
      onSurface: tokens.ink,
      muted: tokens.muted,
    );

    // Container ramp, derived from the tokens so light and dark stay in step.
    // Light climbs from paper to the pale-blue tint; dark climbs from the ink
    // base through the elevated panel to a lighter top layer.
    final surfaceLowest = isDark ? tokens.bg : tokens.surface;
    final surfaceLow = isDark
        ? tokens.surface
        : Color.alphaBlend(
            tokens.tint.withValues(alpha: 0.30),
            tokens.surface,
          );
    final surfaceContainer = isDark
        ? Color.alphaBlend(
            tokens.elevated.withValues(alpha: 0.45),
            tokens.surface,
          )
        : Color.alphaBlend(
            tokens.tint.withValues(alpha: 0.48),
            tokens.surface,
          );
    final surfaceHigh = isDark
        ? tokens.elevated
        : Color.alphaBlend(
            tokens.tint.withValues(alpha: 0.70),
            tokens.surface,
          );
    final surfaceHighest = isDark
        ? Color.alphaBlend(tokens.ink.withValues(alpha: 0.08), tokens.elevated)
        : tokens.elevated;

    // Selected-state container: pale tint on paper, a deep blue-grey panel in
    // dark mode (ink text on it clears 5.6:1).
    final containerFill = isDark
        ? Color.alphaBlend(
            tokens.primary.withValues(alpha: 0.22),
            tokens.elevated,
          )
        : tokens.tint;

    final scheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: tokens.primary,
      onPrimary: tokens.ctaText,
      primaryContainer: containerFill,
      onPrimaryContainer: tokens.ink,
      secondary: tokens.primary,
      onSecondary: tokens.ctaText,
      secondaryContainer: containerFill,
      onSecondaryContainer: tokens.ink,
      tertiary: tokens.success,
      onTertiary: tokens.ctaText,
      tertiaryContainer: Color.alphaBlend(
        tokens.success.withValues(alpha: 0.12),
        tokens.surface,
      ),
      onTertiaryContainer: tokens.ink,
      error: tokens.error,
      onError: tokens.ctaText,
      errorContainer: Color.alphaBlend(
        tokens.error.withValues(alpha: 0.12),
        tokens.surface,
      ),
      onErrorContainer: tokens.ink,
      surface: tokens.surface,
      onSurface: tokens.ink,
      surfaceDim: isDark ? tokens.bg : surfaceLow,
      surfaceBright: isDark ? surfaceHighest : tokens.surface,
      surfaceContainerLowest: surfaceLowest,
      surfaceContainerLow: surfaceLow,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHighest,
      onSurfaceVariant: tokens.muted,
      outline: tokens.border,
      outlineVariant: tokens.border,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: tokens.ink,
      onInverseSurface: isDark ? Scheme.lightInk : Scheme.darkInk,
      inversePrimary: isDark ? Scheme.lightPrimary : Scheme.lightTint,
      surfaceTint: Colors.transparent,
    );

    // Disabled pair: tint background with muted foreground. Both themes clear
    // 4.5:1 on their own tint now, so no bespoke colour is needed.
    final disabledForeground = tokens.muted;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      fontFamily: AppType.fontFamily,
      primaryColor: tokens.primary,
      scaffoldBackgroundColor: tokens.bg,
      colorScheme: scheme,
      textTheme: textTheme,
      iconTheme: IconThemeData(color: tokens.ink),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 56,
        foregroundColor: tokens.ink,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: tokens.ink,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tokens.ctaFill,
        foregroundColor: tokens.ctaText,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: tokens.elevated,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: tokens.ink),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
        side: BorderSide(color: tokens.border, width: AppStroke.hairline),
        labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        backgroundColor: tokens.surface,
        selectedColor: tokens.primary.withValues(alpha: isDark ? 0.22 : 0.10),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: textTheme.bodyMedium?.copyWith(color: tokens.muted),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.muted.withValues(alpha: 0.65),
        ),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(
          color: tokens.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: tokens.muted,
        suffixIconColor: tokens.muted,
        // Flat filled field: a paper-white slab with a hairline, swapping to a
        // single primary stroke on focus. Elevation and glow are gone.
        filled: true,
        fillColor: tokens.surface,
        border: OutlineInputBorder(
          borderRadius: AppRadius.fieldAll,
          borderSide: BorderSide(
            color: tokens.border,
            width: AppStroke.hairline,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldAll,
          borderSide: BorderSide(
            color: tokens.border,
            width: AppStroke.hairline,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldAll,
          borderSide: BorderSide(color: tokens.focus, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldAll,
          borderSide: BorderSide(color: tokens.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.fieldAll,
          borderSide: BorderSide(color: tokens.error, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md + 2,
        ),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(color: tokens.border, width: AppStroke.hairline),
        ),
        elevation: 0,
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.fieldAll),
        iconColor: tokens.muted,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall,
        leadingAndTrailingTextStyle: textTheme.labelMedium,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
      ),
      // Hairline rules: later phases build a "ledger rail" from these.
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: AppStroke.hairline,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xxl,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.cardAll),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.primary,
        linearTrackColor: tokens.border,
        linearMinHeight: 6,
        circularTrackColor: tokens.border,
        borderRadius: AppRadius.smAll,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: tokens.border, width: AppStroke.hairline),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.smAll),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? tokens.primary.withValues(alpha: isDark ? 0.22 : 0.10)
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? tokens.primary
                : tokens.muted,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.ctaFill,
          foregroundColor: tokens.ctaText,
          disabledBackgroundColor: tokens.tint,
          disabledForegroundColor: disabledForeground,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonAll),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.ctaFill,
          foregroundColor: tokens.ctaText,
          disabledBackgroundColor: tokens.tint,
          disabledForegroundColor: disabledForeground,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonAll),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.primary,
          disabledForegroundColor: disabledForeground,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonAll),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.ink,
          disabledForegroundColor: disabledForeground,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          side: BorderSide(color: tokens.border, width: AppStroke.hairline),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonAll),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? tokens.primary : tokens.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? tokens.primary.withValues(alpha: 0.4)
              : tokens.border,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: tokens.ink,
        unselectedLabelColor: tokens.muted,
        labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        indicatorColor: tokens.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: tokens.border,
        overlayColor: WidgetStatePropertyAll(
          tokens.primary.withValues(alpha: 0.08),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: tokens.surface,
        modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.32),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      ),
    );
  }
}

/// Per-brightness view onto [Scheme]. Legacy [AppColors] remains available for
/// callers that have not migrated; new display code should use these tokens.
class SchemeTheme {
  const SchemeTheme({
    required this.bg,
    required this.surface,
    required this.elevated,
    required this.tint,
    required this.ink,
    required this.muted,
    required this.border,
    required this.primary,
    required this.accent,
    required this.ctaFill,
    required this.ctaText,
    required this.success,
    required this.warning,
    required this.error,
    required this.categoryFood,
    required this.categoryTransport,
    required this.categoryShopping,
    required this.categoryHealth,
    required this.categoryEntertainment,
    required this.categoryBills,
    required this.categoryOther,
    required this.focus,
  });

  final Color bg, surface, elevated, tint, ink, muted, border, primary, accent;
  final Color ctaFill, ctaText;
  final Color success, warning, error;
  final Color categoryFood,
      categoryTransport,
      categoryShopping,
      categoryHealth,
      categoryEntertainment,
      categoryBills,
      categoryOther;
  final Color focus;

  /// Categories in the same order as [AppColors.categoryColors].
  List<Color> get categoryColors => [
    categoryFood,
    categoryTransport,
    categoryShopping,
    categoryHealth,
    categoryEntertainment,
    categoryBills,
    categoryOther,
  ];

  /// Contrast-safe foreground color for a user-picked custom category color
  /// when drawn on [bg] or [surface].
  Color readableOnSurface(Color c, {Color? on}) => on != null
      ? Scheme.readableOn(c, on)
      : Scheme.readableOn(Scheme.readableOn(c, bg), surface);

  static const dark = SchemeTheme(
    bg: Scheme.darkBg,
    surface: Scheme.darkSurface,
    elevated: Scheme.darkElevated,
    // Dark has no separate tint in the plan; elevated fills that role.
    tint: Scheme.darkElevated,
    ink: Scheme.darkInk,
    muted: Scheme.darkMuted,
    border: Scheme.darkBorder,
    primary: Scheme.darkPrimary,
    accent: Scheme.darkAccent,
    ctaFill: Scheme.darkCtaFill,
    ctaText: Scheme.darkCtaText,
    success: Scheme.darkSuccess,
    warning: Scheme.darkWarning,
    error: Scheme.darkError,
    categoryFood: Scheme.darkFood,
    categoryTransport: Scheme.darkTransport,
    categoryShopping: Scheme.darkShopping,
    categoryHealth: Scheme.darkHealth,
    categoryEntertainment: Scheme.darkEntertainment,
    categoryBills: Scheme.darkBills,
    categoryOther: Scheme.darkOther,
    focus: Scheme.darkFocus,
  );

  static const light = SchemeTheme(
    bg: Scheme.lightBg,
    surface: Scheme.lightSurface,
    elevated: Scheme.lightTint,
    tint: Scheme.lightTint,
    ink: Scheme.lightInk,
    muted: Scheme.lightMuted,
    border: Scheme.lightBorder,
    primary: Scheme.lightPrimary,
    accent: Scheme.lightAccent,
    ctaFill: Scheme.lightCtaFill,
    ctaText: Scheme.lightCtaText,
    success: Scheme.lightSuccess,
    warning: Scheme.lightWarning,
    error: Scheme.lightError,
    categoryFood: Scheme.lightFood,
    categoryTransport: Scheme.lightTransport,
    categoryShopping: Scheme.lightShopping,
    categoryHealth: Scheme.lightHealth,
    categoryEntertainment: Scheme.lightEntertainment,
    categoryBills: Scheme.lightBills,
    categoryOther: Scheme.lightOther,
    focus: Scheme.lightFocus,
  );

  static SchemeTheme of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

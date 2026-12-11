// FontFeature comes from dart:ui, re-exported by material.
import 'package:flutter/material.dart';

/// Design tokens. Screens should use these instead of raw literals.
///
/// Font size migration mapping (old hardcoded value -> token):
/// 9,10 -> micro · 11,12 -> caption · 13 -> label · 14,15 -> body ·
/// 16,17,18 -> headline · 20,22,24,26,28 -> title · 32,36 -> display

class AppSpacing {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
}

/// Enforces the 44dp minimum accessible touch target around compact controls.
class AppTapTarget extends StatelessWidget {
  static const double min = 44;

  final Widget child;
  final AlignmentGeometry alignment;

  const AppTapTarget({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: min, minHeight: min),
      child: Align(
        alignment: alignment,
        widthFactor: 1,
        heightFactor: 1,
        child: child,
      ),
    );
  }
}

class AppRadius {
  static const double sm = 8; // chips, progress bars
  static const double md = 14; // legacy cards/tiles
  static const double lg = 24; // hero, sheets
  static const double glass = 28; // glass cards, nav pill

  // Minimal-editorial component radii (shadcn-style: tighter than the old
  // rounded cards, so surfaces read as sheets of paper rather than bubbles).
  static const double card = 16;
  static const double sheet = 20;
  static const double field = 12;
  static const double button = 12;

  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get cardAll => BorderRadius.circular(card);
  static BorderRadius get fieldAll => BorderRadius.circular(field);
  static BorderRadius get buttonAll => BorderRadius.circular(button);
  static BorderRadius get sheetTop =>
      const BorderRadius.vertical(top: Radius.circular(sheet));
}

/// Hairline strokes used by flat surfaces. One place to tune the editorial
/// rule weight instead of scattering `width: 0.8` through screens.
class AppStroke {
  static const double hairline = 1;
}

class AppDuration {
  static const Duration base = Duration(milliseconds: 250);
}

/// Motion tokens that respect the platform's reduced-motion preference.
class AppMotion {
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  static Duration duration(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;

  static Curve curve(BuildContext context, Curve normal) =>
      reduced(context) ? Curves.linear : normal;
}

class AppElevation {
  static const double glassBlur = 20.0;
}

class AppType {
  /// Hook for a bundled face later; null = platform default.
  static const String? fontFamily = null;

  static const double display = 32,
      title = 22,
      headline = 17,
      body = 15,
      label = 13,
      caption = 11,
      micro = 10;

  /// Fixed-width digits so money columns stay aligned as values change.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextTheme textTheme({required Color onSurface, required Color muted}) {
    TextStyle s(
      double size,
      FontWeight weight,
      double height,
      double spacing,
      Color color,
    ) => TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: spacing,
      color: color,
    );

    final displayStyle = s(display, FontWeight.w700, 1.10, -0.5, onSurface);
    final titleStyle = s(title, FontWeight.w700, 1.20, -0.2, onSurface);
    // 1.30 leading: dense ledger UI, and it keeps compact phones off overflow.
    final bodyStyle = s(body, FontWeight.w400, 1.30, 0, onSurface);

    return TextTheme(
      displayLarge: displayStyle,
      displayMedium: displayStyle,
      displaySmall: displayStyle,
      headlineLarge: titleStyle,
      headlineMedium: titleStyle,
      headlineSmall: titleStyle,
      titleLarge: titleStyle,
      titleMedium: s(headline, FontWeight.w600, 1.25, -0.1, onSurface),
      titleSmall: s(body, FontWeight.w600, 1.30, 0, onSurface),
      bodyLarge: bodyStyle,
      bodyMedium: bodyStyle,
      bodySmall: s(label, FontWeight.w400, 1.30, 0, muted),
      labelLarge: s(label, FontWeight.w600, 1.30, 0.1, onSurface),
      labelMedium: s(caption, FontWeight.w500, 1.30, 0.2, muted),
      labelSmall: s(micro, FontWeight.w600, 1.20, 0.3, muted),
    );
  }
}

import 'package:flutter/material.dart';

/// One wording for "the user never set a monthly budget", shared by Home,
/// Insights and Budget. Each of those screens used to render a fabricated
/// figure (₹0, 85/100, 0% used) in this state.
const String noBudgetLabel = 'No budget set';

/// Category hues shared by the built-in category model and group avatars.
/// Screen theming lives in [Scheme] / [SchemeTheme] (see theme.dart).
///
/// Seven ocean-harmonised hues instead of the old terracotta/sky/cyan set:
/// the first three ride the brand blues, the rest are restrained ledger
/// tones. These are the *light* values (dark mode has its own set in
/// [Scheme]); every one is ≥4.5:1 on its own theme background, so the hue is
/// safe as text, not just as a mark.
class AppColors {
  static const Color food = Color(0xFFB4432B); // 5.25:1 on light paper
  static const Color transport = Color(0xFF0F4C75); // 8.58:1 — brand navy
  static const Color shopping = Color(0xFF1F7A8C); // 4.70:1 — brand teal
  static const Color health = Color(0xFF2F7D4F); // 4.76:1
  static const Color entertainment = Color(0xFFA15C07); // 4.90:1
  static const Color bills = Color(0xFF6A4C93); // 6.47:1
  static const Color other = Color(0xFF5A6B77); // 5.21:1

  static const List<Color> categoryColors = [
    food,
    transport,
    shopping,
    health,
    entertainment,
    bills,
    other,
  ];
}

/// The four-colour brand palette, split into light and dark themes.
///
/// Raw palette: ink `#1B262C`, deep blue `#0F4C75`, mid blue `#3282B8`,
/// pale blue `#BBE1FA`. Light mode is paper with navy ink; dark mode is the
/// ink itself as the base. `#3282B8` is a *mark* colour (bars, focus rings,
/// fills) — at 4.18:1 on white it is not safe as body text, so anything
/// textual resolves through [readableOn] first.
///
/// Contrast (WCAG, computed against each theme's own background):
/// - light ink 15.9:1 · light muted 6.74:1 · light primary 8.59:1
/// - dark ink 14.2:1 · dark muted 7.05:1 · dark primary 11.24:1
/// - light CTA text on primary 9.09:1; dark CTA text on fill 11.24:1
/// - Semantic trio, light vs #F5F9FC: success 5.05 · warning 5.60 · error 6.21
/// - Semantic trio, dark vs #1B262C: success 8.86 · warning 9.24 · error 5.58
/// - Category hues are per-theme; ratios listed on each value.
/// - `darkMuted` on the pale-blue tint (used for disabled controls) is 4.55:1,
///   so disabled text stays legible without a one-off colour.
class Scheme {
  // ---- Dark theme: the ink colour itself as the base ----
  static const Color darkBg = Color(0xFF1B262C);
  static const Color darkSurface = Color(0xFF223038);
  static const Color darkElevated = Color(0xFF2B3D48);
  static const Color darkInk = Color(0xFFE6F1F7); // 14.2:1 vs darkBg
  static const Color darkMuted = Color(0xFF9FB2BE); // 7.05:1 vs darkBg
  static const Color darkBorder = Color(0x1AE6F1F7); // ink @ ~10% alpha
  static const Color darkPrimary = Color(0xFFBBE1FA); // 11.24:1 vs darkBg
  static const Color darkAccent = Color(0xFF3282B8); // marks only, 3.2:1
  static const Color darkCtaFill = darkPrimary;
  static const Color darkCtaText = darkBg; // 11.24:1 on fill

  // Dark semantic trio (ratios in class doc)
  static const Color darkSuccess = Color(0xFF4ADE80);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkError = Color(0xFFF87171);

  // Dark category hues vs #1B262C
  static const Color darkFood = Color(0xFFF0907A); // 6.60:1
  static const Color darkTransport = Color(0xFF7FB6DA); // 7.06:1
  static const Color darkShopping = Color(0xFF5FC8D8); // 7.90:1
  static const Color darkHealth = Color(0xFF74D3A2); // 8.51:1
  static const Color darkEntertainment = Color(0xFFE8B25C); // 8.05:1
  static const Color darkBills = Color(0xFFB79BE6); // 6.50:1
  static const Color darkOther = Color(0xFFA9B9C3); // 7.66:1

  static const Color darkFocus = darkPrimary;

  // ---- Light theme: paper with navy ink ----
  static const Color lightBg = Color(0xFFF5F9FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightTint = Color(0xFFBBE1FA); // pale blue
  static const Color lightInk = Color(0xFF1B262C); // 15.9:1 vs lightBg
  static const Color lightPrimary = Color(0xFF0F4C75); // 8.59:1 vs lightBg
  static const Color lightAccent = Color(0xFF3282B8); // marks only, 3.95:1
  static const Color lightMuted = Color(0xFF4A5A66); // 6.74:1 vs lightBg
  static const Color lightBorder = Color(0x1A1B262C); // ink @ ~10% alpha
  static const Color lightCtaFill = lightPrimary;
  static const Color lightCtaText = Color(0xFFFFFFFF); // 9.09:1 on primary

  // Light semantic trio (ratios in class doc)
  static const Color lightSuccess = Color(0xFF1B7A4A);
  static const Color lightWarning = Color(0xFF8A5A00);
  static const Color lightError = Color(0xFFB42318);

  // Light category hues vs #F5F9FC
  static const Color lightFood = Color(0xFFB4432B); // 5.25:1
  static const Color lightTransport = Color(0xFF0F4C75); // 8.58:1
  static const Color lightShopping = Color(0xFF1F7A8C); // 4.70:1
  static const Color lightHealth = Color(0xFF2F7D4F); // 4.76:1
  static const Color lightEntertainment = Color(0xFFA15C07); // 4.90:1
  static const Color lightBills = Color(0xFF6A4C93); // 6.47:1
  static const Color lightOther = Color(0xFF5A6B77); // 5.21:1

  static const Color lightFocus = lightPrimary; // 8.59:1 vs lightBg

  /// Legible ink tone for glyphs drawn on top of a user-picked avatar
  /// color: deep ink on light fills, white on dark fills. (Dark ink would be
  /// prettier, but on the mid-dark category hues it caps out at 4.3:1 where
  /// white clears 4.5:1.)
  static Color onAvatar(Color c) {
    final opaque = c.withValues(alpha: 1.0);
    return _contrast(lightInk, opaque) >= _contrast(lightCtaText, opaque)
        ? lightInk
        : lightCtaText;
  }

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// Adjusts [color] along HSL lightness (preserving hue) until its WCAG
  /// contrast ratio against [bg] is at least [minContrast] (default 4.5:1).
  static Color readableOn(
    Color color,
    Color bg, {
    double minContrast = 4.5,
  }) {
    final opaque = color.withValues(alpha: 1.0);
    final composited = Color.alphaBlend(
      opaque.withValues(alpha: color.a),
      bg,
    );
    if (_contrast(composited, bg) >= minContrast) {
      return color;
    }
    final hsl = HSLColor.fromColor(composited);
    final bgIsLight = bg.computeLuminance() > 0.179;
    final step = bgIsLight ? -0.02 : 0.02;
    var lightness = hsl.lightness;
    for (var i = 0; i < 50; i++) {
      lightness = (lightness + step).clamp(0.0, 1.0);
      final candidate = hsl.withLightness(lightness).toColor();
      final blended = Color.alphaBlend(
        candidate.withValues(alpha: color.a),
        bg,
      );
      if (_contrast(blended, bg) >= minContrast) {
        return color.a == 1.0 ? candidate : candidate.withValues(alpha: color.a);
      }
      if (lightness == 0.0 || lightness == 1.0) break;
    }
    final fallback = bgIsLight ? lightInk : darkInk;
    return color.a == 1.0 ? fallback : fallback.withValues(alpha: color.a);
  }
}

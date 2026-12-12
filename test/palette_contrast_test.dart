import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/utils/constants.dart';
import 'package:spendsmart/utils/theme.dart';

/// The palette is a product decision that has been measured once. These tests
/// keep a future "small tweak" from quietly pushing a text colour below the
/// WCAG AA floor on the background it actually sits on.
double _ratio(Color fg, Color bg) {
  final a = fg.computeLuminance();
  final b = bg.computeLuminance();
  final hi = a > b ? a : b;
  final lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}

void _expectReadable(Color fg, Color bg, String label) {
  final ratio = _ratio(fg, bg);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: '$label is only ${ratio.toStringAsFixed(2)}:1',
  );
}

void main() {
  group('light theme', () {
    test('text roles clear AA on the paper background', () {
      _expectReadable(Scheme.lightInk, Scheme.lightBg, 'light ink');
      _expectReadable(Scheme.lightMuted, Scheme.lightBg, 'light muted');
      _expectReadable(Scheme.lightPrimary, Scheme.lightBg, 'light primary');
      _expectReadable(Scheme.lightSuccess, Scheme.lightBg, 'light success');
      _expectReadable(Scheme.lightWarning, Scheme.lightBg, 'light warning');
      _expectReadable(Scheme.lightError, Scheme.lightBg, 'light error');
    });

    test('CTA text is readable on the CTA fill', () {
      _expectReadable(
        Scheme.lightCtaText,
        Scheme.lightCtaFill,
        'light CTA text',
      );
    });

    test('disabled text is readable on its tint', () {
      _expectReadable(Scheme.lightMuted, Scheme.lightTint, 'light disabled');
    });

    test('every category hue is safe as text', () {
      final tokens = SchemeTheme.light;
      for (var i = 0; i < tokens.categoryColors.length; i++) {
        _expectReadable(
          tokens.categoryColors[i],
          Scheme.lightBg,
          'light category $i',
        );
      }
    });
  });

  group('dark theme', () {
    test('text roles clear AA on the ink background', () {
      _expectReadable(Scheme.darkInk, Scheme.darkBg, 'dark ink');
      _expectReadable(Scheme.darkMuted, Scheme.darkBg, 'dark muted');
      _expectReadable(Scheme.darkPrimary, Scheme.darkBg, 'dark primary');
      _expectReadable(Scheme.darkSuccess, Scheme.darkBg, 'dark success');
      _expectReadable(Scheme.darkWarning, Scheme.darkBg, 'dark warning');
      _expectReadable(Scheme.darkError, Scheme.darkBg, 'dark error');
    });

    test('CTA text is readable on the CTA fill', () {
      _expectReadable(Scheme.darkCtaText, Scheme.darkCtaFill, 'dark CTA text');
    });

    test('every category hue is safe as text', () {
      final tokens = SchemeTheme.dark;
      for (var i = 0; i < tokens.categoryColors.length; i++) {
        _expectReadable(
          tokens.categoryColors[i],
          Scheme.darkBg,
          'dark category $i',
        );
      }
    });
  });

  test('category hues stay distinct from one another', () {
    for (final tokens in [SchemeTheme.light, SchemeTheme.dark]) {
      expect(tokens.categoryColors.toSet().length, tokens.categoryColors.length);
    }
  });

  test('readableOn lifts a weak hue onto a tinted surface', () {
    // The pale-blue tint is where a raw category hue drops under AA.
    final lifted = Scheme.readableOn(Scheme.lightFood, Scheme.lightTint);
    expect(_ratio(lifted, Scheme.lightTint), greaterThanOrEqualTo(4.5));
  });

  test('onAvatar always returns a legible ink for category fills', () {
    for (final tokens in [SchemeTheme.light, SchemeTheme.dark]) {
      for (final c in tokens.categoryColors) {
        _expectReadable(Scheme.onAvatar(c), c, 'avatar ink');
      }
    }
  });
}

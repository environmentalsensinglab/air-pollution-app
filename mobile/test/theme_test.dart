import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/color_scales.dart';

void main() {
  const palettes = {'light': lightPalette, 'dark': darkPalette};

  palettes.forEach((name, p) {
    group('palette contrast ($name)', () {
      void atLeast(String what, Color a, Color b, double min) {
        expect(contrastRatio(a, b), greaterThanOrEqualTo(min),
            reason: '$what in $name: ${contrastRatio(a, b).toStringAsFixed(2)}:1');
      }

      test('body text is at least 4.5:1 on every surface', () {
        atLeast('ink on background', p.ink, p.background, 4.5);
        atLeast('ink on surface', p.ink, p.surface, 4.5);
        atLeast('ink on surfaceAlt', p.ink, p.surfaceAlt, 4.5);
        atLeast('ink on selected chip', p.ink, p.accentSoft, 4.5);
      });

      test('secondary text is at least 4.5:1', () {
        atLeast('muted on background', p.inkMuted, p.background, 4.5);
        atLeast('muted on surface', p.inkMuted, p.surface, 4.5);
        atLeast('muted on surfaceAlt', p.inkMuted, p.surfaceAlt, 4.5);
      });

      test('the accent works as text and as a button fill', () {
        atLeast('accent text on background', p.accent, p.background, 4.5);
        atLeast('accent text on surface', p.accent, p.surface, 4.5);
        atLeast('button label on accent', p.onAccent, p.accent, 4.5);
      });

      test('errors are readable', () {
        atLeast('error on background', p.error, p.background, 4.5);
        atLeast('error on surface', p.error, p.surface, 4.5);
      });

      test('backgrounds are never pure white or pure black', () {
        for (final c in [p.background, p.surface]) {
          expect(c.toARGB32() & 0xFFFFFF, isNot(0xFFFFFF));
          expect(c.toARGB32() & 0xFFFFFF, isNot(0x000000));
        }
      });
    });
  });

  test('the theme is flat: no elevation or shadows on common surfaces', () {
    for (final b in Brightness.values) {
      final t = buildTheme(b);
      expect(t.appBarTheme.elevation, 0);
      expect(t.cardTheme.elevation, 0);
      expect(t.floatingActionButtonTheme.elevation, 0);
      expect(t.bottomSheetTheme.elevation, 0);
      expect(t.dialogTheme.elevation, 0);
      expect(t.colorScheme.shadow, Colors.transparent);
    }
  });

  test('one small corner radius is used for chips, cards and inputs', () {
    final t = buildTheme(Brightness.light);
    RoundedRectangleBorder? shapeOf(ShapeBorder? s) => s is RoundedRectangleBorder ? s : null;
    expect(shapeOf(t.cardTheme.shape)!.borderRadius, kBorderRadius);
    expect(shapeOf(t.chipTheme.shape)!.borderRadius, kBorderRadius);
    expect(shapeOf(t.dialogTheme.shape)!.borderRadius, kBorderRadius);
    expect((t.inputDecorationTheme.border as OutlineInputBorder).borderRadius, kBorderRadius);
    expect(kRadius, lessThanOrEqualTo(4));
  });

  test('chips and segmented buttons show no checkmark icons', () {
    expect(buildTheme(Brightness.light).chipTheme.showCheckmark, isFalse);
  });

  test('the bundled typeface is the one the theme uses', () {
    expect(buildTheme(Brightness.light).textTheme.bodyMedium?.fontFamily, kFontFamily);
    expect(kFontFamily, 'Rubik');
    // The bundled fallbacks keep the web app from fetching fonts from Google.
    expect(buildTheme(Brightness.light).textTheme.bodyMedium?.fontFamilyFallback, kFontFamilyFallback);
  });
}

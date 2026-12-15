// The look of the app: palette, typeface and component shapes in one place.
//
// Principles:
//  - warm or cool neutral surfaces, never pure white or pure black;
//  - one deliberate accent color; the data colors (AQI, temperature, humidity)
//    are the only strong colors on screen;
//  - flat surfaces with hairline borders instead of shadows;
//  - one small corner radius (4) everywhere;
//  - a bundled typeface with real Hebrew, so nothing is fetched from a CDN.

import 'package:flutter/material.dart';

/// One corner radius for the whole app.
const double kRadius = 4.0;
const BorderRadius kBorderRadius = BorderRadius.all(Radius.circular(kRadius));

class Palette {
  const Palette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.inkMuted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.error,
  });

  /// Page background (not pure white).
  final Color background;

  /// Cards, sheets, dialogs, inputs.
  final Color surface;

  /// Slightly different surface for contrast between layers (headers, chips).
  final Color surfaceAlt;

  /// Main text.
  final Color ink;

  /// Secondary text; at least 4.5:1 on the background.
  final Color inkMuted;

  /// Hairline borders and dividers.
  final Color line;

  /// The one accent: buttons, selection, links.
  final Color accent;
  final Color onAccent;

  /// Fill of a selected chip or tab.
  final Color accentSoft;

  final Color error;
}

/// The app's light and dark palettes ("Notebook": warm paper, deep green from
/// the app icon) and its typeface (Rubik, bundled, with Latin and Hebrew).
const String kFontFamily = 'Rubik';

/// Bundled fonts for the few characters Rubik lacks (see pubspec.yaml), so
/// the web engine never fetches a fallback font from Google.
const List<String> kFontFamilyFallback = [
  'NotoSansMarks',
  'NotoSansMathArrows',
  'NotoSansSymbols2Shapes',
];

const Palette lightPalette = Palette(
  background: Color(0xFFF5F2EA),
  surface: Color(0xFFFBF9F4),
  surfaceAlt: Color(0xFFEAE5D8),
  ink: Color(0xFF1D2620),
  inkMuted: Color(0xFF566057),
  line: Color(0xFFD8D2C2),
  // The icon's green, one step deeper so it reads as text (4.5:1) on paper.
  accent: Color(0xFF107C59),
  onAccent: Color(0xFFFFFFFF),
  accentSoft: Color(0xFFD6E6DB),
  error: Color(0xFFB3261E),
);

// Dark mode keeps its borders quiet: hairlines only a little lighter than the
// surfaces, so panels read as one calm layer rather than boxed-in outlines.
const Palette darkPalette = Palette(
  background: Color(0xFF151A17),
  surface: Color(0xFF1C221E),
  surfaceAlt: Color(0xFF262E29),
  ink: Color(0xFFE7E9E3),
  inkMuted: Color(0xFFA6AEA5),
  line: Color(0xFF2B332E),
  accent: Color(0xFF4FB48C),
  onAccent: Color(0xFF07130E),
  accentSoft: Color(0xFF244235),
  error: Color(0xFFF2B8B5),
);

// ---------------------------------------------------------------------------
// Theme
// ---------------------------------------------------------------------------

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? lightPalette : darkPalette;
  final dark = brightness == Brightness.dark;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.ink,
    secondary: p.accent,
    onSecondary: p.onAccent,
    secondaryContainer: p.accentSoft,
    onSecondaryContainer: p.ink,
    tertiary: p.accent,
    onTertiary: p.onAccent,
    error: p.error,
    onError: dark ? const Color(0xFF410E0B) : Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    onSurfaceVariant: p.inkMuted,
    outline: p.inkMuted,
    outlineVariant: p.line,
    surfaceContainerLowest: p.background,
    surfaceContainerLow: p.background,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surfaceAlt,
    surfaceContainerHighest: p.surfaceAlt,
    inverseSurface: p.ink,
    onInverseSurface: p.background,
    inversePrimary: p.accentSoft,
    shadow: Colors.transparent,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  final hairline = BorderSide(color: p.line, width: 1);
  const shape = RoundedRectangleBorder(borderRadius: kBorderRadius);
  final outlined = RoundedRectangleBorder(borderRadius: kBorderRadius, side: hairline);

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFamilyFallback,
    // Material draws ink splashes and hover tints; keep them quiet.
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
  );

  final text = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);

  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
    dividerColor: p.line,
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: p.ink),
      // A hairline instead of a shadow.
      shape: Border(bottom: hairline),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: outlined,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: p.accentSoft,
      disabledColor: p.surfaceAlt,
      side: hairline,
      shape: shape,
      showCheckmark: false,
      labelStyle: text.labelLarge?.copyWith(color: p.ink),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: p.ink),
      elevation: 0,
      pressElevation: 0,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(shape),
        side: WidgetStatePropertyAll(hairline),
        backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.accentSoft : Colors.transparent),
        foregroundColor: WidgetStatePropertyAll(p.ink),
      ),
      selectedIcon: const SizedBox.shrink(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        shape: shape,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.accent, shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        side: hairline,
        shape: shape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: p.ink, shape: shape),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: outlined,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: OutlineInputBorder(borderRadius: kBorderRadius, borderSide: hairline),
      enabledBorder: OutlineInputBorder(borderRadius: kBorderRadius, borderSide: hairline),
      focusedBorder: OutlineInputBorder(
          borderRadius: kBorderRadius, borderSide: BorderSide(color: p.accent, width: 2)),
      errorBorder: OutlineInputBorder(
          borderRadius: kBorderRadius, borderSide: BorderSide(color: p.error)),
      focusedErrorBorder: OutlineInputBorder(
          borderRadius: kBorderRadius, borderSide: BorderSide(color: p.error, width: 2)),
      // Explicit, so a hovered field with an error keeps a readable label.
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.error)
                ? p.error
                : states.contains(WidgetState.focused)
                    ? p.accent
                    : p.inkMuted,
          )),
      hintStyle: TextStyle(color: p.inkMuted),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: p.surface,
      selectedItemColor: p.accent,
      unselectedItemColor: p.inkMuted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      showUnselectedLabels: true,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(kRadius)),
        side: hairline,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: outlined,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: outlined,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.surface,
      shape: outlined,
    ),
    dataTableTheme: DataTableThemeData(
      headingTextStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, color: p.ink),
      dataTextStyle: text.bodyMedium?.copyWith(
        color: p.ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      dividerThickness: 1,
      headingRowColor: WidgetStatePropertyAll(p.surfaceAlt),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.inkMuted,
      shape: shape,
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: p.inkMuted,
      collapsedIconColor: p.inkMuted,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: p.ink, borderRadius: kBorderRadius),
      textStyle: TextStyle(color: p.background, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: outlined,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(outlined),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.accent,
      linearTrackColor: p.line,
    ),
  );
}

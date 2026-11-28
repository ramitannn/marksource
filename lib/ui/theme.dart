import 'package:material_ui/material_ui.dart';

/// Neutral grey-dark palette. Three surface steps get lighter towards the
/// reading pane; one ochre accent is reserved for selection, focus, primary
/// actions and link reasons.
abstract final class Palette {
  static const rail = Color(0xFF1E1F22); // sidebar
  static const surface = Color(0xFF25262A); // lists and pages
  static const paper = Color(0xFF2B2C31); // reading pane
  static const raised = Color(0xFF34363B); // pills, tooltips
  static const border = Color(0xFF3A3C42);
  static const hover = Color(0x0FFFFFFF);
  static const selected = Color(0x1AFFFFFF);
  static const text = Color(0xFFE6E6E8);
  static const muted = Color(0xFF9B9CA2);
  static const faint = Color(0xFF7C7E85);
  static const accent = Color(0xFFD2B072);
}

/// Serif for what you read and write; system sans for the interface.
abstract final class TextStyles {
  static const _serif = 'Georgia';
  static const _serifFallback = [
    'Cambria',
    'Noto Serif',
    'DejaVu Serif',
    'Liberation Serif',
  ];

  static const reading = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 17,
    height: 1.65,
    color: Palette.text,
  );

  static const noteTitle = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 26,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: Palette.text,
  );

  static const reason = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 16,
    height: 1.45,
    fontStyle: FontStyle.italic,
    color: Palette.text,
  );

  static const pageTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: Palette.text,
  );
  static const groupLabel = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: Palette.muted,
  );
  static const body = TextStyle(
    fontSize: 13,
    color: Palette.muted,
    height: 1.4,
  );
  static const meta = TextStyle(fontSize: 12, color: Palette.faint);
}

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Palette.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: Palette.accent,
        onPrimary: Palette.rail,
        surface: Palette.surface,
        onSurface: Palette.text,
        outline: Palette.border,
        outlineVariant: Palette.border,
      );
  final base = ThemeData(colorScheme: scheme);
  final radius = BorderRadius.circular(8);

  return base.copyWith(
    scaffoldBackgroundColor: Palette.surface,
    dividerColor: Palette.border,
    textTheme: base.textTheme.apply(
      bodyColor: Palette.text,
      displayColor: Palette.text,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Palette.accent,
      selectionColor: Palette.accent.withValues(alpha: 0.3),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.paper,
      hintStyle: const TextStyle(color: Palette.faint),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Palette.accent),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      textStyle: const TextStyle(color: Palette.text, fontSize: 12),
      decoration: BoxDecoration(
        color: Palette.raised,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Palette.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.rail,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Palette.muted,
        hoverColor: Palette.hover,
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: Palette.surface,
      side: BorderSide(color: Palette.border),
      labelStyle: TextStyle(color: Palette.muted, fontSize: 12),
      padding: EdgeInsets.symmetric(horizontal: 4),
    ),
    // Menus: neutral grey with a border. The default mixes the gold accent
    // into the surface, which read as yellow.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(Palette.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: const WidgetStatePropertyAll(Colors.black),
        elevation: const WidgetStatePropertyAll(8),
        side: const WidgetStatePropertyAll(BorderSide(color: Palette.border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        foregroundColor: Palette.text,
        iconColor: Palette.muted,
        overlayColor: Palette.text,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        textStyle: const TextStyle(fontSize: 13.5),
      ),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Palette.border),
      thickness: WidgetStatePropertyAll(6),
      radius: Radius.circular(3),
    ),
  );
}

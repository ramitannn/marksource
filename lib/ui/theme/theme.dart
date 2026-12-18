import 'package:material_ui/material_ui.dart';

/// One colour theme: three surface steps towards the reading pane, text in
/// three strengths, and one accent reserved for selection, focus, primary
/// actions and link reasons.
class AppTheme {
  const AppTheme({
    required this.id,
    required this.name,
    required this.brightness,
    required this.rail,
    required this.surface,
    required this.paper,
    required this.raised,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.danger,
    required this.warning,
    required this.math,
    this.fonts,
    this.line,
  });

  /// Interface and text fonts the theme is designed around, or null for
  /// any. Picking the theme sets them (visibly, in the font settings);
  /// leaving it restores the defaults if they were not changed meanwhile.
  final (String interface, String text)? fonts;

  final String id;
  final String name;
  final Brightness brightness;
  final Color rail; // sidebar, title bar
  final Color surface; // lists and pages
  final Color paper; // reading pane, fields
  final Color raised; // pills, menus, tooltips
  final Color border;
  final Color text;
  final Color muted;
  final Color faint;
  final Color accent;
  final Color danger; // errors, refusals
  final Color warning; // weak hooks, costly entries
  final Color math; // LaTeX while it is typed

  /// Hairline rules between panes and around cards, or null for a blend
  /// of [border] into [surface]. High-contrast themes keep the full border,
  /// since their rail and surface are too close to separate panes.
  final Color? line;

  bool get isDark => brightness == Brightness.dark;

  static const ink = AppTheme(
    id: 'ink',
    name: 'Ink',
    brightness: Brightness.dark,
    rail: Color(0xFF1D1E21),
    surface: Color(0xFF1D1E21),
    paper: Color(0xFF1D1E21),
    raised: Color(0xFF2A2B2F),
    border: Color(0xFF35373C),
    text: Color(0xFFE8E8E6),
    muted: Color(0xFF9A9B9F),
    faint: Color(0xFF75767B),
    accent: Color(0xFFD9B26A),
    danger: Color(0xFFE08A7A),
    warning: Color(0xFFE5C07B),
    math: Color(0xFF8CC8C0),
    line: Color(0xFF2C2D31),
  );

  static const grey = AppTheme(
    id: 'grey',
    name: 'Grey',
    brightness: Brightness.dark,
    rail: Color(0xFF1E1F22),
    surface: Color(0xFF25262A),
    paper: Color(0xFF2B2C31),
    raised: Color(0xFF34363B),
    border: Color(0xFF3A3C42),
    text: Color(0xFFE6E6E8),
    muted: Color(0xFF9B9CA2),
    faint: Color(0xFF7C7E85),
    accent: Color(0xFFD2B072),
    danger: Color(0xFFE08A7A),
    warning: Color(0xFFE5C07B),
    math: Color(0xFF8CC8C0),
  );

  static const midnight = AppTheme(
    id: 'midnight',
    name: 'Midnight',
    brightness: Brightness.dark,
    rail: Color(0xFF0D0E10),
    surface: Color(0xFF131417),
    paper: Color(0xFF18191D),
    raised: Color(0xFF23252A),
    border: Color(0xFF2B2D33),
    text: Color(0xFFE4E5E9),
    muted: Color(0xFF9597A0),
    faint: Color(0xFF73757E),
    accent: Color(0xFF82AAF0),
    danger: Color(0xFFE5897C),
    warning: Color(0xFFE2BE78),
    math: Color(0xFF8CC8C0),
  );

  static const slate = AppTheme(
    id: 'slate',
    name: 'Slate',
    brightness: Brightness.dark,
    rail: Color(0xFF1C212B),
    surface: Color(0xFF222833),
    paper: Color(0xFF29303C),
    raised: Color(0xFF333B49),
    border: Color(0xFF3A4352),
    text: Color(0xFFE3E7EE),
    muted: Color(0xFF99A2B2),
    faint: Color(0xFF788193),
    accent: Color(0xFF7DBBC9),
    danger: Color(0xFFE08A86),
    warning: Color(0xFFE2C07E),
    math: Color(0xFFA8C99A),
  );

  static const ember = AppTheme(
    id: 'ember',
    name: 'Ember',
    brightness: Brightness.dark,
    rail: Color(0xFF1F1C19),
    surface: Color(0xFF26221E),
    paper: Color(0xFF2D2824),
    raised: Color(0xFF38322C),
    border: Color(0xFF423B34),
    text: Color(0xFFECE4D8),
    muted: Color(0xFFA89E90),
    faint: Color(0xFF857B6E),
    accent: Color(0xFFDB9F62),
    danger: Color(0xFFE38A78),
    warning: Color(0xFFE3C27A),
    math: Color(0xFF9CC4B6),
  );

  /// The default, in the manner of macOS (user decision, December 2026):
  /// neutral greys, a sidebar a step darker than the page (standing in for
  /// translucency), white reading pane and cards, one system-style blue.
  static const paperLight = AppTheme(
    id: 'paper',
    name: 'Paper',
    brightness: Brightness.light,
    rail: Color(0xFFEBEBED),
    surface: Color(0xFFF5F5F7),
    paper: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFD2D2D7),
    text: Color(0xFF1D1D1F),
    muted: Color(0xFF6E6E73),
    faint: Color(0xFF86868B),
    accent: Color(0xFF0071E3),
    danger: Color(0xFFC9302C),
    warning: Color(0xFF9A5B00),
    math: Color(0xFF2B7569),
    line: Color(0xFFE3E3E8),
  );

  static const daylight = AppTheme(
    id: 'daylight',
    name: 'Daylight',
    brightness: Brightness.light,
    rail: Color(0xFFE7E6E2),
    surface: Color(0xFFF1F0EC),
    paper: Color(0xFFFBFAF7),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFD6D4CD),
    text: Color(0xFF222328),
    muted: Color(0xFF5C5E66),
    faint: Color(0xFF7E8088),
    accent: Color(0xFF9C6F22),
    danger: Color(0xFFB2463A),
    warning: Color(0xFF94650A),
    math: Color(0xFF2B7569),
  );

  static const fjord = AppTheme(
    id: 'fjord',
    name: 'Fjord',
    brightness: Brightness.dark,
    rail: Color(0xFF242933),
    surface: Color(0xFF2A303B),
    paper: Color(0xFF2F3541),
    raised: Color(0xFF3A4150),
    border: Color(0xFF434C5C),
    text: Color(0xFFE5E9F0),
    muted: Color(0xFFA3ACBC),
    faint: Color(0xFF7F889A),
    accent: Color(0xFF88C0D0),
    danger: Color(0xFFE0868C),
    warning: Color(0xFFEBCB8B),
    math: Color(0xFFA3BE8C),
  );

  static const forest = AppTheme(
    id: 'forest',
    name: 'Forest',
    brightness: Brightness.dark,
    rail: Color(0xFF1A1F1C),
    surface: Color(0xFF202622),
    paper: Color(0xFF262D28),
    raised: Color(0xFF303932),
    border: Color(0xFF39433B),
    text: Color(0xFFE3E8E2),
    muted: Color(0xFF9DA89D),
    faint: Color(0xFF7A857B),
    accent: Color(0xFF8FC28A),
    danger: Color(0xFFE0897C),
    warning: Color(0xFFE0C27A),
    math: Color(0xFF8CC0C8),
  );

  static const plum = AppTheme(
    id: 'plum',
    name: 'Plum',
    brightness: Brightness.dark,
    rail: Color(0xFF1F1B24),
    surface: Color(0xFF25202B),
    paper: Color(0xFF2B2532),
    raised: Color(0xFF362F3E),
    border: Color(0xFF3F3748),
    text: Color(0xFFEAE4EF),
    muted: Color(0xFFA79EB0),
    faint: Color(0xFF83798E),
    accent: Color(0xFFC79BE0),
    danger: Color(0xFFE48C8C),
    warning: Color(0xFFE3C07E),
    math: Color(0xFF8CC8C0),
  );

  static const contrast = AppTheme(
    id: 'contrast',
    name: 'Contrast',
    brightness: Brightness.dark,
    rail: Color(0xFF000000),
    surface: Color(0xFF0A0A0A),
    paper: Color(0xFF111111),
    raised: Color(0xFF1E1E1E),
    border: Color(0xFF5A5A5A),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFFD0D0D0),
    faint: Color(0xFFABABAB),
    accent: Color(0xFFFFD166),
    danger: Color(0xFFFF7B72),
    warning: Color(0xFFF2CC60),
    math: Color(0xFF7FDBCA),
    line: Color(0xFF5A5A5A),
  );

  /// A terminal look: pure black, phosphor green, monospace throughout.
  static const terminal = AppTheme(
    id: 'terminal',
    name: 'Terminal',
    brightness: Brightness.dark,
    rail: Color(0xFF000000),
    surface: Color(0xFF000000),
    paper: Color(0xFF040904),
    raised: Color(0xFF0A170A),
    border: Color(0xFF155215),
    text: Color(0xFF4ADE4A),
    muted: Color(0xFF34A834),
    faint: Color(0xFF2A8A2A),
    accent: Color(0xFF22C522),
    danger: Color(0xFFFF5F56),
    warning: Color(0xFFE8D44D),
    math: Color(0xFF7CF0C0),
    line: Color(0xFF155215),
    fonts: ('Consolas', 'Consolas'),
  );

  static const parchment = AppTheme(
    id: 'parchment',
    name: 'Parchment',
    brightness: Brightness.light,
    rail: Color(0xFFEAE2D3),
    surface: Color(0xFFF2EBDD),
    paper: Color(0xFFFAF5EA),
    raised: Color(0xFFFFFDF7),
    border: Color(0xFFD9CEB8),
    text: Color(0xFF2E2A24),
    muted: Color(0xFF655D50),
    faint: Color(0xFF7D7466),
    accent: Color(0xFF8A5A2B),
    danger: Color(0xFFA8432F),
    warning: Color(0xFF8C6209),
    math: Color(0xFF2E6E62),
  );

  static const mist = AppTheme(
    id: 'mist',
    name: 'Mist',
    brightness: Brightness.light,
    rail: Color(0xFFE3E7EC),
    surface: Color(0xFFEEF1F5),
    paper: Color(0xFFF9FAFC),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFCDD3DC),
    text: Color(0xFF1F2430),
    muted: Color(0xFF556070),
    faint: Color(0xFF717C8D),
    accent: Color(0xFF2F6FB0),
    danger: Color(0xFFB03A3A),
    warning: Color(0xFF8A6408),
    math: Color(0xFF2B7569),
  );

  /// Dark themes first, then the light ones.
  static const all = [
    ink,
    grey,
    midnight,
    slate,
    ember,
    fjord,
    forest,
    plum,
    contrast,
    terminal,
    paperLight,
    daylight,
    parchment,
    mist,
  ];

  static AppTheme byId(String? id) =>
      all.where((t) => t.id == id).firstOrNull ?? paperLight;
}

/// The colours in use. Read at build time, so a theme change shows when the
/// tree rebuilds (`MarksourceApp` rebuilds everything on a change). Keep these
/// out of cached top-level values; anything that caches drawn colours
/// checks [version].
abstract final class Palette {
  static AppTheme _theme = AppTheme.paperLight;
  static Color? _accent;

  /// Bumped on every change.
  static int version = 0;

  static AppTheme get theme => _theme;

  /// The accent chosen in Settings, or null for the theme's own.
  static Color? get customAccent => _accent;

  static void apply(AppTheme theme, {Color? accent}) {
    if (theme == _theme && accent == _accent) return;
    _theme = theme;
    _accent = accent;
    version++;
  }

  static bool get isDark => _theme.isDark;
  static Brightness get brightness => _theme.brightness;
  static Color get rail => _theme.rail;
  static Color get surface => _theme.surface;
  static Color get paper => _theme.paper;
  static Color get raised => _theme.raised;
  static Color get border => _theme.border;
  static Color get text => _theme.text;
  static Color get muted => _theme.muted;
  static Color get faint => _theme.faint;
  static Color get accent => _accent ?? _theme.accent;
  static Color get danger => _theme.danger;
  static Color get warning => _theme.warning;
  static Color get math => _theme.math;

  /// The quiet rule: pane seams, card outlines, dividers. [border] stays for
  /// what must read at a glance (tables, swatch rings, an idle field).
  static Color get line =>
      _theme.line ?? Color.lerp(_theme.border, _theme.surface, 0.45)!;

  /// Dimming behind dialogs, the tour and the drop target.
  static Color get scrim =>
      isDark ? const Color(0x99000000) : const Color(0x59000000);

  /// Background washes: white on dark themes, black on light ones.
  static Color get hover =>
      isDark ? const Color(0x0FFFFFFF) : const Color(0x0D000000);
  static Color get selected =>
      isDark ? const Color(0x1AFFFFFF) : const Color(0x14000000);

  /// Text and icons on an accent fill (primary buttons, badges): dark or
  /// white, whichever reads on the accent in use.
  static Color get onAccent =>
      accent.computeLuminance() > 0.35 ? const Color(0xFF1E1F22) : Colors.white;

  /// Background of a banner that reports a problem.
  static Color get dangerSurface =>
      Color.alphaBlend(danger.withValues(alpha: isDark ? 0.22 : 0.14), surface);
}

/// Corner radii, soft in the manner of macOS. Three steps only: tags and
/// small controls, buttons, fields and menus, then cards and dialogs. Pills
/// use `StadiumBorder`.
abstract final class Radii {
  static const double small = 6;
  static const double medium = 8;
  static const double large = 12;
}

/// The interface type scale. Every font size outside [TextStyles] picks one
/// of these, so screens share one rhythm instead of near-miss sizes.
abstract final class TextSize {
  /// Badges, counts, hints in the margin.
  static const double tiny = 11;

  /// Dates, captions, secondary lines.
  static const double meta = 12;

  /// Lists, menus, buttons, body copy of the interface.
  static const double ui = 13;

  /// Emphasised interface text: section heads, citation lines.
  static const double large = 14;

  /// Lead lines in dialogs and the tour.
  static const double lead = 16;
}

/// The fonts in use, chosen in Settings > Display > Fonts. Like [Palette],
/// read at build time and applied by `MarksourceApp`; a change bumps
/// [Palette.version] so cached styles are rebuilt.
abstract final class Fonts {
  /// Interface font; empty means the system's: Segoe UI Variable on
  /// Windows 11 (the nearest to Apple's SF, which may not be bundled),
  /// else Segoe UI ([systemInterface]).
  static String interface = '';

  /// What you read and write.
  static String text = defaultText;

  /// Code, LaTeX source and the index line.
  static String code = defaultCode;

  static const systemInterface = ['Segoe UI Variable Text', 'Segoe UI'];

  /// The interface font in use: the chosen one, else the system's.
  static String get interfaceFamily =>
      interface.isEmpty ? systemInterface.first : interface;

  static const defaultText = 'Georgia';
  static const defaultCode = 'Consolas';

  /// Fonts that ship with Windows, so every choice works without an
  /// install. (font family, label)
  static const interfaceChoices = [
    ('', 'System default'),
    ('Segoe UI', 'Segoe UI'),
    ('Arial', 'Arial'),
    ('Calibri', 'Calibri'),
    ('Verdana', 'Verdana'),
    ('Tahoma', 'Tahoma'),
    ('Trebuchet MS', 'Trebuchet MS'),
    ('Georgia', 'Georgia'),
    ('Consolas', 'Consolas (mono)'),
  ];

  static const textChoices = [
    ('Georgia', 'Georgia'),
    ('Cambria', 'Cambria'),
    ('Constantia', 'Constantia'),
    ('Palatino Linotype', 'Palatino'),
    ('Book Antiqua', 'Book Antiqua'),
    ('Times New Roman', 'Times New Roman'),
    ('Segoe UI', 'Segoe UI (sans)'),
    ('Calibri', 'Calibri (sans)'),
    ('Verdana', 'Verdana (sans)'),
    ('Consolas', 'Consolas (mono)'),
  ];

  static const codeChoices = [
    ('Consolas', 'Consolas'),
    ('Cascadia Mono', 'Cascadia Mono'),
    ('Lucida Console', 'Lucida Console'),
    ('Courier New', 'Courier New'),
  ];
}

/// Serif for what you read and write; system sans for the interface.
abstract final class TextStyles {
  static String get _serif => Fonts.text;
  static const _serifFallback = [
    'Georgia',
    'Cambria',
    'Noto Serif',
    'DejaVu Serif',
    'Liberation Serif',
  ];

  /// Monospaced: code, LaTeX source, the AI index line.
  static String get mono => Fonts.code;
  static const monoFallback = [
    'Consolas',
    'Menlo',
    'DejaVu Sans Mono',
    'Liberation Mono',
  ];

  static TextStyle get reading => TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 17,
    height: 1.65,
    color: Palette.text,
  );

  static TextStyle get noteTitle => TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 32,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: Palette.text,
  );

  static TextStyle get reason => TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 16,
    height: 1.45,
    fontStyle: FontStyle.italic,
    color: Palette.text,
  );

  /// Page headings stay in the interface face: the reading face runs wider
  /// and truncated "Permanent n..." in a narrow list pane.
  /// Large and bold with tight tracking, as Apple's large titles.
  static TextStyle get pageTitle => TextStyle(
    fontSize: 24,
    height: 1.2,
    letterSpacing: -0.3,
    fontWeight: FontWeight.w700,
    color: Palette.text,
  );
  static TextStyle get groupLabel => TextStyle(
    fontSize: TextSize.meta,
    letterSpacing: 0.2,
    fontWeight: FontWeight.w600,
    color: Palette.muted,
  );
  static TextStyle get body =>
      TextStyle(fontSize: TextSize.ui, color: Palette.muted, height: 1.4);

  /// The interface face at interface size. Start any component textStyle
  /// (button, segment, menu) from this: a component's own textStyle
  /// replaces the text theme, so a bare TextStyle drops the font.
  static TextStyle get ui => TextStyle(
    fontFamily: Fonts.interfaceFamily,
    fontFamilyFallback: Fonts.systemInterface.skip(1).toList(),
    fontSize: TextSize.ui,
  );

  static TextStyle get meta =>
      TextStyle(fontSize: TextSize.meta, color: Palette.faint);
}

/// [ms] long, or no time at all when animations are off (Settings >
/// Display > Animations, applied as `MediaQuery.disableAnimations`).
Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Palette.accent,
        brightness: Palette.brightness,
      ).copyWith(
        primary: Palette.accent,
        onPrimary: Palette.onAccent,
        surface: Palette.surface,
        onSurface: Palette.text,
        outline: Palette.border,
        outlineVariant: Palette.line,
      );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: Fonts.interfaceFamily,
    fontFamilyFallback: Fonts.systemInterface.skip(1).toList(),
  );
  // Component textStyles replace the text theme; see [TextStyles.ui].
  TextStyle ui({double size = TextSize.ui, FontWeight? weight, Color? color}) =>
      TextStyles.ui.copyWith(fontSize: size, fontWeight: weight, color: color);
  final radius = BorderRadius.circular(Radii.medium);
  final hairline = BorderSide(color: Palette.line);
  final card = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Radii.large),
    side: hairline,
  );

  return base.copyWith(
    // No ink ripple: it is a touch-screen effect that trails the pointer on
    // desktop. Hover and pressed shading still show.
    splashFactory: NoSplash.splashFactory,
    scaffoldBackgroundColor: Palette.surface,
    dividerColor: Palette.line,
    dividerTheme: DividerThemeData(color: Palette.line, thickness: 1),
    textTheme: base.textTheme.apply(
      bodyColor: Palette.text,
      displayColor: Palette.text,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Palette.accent,
      selectionColor: Palette.accent.withValues(alpha: 0.3),
    ),
    // Fields: paper with a hairline; the accent marks only the one in use.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.paper,
      hintStyle: TextStyle(color: Palette.faint),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: Palette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: Palette.accent),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      textStyle: ui(size: TextSize.meta, color: Palette.text),
      decoration: BoxDecoration(
        color: Palette.raised,
        borderRadius: BorderRadius.circular(Radii.small),
        border: Border.all(color: Palette.line),
      ),
    ),
    // One solid button per screen at most: the accent is for the main step.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.onAccent,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: ui(weight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.text,
        side: hairline,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: ui(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: ui(),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Palette.muted,
        hoverColor: Palette.hover,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Palette.surface,
      side: hairline,
      labelStyle: ui(size: TextSize.meta, color: Palette.muted),
      padding: EdgeInsets.symmetric(horizontal: 4),
    ),
    // Dialogs: a sheet of paper. Without this, those that set no colour
    // get Material's accent-tinted surface.
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: card,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Palette.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: radius, side: hairline),
      textStyle: ui(color: Palette.text),
    ),
    // Menus: neutral, a hairline and a low shadow. The default mixes the
    // accent into the surface, which read as yellow.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Palette.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(
          Colors.black.withValues(alpha: Palette.isDark ? 0.6 : 0.25),
        ),
        elevation: const WidgetStatePropertyAll(3),
        side: WidgetStatePropertyAll(hairline),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 4),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        foregroundColor: Palette.text,
        iconColor: Palette.muted,
        overlayColor: Palette.text,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        textStyle: ui(),
      ),
    ),
    // Thin and quiet until the pointer is near.
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged)
            ? Palette.faint
            : Palette.border,
      ),
      thickness: WidgetStatePropertyAll(5),
      radius: Radius.circular(Radii.small),
    ),
  );
}

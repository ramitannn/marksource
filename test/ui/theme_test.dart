import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/settings/settings_page.dart' show pickTheme;
import 'package:material_ui/material_ui.dart';

Future<AppState> _pump(WidgetTester tester, {Vault? vault}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(vault ?? Vault());
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

/// The sidebar's background, which is a const-free Container reading
/// Palette.rail at build time.
Color? _sidebarColour(WidgetTester tester) => tester
    .widgetList<Container>(find.byType(Container))
    .map((c) => c.color ?? (c.decoration as BoxDecoration?)?.color)
    .firstWhere((c) => c == Palette.rail, orElse: () => null);

void main() {
  testWidgets('Settings: pick a theme and an accent, applied at once', (
    tester,
  ) async {
    final state = await _pump(tester);
    expect(Palette.theme, AppTheme.paperLight);
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-display')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('setting-theme-daylight')));
    await tester.pumpAndSettle();
    expect(state.themeId, 'daylight');
    expect(Palette.isDark, isFalse);
    expect(_sidebarColour(tester), AppTheme.daylight.rail);
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );

    // Accent: a swatch overrides the theme's, Theme default clears it.
    await tester.tap(find.byKey(const Key('setting-accent')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-blue')));
    await tester.pumpAndSettle();
    expect(state.accent, 0x61AFEF);
    expect(Palette.accent, const Color(0xFF61AFEF));
    await tester.tap(find.byKey(const Key('setting-accent')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-none')));
    await tester.pumpAndSettle();
    expect(state.accent, isNull);
    expect(Palette.accent, AppTheme.daylight.accent);

    // Saved with the other settings, and read back.
    final json = state.settingsToJson();
    expect(json['theme'], 'daylight');
    final again = AppState(Vault())
      ..applySettings({...json, 'accent': 0xC678DD});
    expect(again.themeId, 'daylight');
    expect(again.accent, 0xC678DD);
    final junk = AppState(Vault())..applySettings({'accent': 'red'});
    expect(junk.accent, isNull);
  });

  test('Terminal brings monospace fonts and gives them back on leaving', () {
    final state = AppState(Vault());
    pickTheme(state, AppTheme.terminal);
    expect(state.themeId, 'terminal');
    expect((state.interfaceFont, state.textFont), ('Consolas', 'Consolas'));
    pickTheme(state, AppTheme.grey);
    expect((state.interfaceFont, state.textFont), ('', Fonts.defaultText));

    // A font picked while Terminal is on is the user's: it stays.
    pickTheme(state, AppTheme.terminal);
    state.setFonts(text: 'Cambria');
    pickTheme(state, AppTheme.midnight);
    expect(state.textFont, 'Cambria');
    expect(state.interfaceFont, 'Consolas');
  });

  test('unknown theme ids fall back to Paper, the default', () {
    expect(AppTheme.byId('nope'), AppTheme.paperLight);
    expect(AppTheme.byId(null), AppTheme.paperLight);
  });

  testWidgets('every section renders in every theme', (tester) async {
    final vault = addCalculusSample(Vault());
    final state = await _pump(tester, vault: vault);
    final note = vault.notes.firstWhere((n) => n.type == NoteType.permanent);
    for (final t in AppTheme.all) {
      state.setTheme(t.id);
      for (final s in [
        Section.capture,
        Section.inbox,
        Section.notes,
        Section.graph,
        Section.ai,
      ]) {
        state
          ..select(s)
          ..open(note.id);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${t.id} ${s.name}');
      }
      expect(_sidebarColour(tester), t.rail, reason: t.id);
    }
  });

  testWidgets('Display: fonts, zoom, toolbar and date format apply at once '
      'and are app-wide', (tester) async {
    final state = await _pump(tester);
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-display')));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget, reason: 'grouped');
    expect(find.text('Fonts'), findsOneWidget);
    expect(find.text('Interface'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('setting-font-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-font-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-font-text-Cambria')));
    await tester.pumpAndSettle();
    expect(state.textFont, 'Cambria');
    expect(Fonts.text, 'Cambria');
    expect(TextStyles.reading.fontFamily, 'Cambria');

    await tester.ensureVisible(find.byKey(const Key('setting-font-interface')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-font-interface')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-font-interface-Verdana')));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first))
          .textTheme
          .bodyMedium
          ?.fontFamily,
      'Verdana',
    );

    await tester.ensureVisible(find.byKey(const Key('setting-date-format')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-date-format')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-date-format-iso')));
    await tester.pumpAndSettle();
    expect(longDate(DateTime(2026, 11, 3)), '2026-11-03');

    await tester.ensureVisible(find.byKey(const Key('setting-ribbon')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-ribbon')));
    await tester.pumpAndSettle();
    expect(state.showRibbon, isTrue);
    state.closeSettings();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ribbon')), findsOneWidget);

    // Ctrl+= zooms in a step, Ctrl+0 resets.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.zoom, 1.1);
    expect(find.byType(FittedBox), findsWidgets);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.zoom, 1.0);

    final shared = state.sharedSettings();
    expect(shared['textFont'], 'Cambria');
    expect(shared['dateFormat'], 'iso');
    expect(shared['showRibbon'], isTrue);

    // Leave the statics as other tests expect them.
    state
      ..setFonts(interface: '', text: 'Georgia')
      ..setDateFormat('day-month');
    await tester.pumpAndSettle();
  });

  test('date formats', () {
    final d = DateTime(2020, 3, 7);
    String inFormat(String f) {
      Dates.format = f;
      return '${shortDate(d)} | ${longDate(d)}';
    }

    expect(inFormat('day-month'), '7 Mar 2020 | 7 March 2020');
    expect(inFormat('month-day'), 'Mar 7, 2020 | March 7, 2020');
    expect(inFormat('dmy'), '07/03/2020 | 07/03/2020');
    expect(inFormat('mdy'), '03/07/2020 | 03/07/2020');
    expect(inFormat('iso'), '2020-03-07 | 2020-03-07');
    Dates.format = Dates.defaultFormat;
  });

  testWidgets('Display: Animations off makes the app reduce motion', (
    tester,
  ) async {
    final state = await _pump(tester);
    bool reduced() => MediaQuery.disableAnimationsOf(
      tester.element(find.byKey(const Key('nav-inbox'))),
    );
    expect(reduced(), isFalse);
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-display')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('setting-animations')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-animations')));
    await tester.pumpAndSettle();
    expect(state.animations, isFalse);
    expect(state.settingsToJson()['animations'], isFalse);
    expect(reduced(), isTrue);
  });
}

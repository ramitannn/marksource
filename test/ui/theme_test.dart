import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/sample_vault.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';
import 'package:zettel_app/ui/theme.dart';

Future<AppState> _pump(WidgetTester tester, {Vault? vault}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(vault ?? Vault());
  await tester.pumpWidget(ZettelApp(state: state));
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
    expect(Palette.theme, AppTheme.grey);
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-appearance')));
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

  test('unknown theme ids fall back to Grey', () {
    expect(AppTheme.byId('nope'), AppTheme.grey);
    expect(AppTheme.byId(null), AppTheme.grey);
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
}

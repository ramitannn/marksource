import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/settings/guide.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:material_ui/material_ui.dart';

Future<AppState> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(Vault())..openSettings();
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-cat-hotkeys')));
  await tester.pumpAndSettle();
  // Other tests expect the defaults.
  addTearDown(() => Hotkeys.apply(const {}));
  return state;
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool shift = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  test('encode and decode round trip; problems; describe', () {
    const s = SingleActivator(
      LogicalKeyboardKey.keyJ,
      control: true,
      shift: true,
    );
    final back = Hotkeys.decode(Hotkeys.encode(s))!;
    expect(Hotkeys.describe(back), 'Ctrl+Shift+J');
    expect(
      Hotkeys.problem(const SingleActivator(LogicalKeyboardKey.keyJ)),
      contains('Ctrl or Alt'),
    );
    expect(
      Hotkeys.problem(
        const SingleActivator(LogicalKeyboardKey.keyC, control: true),
      ),
      contains('copying'),
    );
    expect(
      Hotkeys.problem(const SingleActivator(LogicalKeyboardKey.f2)),
      isNull,
    );
  });

  testWidgets('record a new key: it works, the old one stops, and the hints '
      'follow; a taken key moves; reset all', (tester) async {
    final state = await _pump(tester);

    // Search: Ctrl+K -> Ctrl+J.
    await tester.tap(find.byKey(const Key('hotkey-search')));
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.keyJ, control: true);
    expect(find.text('Ctrl+J'), findsWidgets);
    await tester.tap(find.byKey(const Key('hotkey-dialog-save')));
    await tester.pumpAndSettle();
    expect(state.hotkeys['search'], isNotNull);
    expect(Hotkeys.label(HotkeyAction.search), 'Ctrl+J');
    expect(find.byKey(const Key('hotkey-default-search')), findsOneWidget);
    expect(withHotkeys('Press {search}'), 'Press Ctrl+J');

    state.closeSettings();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.keyK, control: true);
    expect(state.section, isNot(Section.search), reason: 'old key is free');
    await _press(tester, LogicalKeyboardKey.keyJ, control: true);
    expect(state.section, Section.search);

    // A plain letter is refused; a key in use says so and moves on save.
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-hotkeys')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hotkey-graph')));
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.keyQ);
    expect(find.byKey(const Key('hotkey-problem')), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.keyJ, control: true);
    expect(find.byKey(const Key('hotkey-taken')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hotkey-dialog-save')));
    await tester.pumpAndSettle();
    expect(Hotkeys.label(HotkeyAction.graph), 'Ctrl+J');
    expect(Hotkeys.label(HotkeyAction.search), 'None');

    // Reset all brings back the defaults.
    await tester.tap(find.byKey(const Key('hotkeys-reset-all')));
    await tester.pumpAndSettle();
    expect(state.hotkeys, isEmpty);
    expect(Hotkeys.label(HotkeyAction.search), 'Ctrl+K');
    expect(state.sharedSettings()['hotkeys'], isEmpty, reason: 'app-wide');
  });

  testWidgets('about: hero with version and licences', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('settings-cat-about')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('about-hero')), findsOneWidget);
    expect(find.byKey(const Key('about-version')), findsOneWidget);
    expect(find.byKey(const Key('about-licences')), findsOneWidget);
    // The guide lives under General (and F1), not here as well.
    expect(find.byKey(const Key('about-guide')), findsNothing);
  });
}

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

Future<void> _ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shortcuts still work after a text field lets go of focus', (
    tester,
  ) async {
    final state = AppState(Vault())..select(Section.search);
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('search-field')));
    await tester.pumpAndSettle();
    // What clicking outside a text field does: focus goes up to the scope.
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();

    await _ctrl(tester, LogicalKeyboardKey.keyG);
    expect(state.section, Section.graph);
    await _ctrl(tester, LogicalKeyboardKey.comma);
    expect(state.settingsOpen, isTrue);
    // Shortcuts pause while settings is open; Esc closes it.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _ctrl(tester, LogicalKeyboardKey.keyN);
    expect(state.quickCaptureOpen, isTrue);
  });

  testWidgets('literature and permanent notes have their own lists', (
    tester,
  ) async {
    final state = AppState(addCalculusSample(Vault()));
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('nav-literature')));
    await tester.pumpAndSettle();
    expect(find.text('Literature notes'), findsOneWidget);
    expect(find.text('Chain rule'), findsOneWidget);
    expect(find.text('A limit is about approach, not arrival'), findsNothing);
    expect(find.byTooltip('Promote'), findsWidgets);

    await tester.tap(find.byKey(const Key('nav-notes')));
    await tester.pumpAndSettle();
    expect(find.text('Permanent notes'), findsOneWidget);
    expect(find.text('A limit is about approach, not arrival'), findsOneWidget);
    expect(find.text('Chain rule'), findsNothing);
  });

  testWidgets('inbox rows: actions hidden until hover, then in the date slot', (
    tester,
  ) async {
    final vault = Vault()..capture('A loose thought');
    final note = vault.capture('Another thought');
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);
    final row = find.byKey(Key('note-row-${note.id}'));
    double opacityOf(String tooltip) => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.descendant(of: row, matching: find.byTooltip(tooltip)),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;

    // At rest: date only, actions invisible and not clickable.
    expect(opacityOf('Promote'), 0);
    final before = tester.getRect(row);
    await tester.tap(
      find.descendant(of: row, matching: find.byTooltip('Discard')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(vault.inbox(), hasLength(2), reason: 'no accidental discard');
    state.closeNote();
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
    expect(opacityOf('Promote'), 1);
    expect(opacityOf('Discard'), 1);
    expect(tester.getRect(row), before, reason: 'no reflow on hover');

    // One line: the age slot (the inbox shows how long a note has waited)
    // and both actions share a centre line.
    final date = tester.getRect(
      find.descendant(of: row, matching: find.text('today')),
    );
    final promote = tester.getRect(
      find.descendant(of: row, matching: find.byTooltip('Promote')),
    );
    final discard = tester.getRect(
      find.descendant(of: row, matching: find.byTooltip('Discard')),
    );
    expect((promote.center.dy - date.center.dy).abs(), lessThan(6));
    expect((discard.center.dy - date.center.dy).abs(), lessThan(6));
    expect(discard.left, greaterThan(promote.left));

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(opacityOf('Promote'), 0);

    // The open note keeps its actions in view (no hover on touch screens).
    state.open(note.id);
    await tester.pumpAndSettle();
    expect(opacityOf('Promote'), 1);
  });

  testWidgets('search: partial words and keyword parts from the search box', (
    tester,
  ) async {
    final state = AppState(addCalculusSample(Vault()))..select(Section.search);
    await _pump(tester, state);
    await tester.enterText(find.byKey(const Key('search-field')), 'sensi nud');
    await tester.pumpAndSettle();
    expect(
      find.text('A derivative measures sensitivity to a small nudge'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('search-field')), '#counter');
    await tester.pumpAndSettle();
    expect(
      find.text('Differentiable implies continuous, not the other way round'),
      findsOneWidget,
    );
  });

  testWidgets('colour wheel: pick any colour for a keyword', (tester) async {
    final vault = addCalculusSample(Vault());
    final state = AppState(vault)..select(Section.settings);
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('settings-cat-keywords')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('setting-keyword-proof')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-custom')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('color-wheel')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('color-hex')), '12ab34');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('color-use')));
    await tester.pumpAndSettle();
    expect(vault.keywordColor('proof'), 0x12AB34);

    // Clicking the wheel itself also picks: the left edge is cyan-ish.
    await tester.tap(find.byKey(const Key('setting-keyword-proof')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-custom')));
    await tester.pumpAndSettle();
    final wheel = tester.getRect(find.byKey(const Key('color-wheel')));
    await tester.tapAt(wheel.centerLeft + const Offset(6, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('color-use')));
    await tester.pumpAndSettle();
    final c = vault.keywordColor('proof')!;
    final red = c >> 16, blue = c & 0xFF;
    expect(blue, greaterThan(red), reason: 'hue 180 is cyan, not red');
  });

  testWidgets('settings: categories and search across them', (tester) async {
    final state = AppState(Vault())..select(Section.settings);
    await _pump(tester, state);
    expect(find.text('Open on launch'), findsOneWidget);
    expect(find.text('Text size'), findsNothing, reason: 'other category');

    await tester.enterText(find.byKey(const Key('settings-search')), 'size');
    await tester.pumpAndSettle();
    expect(find.text('Text size'), findsOneWidget);
    expect(find.text('Open on launch'), findsNothing);

    await tester.tap(find.byKey(const Key('settings-cat-hotkeys')));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl+N'), findsOneWidget);
  });

  testWidgets('a source PDF opens in the in-app reader', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'A',
        title: 'Smart Notes',
        sourceType: 'book',
        citationKey: 'a1',
      ),
    );
    vault.attachPdf(ref.id, r'C:\nowhere\smart.pdf');
    final state = AppState(vault)
      ..select(Section.sources)
      ..open(ref.id);
    await _pump(tester, state);
    // The file is missing here, so Read is not offered; open it directly.
    state.openPdf(r'C:\nowhere\smart.pdf', title: 'Smart Notes');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-reader')), findsOneWidget);
    expect(find.text('Smart Notes'), findsWidgets);
    await tester.tap(find.byKey(const Key('pdf-close')));
    await tester.pumpAndSettle();
    expect(state.openPdfPath, isNull);
  });

  testWidgets('page header buttons sit at the right edge', (tester) async {
    final state = AppState(Vault());
    await _pump(tester, state);
    final bolt = tester.getRect(find.byKey(const Key('open-quick-capture')));
    final editor = tester.getRect(find.byKey(const Key('live-editor')));
    expect(bolt.right, closeTo(editor.right, 24));
  });

  testWidgets('settings is a window over the app; Esc closes it', (
    tester,
  ) async {
    final vault = Vault()..capture('open me');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(vault.notes.single.id);
    await _pump(tester, state);
    await _ctrl(tester, LogicalKeyboardKey.comma);
    expect(find.byKey(const Key('settings-window')), findsOneWidget);
    expect(state.section, Section.inbox, reason: 'the page behind stays');
    expect(find.text('Settings - Slipbox - Marksource'), findsOneWidget);
    // A note is open, yet settings has room: no squeezed text.
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isFalse);
  });

  testWidgets('settings fits a small window without overflow', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(Vault())..openSettings();
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    for (final cat in [
      'general',
      'display',
      'keywords',
      'files',
      'ai',
      'hotkeys',
      'about',
    ]) {
      await tester.tap(find.byKey(Key('settings-cat-$cat')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: cat);
    }
  });
}

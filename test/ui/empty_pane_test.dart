import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

Future<AppState> _pump(WidgetTester tester, Vault vault) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(vault)..select(Section.inbox);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('no note open: start actions with shortcuts', (tester) async {
    final vault = Vault();
    final first = vault.capture('Oldest thought');
    vault.capture('Newer thought');
    final state = await _pump(tester, vault);

    expect(find.text('Select a note to read it here.'), findsNothing);
    expect(find.text('2 waiting'), findsOneWidget);
    expect(find.text('Ctrl+N'), findsOneWidget);
    // Once here and once in the sidebar's search box.
    expect(find.text('Ctrl+K'), findsNWidgets(2));
    expect(find.text('Ctrl+Shift+N'), findsOneWidget);

    // One width for every pill: a block, not a staircase.
    final widths = {
      for (final k in [
        'start-inbox',
        'start-capture',
        'start-source',
        'start-search',
        'start-graph',
      ])
        tester.getSize(find.byKey(Key(k))).width,
    };
    expect(widths, hasLength(1));

    await tester.tap(find.byKey(const Key('start-inbox')));
    await tester.pumpAndSettle();
    expect(state.openNoteId, first.id, reason: 'oldest first');

    state.closeNote();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-capture')));
    await tester.pumpAndSettle();
    expect(state.quickCaptureOpen, isTrue);
    state.closeQuickCapture();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('start-source')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('source-author')), findsOneWidget);
  });

  testWidgets('empty inbox: no process action', (tester) async {
    await _pump(tester, Vault());
    expect(find.byKey(const Key('start-inbox')), findsNothing);
    await tester.tap(find.byKey(const Key('start-graph')));
    await tester.pumpAndSettle();
  });

  testWidgets('Ctrl+Shift+N opens Add source; Ctrl+N stays quick capture', (
    tester,
  ) async {
    final state = await _pump(tester, Vault());
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('source-author')), findsOneWidget);
    expect(state.quickCaptureOpen, isFalse);
  });
}

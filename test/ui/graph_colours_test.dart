import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

const _cite = Citation(
  author: 'Sonke Ahrens',
  title: 'Smart Notes',
  sourceType: 'book',
  citationKey: 'ahrens2017',
);

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('global graph: filters, opens notes beside it, zoom and fit', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    vault.capture('Loose thought.');
    vault.addKeywords(lit.id, ['learning']);
    final state = AppState(vault);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('nav-graph')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('global-graph')), findsOneWidget);
    // Fleeting hidden by default: the source and the literature note.
    expect(state.graphNotes().length, 2);
    expect(find.textContaining('2 notes, 1 links'), findsOneWidget);

    await tester.tap(find.byKey(const Key('graph-type-fleeting')));
    await tester.pumpAndSettle();
    expect(state.graphNotes().length, 3);
    await tester.tap(find.byKey(const Key('graph-unlinked')));
    await tester.pumpAndSettle();
    expect(state.graphNotes().length, 2, reason: 'loose thought has no link');

    // Clicking a node opens the note in a pane beside the graph.
    state.open(lit.id);
    await tester.pumpAndSettle();
    expect(state.section, Section.graph);
    expect(find.byKey(const Key('global-graph')), findsOneWidget);
    expect(find.byKey(const Key('resize-graph-pane')), findsOneWidget);

    // Wheel zoom shows Fit; Fit hides it again.
    final centre = tester.getCenter(find.byKey(const Key('global-graph')));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(centre));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('graph-fit')), findsOneWidget);
    await tester.tap(find.byKey(const Key('graph-fit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('graph-fit')), findsNothing);

    // Keyword colour from the graph's side panel.
    await tester.tap(find.byKey(const Key('keyword-colour-learning')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-green')));
    await tester.pumpAndSettle();
    expect(vault.keywordColor('learning'), 0x98C379);
    expect(vault.colorOf(lit), 0x98C379);
  });

  testWidgets('note colour and keyword colour from the note pane', (
    tester,
  ) async {
    final vault = Vault();
    final n = vault.capture('Rewriting tests understanding.');
    vault.addKeywords(n.id, ['exam']);
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(n.id);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('note-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-colour')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-blue')));
    await tester.pumpAndSettle();
    expect(vault.byId(n.id)!.color, 0x61AFEF);
    expect(
      find.byKey(const Key('swatch-blue')),
      findsNothing,
      reason: 'closed',
    );

    await tester.tap(find.byKey(const Key('note-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-colour')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-none')));
    await tester.pumpAndSettle();
    expect(vault.byId(n.id)!.color, isNull);

    // The dot on a keyword chip sets its colour without searching.
    await tester.tap(find.byKey(const Key('keyword-dot-exam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swatch-purple')));
    await tester.pumpAndSettle();
    expect(vault.keywordColor('exam'), 0xC678DD);
    expect(state.section, Section.inbox);
  });

  testWidgets('note header fits beside the graph at its narrowest', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    final state = AppState(vault)
      ..select(Section.graph)
      ..graphPaneWidth = AppState.graphPaneWidthMin;
    await _pump(tester, state);
    state
      ..open(lit.id)
      ..toggleGraph(); // local graph on: the widest set of header buttons
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('toggle-graph')), findsOneWidget);
    expect(find.text('1 link'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show WindowCaptionButton;

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

String _title(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('title-text'))).data!;

/// The note editor opens in Live; tests that type Markdown switch to Source
/// through its "..." menu.
Future<void> _toSource(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('editor-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('editor-source-toggle')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no custom bar unless main turned it on', (tester) async {
    await _pump(tester, AppState(Vault()));
    expect(find.byKey(const Key('title-text')), findsNothing);
  });

  testWidgets('a long title stops short of the buttons, even at 900 wide', (
    tester,
  ) async {
    final vault = Vault();
    final n = vault.capture(
      'Why is the derivative of sin x equal to cos x? Lecture used '
      'sin(h)/h -> 1. Find where that limit comes from, and why it matters.',
    );
    final state = AppState(vault)..customTitleBar = true;
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MarksourceApp(state: state));
    state.open(n.id);
    await tester.pumpAndSettle();
    final title = tester.getRect(find.byKey(const Key('title-text')));
    final firstButton = tester.getRect(
      find.byKey(const Key('quick-capture-bar')),
    );
    expect(title.right, lessThanOrEqualTo(firstButton.left));
    // Still centred on the window.
    expect((title.center.dx - 450).abs(), lessThan(1));
  });

  testWidgets('title shows the open note, unsaved dot while typing', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'A',
        title: 'Smart Notes',
        sourceType: 'book',
        citationKey: 'a2017',
      ),
    );
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    final state = AppState(vault)
      ..customTitleBar = true
      ..sourceMode = true
      ..select(Section.notes);
    await _pump(tester, state);
    expect(_title(tester), 'Slipbox - Marksource');

    state.open(lit.id);
    await tester.pumpAndSettle();
    expect(_title(tester), 'Own words. - Slipbox - Marksource');
    expect(find.byKey(const Key('title-unsaved')), findsNothing);

    state.startEdit();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('title-unsaved')), findsNothing);
    await _toSource(tester);
    await tester.enterText(find.byKey(const Key('edit-body')), 'Changed.');
    await tester.pump();
    expect(find.byKey(const Key('title-unsaved')), findsOneWidget);

    // Close with unsaved text asks first.
    await tester.tap(find.byType(WindowCaptionButton).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discard-prompt')), findsOneWidget);
    await tester.tap(find.byKey(const Key('discard-keep')));
    await tester.pumpAndSettle();
  });

  testWidgets('layout toggles: sidebar, list pane, graph', (tester) async {
    final vault = Vault();
    final n = vault.capture('A thought.');
    final state = AppState(vault)
      ..customTitleBar = true
      ..select(Section.inbox);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('toggle-sidebar-bar')));
    await tester.pumpAndSettle();
    expect(state.sidebarExpanded, isFalse);

    // List toggle does nothing until a note is open.
    await tester.tap(find.byKey(const Key('toggle-list-bar')));
    await tester.pumpAndSettle();
    expect(state.listVisible, isTrue);

    state.open(n.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('resize-list')), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-list-bar')));
    await tester.pumpAndSettle();
    expect(state.listVisible, isFalse);
    expect(find.byKey(const Key('resize-list')), findsNothing);

    await tester.tap(find.byKey(const Key('toggle-graph-bar')));
    await tester.pumpAndSettle();
    expect(state.section, Section.graph);
    await tester.tap(find.byKey(const Key('toggle-graph-bar')));
    await tester.pumpAndSettle();
    expect(state.section, Section.inbox, reason: 'back where it was');
  });
}

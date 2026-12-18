import 'package:flutter/services.dart';
import 'package:flutter_math_fork/tex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/math.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

TextEditingController _block(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('live-block-input')))
    .controller!;

void main() {
  mathSymbolTests();
  testWidgets('quiet editor: no toolbar, / inserts, #word keywords on save', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('A loose thought.');
    vault.addKeywords(f.id, ['keys']);
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();

    // No tabs or toolbar; keywords can still be added mid-edit.
    expect(find.byKey(const Key('writer-tabs')), findsNothing);
    expect(find.byKey(const Key('insert-figure')), findsNothing);
    expect(find.byKey(const Key('keyword-input')), findsOneWidget);
    expect(find.byKey(const Key('keyword-remove-keys')), findsOneWidget);
    // A fleeting note has no title, so the text is open for typing.
    expect(find.byKey(const Key('live-block-input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      r'A loose thought about #limits. $/alp',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('slash-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_block(tester).text, r'A loose thought about #limits. $\alpha ');
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      r'A loose thought about #limits. $\alpha$',
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('edit-save')));
    await tester.pumpAndSettle();
    final saved = vault.byId(f.id)!;
    expect(saved.body, r'A loose thought about #limits. $\alpha$');
    expect(saved.keywords, containsAll(['keys', 'limits']));
    expect(state.editingNoteId, isNull);
  });

  testWidgets('the ... menu switches to plain Source and back', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'Ahrens',
        title: 'How to Take Smart Notes',
        sourceType: 'book',
        citationKey: 'ahrens2017',
      ),
    );
    final lit = vault.addLiterature('Old words.', referenceId: ref.id);
    final state = AppState(vault)
      ..select(Section.literature)
      ..open(lit.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit-body')), findsNothing);

    await tester.tap(find.byKey(const Key('editor-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-source-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit-body')), findsOneWidget);
    // Plain Markdown, no split preview; the shared setting is untouched.
    expect(find.byKey(const Key('live-preview')), findsNothing);
    expect(state.sourceMode, isFalse);

    // Ctrl+/ goes back to Live.
    await tester.tap(find.byKey(const Key('edit-body')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit-body')), findsNothing);
    expect(find.byKey(const Key('live-editor')), findsOneWidget);
  });

  testWidgets('reading header: Promote and Edit pills, the rest in ...', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('A loose thought.');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);

    expect(
      find.descendant(
        of: find.byKey(const Key('promote-note')),
        matching: find.text('Promote'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('edit-note')),
        matching: find.text('Edit'),
      ),
      findsOneWidget,
    );
    // Secondary actions are out of the header until "..." opens.
    expect(find.byKey(const Key('note-colour')), findsNothing);
    expect(find.byKey(const Key('toggle-graph')), findsNothing);

    await tester.tap(find.byKey(const Key('note-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-favourite')));
    await tester.pumpAndSettle();
    expect(state.isFavourite(f.id), isTrue);

    // Add link sits beside the counts, not at the far edge.
    final counts = tester.getRect(find.byKey(const Key('links-toggle')));
    final add = tester.getRect(find.byKey(const Key('add-link')));
    expect(add.left - counts.right, lessThan(40));

    await tester.tap(find.byKey(const Key('promote-note')));
    await tester.pumpAndSettle();
    expect(state.promotingNoteId, f.id);
  });

  testWidgets('note ids in Source read as small faint footnotes', (
    tester,
  ) async {
    final c = MarkdownSourceController(text: 'see [Other](note:17959) now');
    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: TextField(controller: c)),
      ),
    );
    final span = c.buildTextSpan(
      context: tester.element(find.byType(TextField)),
      withComposing: false,
    );
    final parts = span.children!.cast<TextSpan>();
    expect(parts.map((p) => p.text), ['see [Other]', '(note:17959)', ' now']);
    expect(parts[1].style!.fontSize, lessThan(12));
    expect(span.toPlainText(), 'see [Other](note:17959) now');
  });
}

void mathSymbolTests() {
  test('every math symbol parses, and slash names stay unique', () {
    final names = <String>{};
    for (final (label, tex, insert) in mathSnippets) {
      expect(
        () => TexParser(tex, const TexParserSettings()).parse(),
        returnsNormally,
        reason: label,
      );
      // After a base, as typed: `^{}` alone has none.
      final typed = 'a${insert.replaceFirst('|', 'x')}';
      expect(
        () => TexParser(typed, const TexParserSettings()).parse(),
        returnsNormally,
        reason: '$label: $typed',
      );
      expect(
        names.add(label.toLowerCase().replaceAll(' ', '')),
        isTrue,
        reason: 'duplicate slash name: $label',
      );
    }
  });

  testWidgets('"..." > Math symbols inserts a symbol as a formula', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('Angle');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('editor-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-menu-symbols')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('math-symbols')), findsOneWidget);
    expect(find.text('Greek'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('math-snippet-Theta')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('math-snippet-Theta')));
    await tester.pumpAndSettle();
    // Outside a formula, so it is wrapped; the menu closes.
    expect(find.byKey(const Key('math-symbols')), findsNothing);
    await tester.tap(find.byKey(const Key('edit-save')));
    await tester.pumpAndSettle();
    expect(vault.byId(f.id)!.body, r'Angle$\theta$');
  });
}

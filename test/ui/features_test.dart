import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/notes/note_editor.dart';
import 'package:marksource/ui/notes/promote_view.dart';
import 'package:material_ui/material_ui.dart';

const _cite = Citation(
  author: 'Sonke Ahrens',
  title: 'Smart Notes',
  sourceType: 'book',
  citationKey: 'ahrens2017',
);

/// Source mode: these tests type into the plain Markdown fields. The Live
/// editor has its own test below.
Future<void> _pump(WidgetTester tester, AppState state) async {
  state.sourceMode = true;
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

/// Link note in the note editor: the "..." menu, then Link note.
Future<void> _editorLinkNote(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NoteEditor),
      matching: find.byKey(const Key('editor-more')),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('editor-menu-link')));
  await tester.pumpAndSettle();
}

/// The note editor opens in Live; tests that type Markdown switch to Source
/// through its "..." menu.
Future<void> _toSource(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('editor-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('editor-source-toggle')));
  await tester.pumpAndSettle();
}

/// Promote's rewrite opens in Live, like the note editor.
Future<void> _rewrite(WidgetTester tester, String text) => tester.enterText(
  find.descendant(
    of: find.byType(PromoteView),
    matching: find.byKey(const Key('live-block-input')),
  ),
  text,
);

bool _enabled(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(find.byKey(Key(key))).onPressed != null;

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('promote from the inbox: blocked until a reasoned link exists', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Own words matter.', referenceId: ref.id);
    final f = vault.capture('Rewriting tests understanding.');
    final other = vault.capture('Another loose thought.');
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);

    // Promote button on the first inbox row (oldest first), shown on hover.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(Key('note-row-${f.id}'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Promote').first);
    await tester.pumpAndSettle();
    expect(state.promotingNoteId, f.id);
    expect(_enabled(tester, 'promote-save'), isFalse);

    await _rewrite(
      tester,
      'If you cannot restate it, you do not understand it.',
    );
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isFalse);
    expect(
      find.text('Add at least one link to an existing note.'),
      findsOneWidget,
    );

    // Fleeting notes are offered as link targets too.
    expect(find.byKey(Key('link-candidate-${other.id}')), findsOneWidget);

    await _tapVisible(tester, find.byKey(Key('link-candidate-${lit.id}')));
    expect(_enabled(tester, 'promote-save'), isFalse);
    expect(find.text('Every link needs a reason.'), findsOneWidget);

    await tester.enterText(
      find.byKey(Key('link-reason-${lit.id}')),
      'Explains why rewriting works',
    );
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isTrue);

    await _tapVisible(tester, find.byKey(const Key('promote-save')));

    final perm = vault.notes.singleWhere((n) => n.type == NoteType.permanent);
    expect(state.openNoteId, perm.id);
    expect(state.promotingNoteId, isNull);
    expect(vault.byId(f.id)!.body, 'Rewriting tests understanding.');
    expect(vault.inbox().map((n) => n.id), [other.id]);
    expect(
      vault.outgoing(perm.id).map((l) => (l.toId, l.reason)),
      containsAll([
        (f.id, Vault.reasonDerivedFrom),
        (lit.id, 'Explains why rewriting works'),
      ]),
    );
  });

  testWidgets('write a literature note from a source', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final state = AppState(vault)
      ..select(Section.sources)
      ..open(ref.id);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('write-literature')));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'literature-save'), isFalse);
    // Quiet like Capture: no tabs or toolbar, Live text, Ctrl+Enter saves,
    // #word becomes a keyword.
    expect(find.byKey(const Key('writer-tabs')), findsNothing);
    expect(find.byKey(const Key('insert-figure')), findsNothing);
    expect(find.byKey(const Key('literature-more')), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byKey(const Key('live-block-input')),
      ),
      'Writing is the medium of thinking, p. 12. #writing',
    );
    await tester.pump();
    expect(_enabled(tester, 'literature-save'), isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    final lits = vault.literatureFor(ref.id);
    expect(
      lits.single.body,
      'Writing is the medium of thinking, p. 12. #writing',
    );
    expect(lits.single.keywords, contains('writing'));
    // Shows up as a backlink on the source, once the links are unfolded.
    await _tapVisible(tester, find.byKey(const Key('links-toggle')));
    expect(find.textContaining('Writing is the medium'), findsWidgets);
  });

  testWidgets('keywords: add, find by keyword, remove', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('A note.', referenceId: ref.id);
    final state = AppState(vault)..open(lit.id);
    await _pump(tester, state);

    await tester.enterText(
      find.byKey(const Key('keyword-input')),
      'Learning, writing',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vault.byId(lit.id)!.keywords, containsAll(['learning', 'writing']));

    await tester.tap(find.byKey(const Key('keyword-learning')));
    await tester.pumpAndSettle();
    expect(state.section, Section.search);
    expect(state.searchQuery, '#learning');
    expect(state.searchResults().single.id, lit.id);

    await tester.tap(find.byKey(const Key('keyword-remove-writing')));
    await tester.pumpAndSettle();
    expect(vault.byId(lit.id)!.keywords, ['learning']);
  });

  testWidgets('add a reasoned link from an existing note', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final a = vault.addLiterature('First idea.', referenceId: ref.id);
    final b = vault.addLiterature('Second idea.', referenceId: ref.id);
    final state = AppState(vault)..open(a.id);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('add-link')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('link-candidate-${b.id}')));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'links-save'), isFalse);

    await tester.enterText(
      find.byKey(Key('link-reason-${b.id}')),
      'Second builds on first',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('links-save')));
    await tester.pumpAndSettle();

    expect(
      vault
          .outgoing(a.id)
          .any((l) => l.toId == b.id && l.reason == 'Second builds on first'),
      isTrue,
    );
    expect(find.text('Second builds on first'), findsOneWidget);
  });

  testWidgets('inline note links: reasoned, inserted, clickable', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final a = vault.addLiterature('First idea.', referenceId: ref.id);
    final b = vault.addLiterature('Second idea.', referenceId: ref.id);
    final c = vault.addLiterature('Third idea.', referenceId: ref.id);
    vault.link(a.id, b.id, 'Second builds on first');
    final state = AppState(vault)..open(a.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();
    await _toSource(tester);

    final body = find.byKey(const Key('edit-body'));
    String text() => tester.widget<TextField>(body).controller!.text;
    await tester.enterText(body, 'See ');
    await tester.pump();

    // An existing link needs no new reason.
    await _editorLinkNote(tester);
    await tester.tap(find.byKey(Key('inline-link-existing-${b.id}')));
    await tester.pumpAndSettle();
    expect(text(), 'See [Second idea.](note:${b.id})');

    // A new note must get a reason, and becomes a real link.
    await _editorLinkNote(tester);
    expect(find.byKey(Key('inline-link-existing-${c.id}')), findsNothing);
    await tester.tap(find.byKey(Key('link-candidate-${c.id}')));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'inline-link-insert'), isFalse);
    expect(find.byKey(const Key('link-search')), findsNothing);
    await tester.enterText(
      find.byKey(Key('link-reason-${c.id}')),
      'Third extends first',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('inline-link-insert')));
    await tester.pumpAndSettle();
    expect(
      vault
          .outgoing(a.id)
          .any((l) => l.toId == c.id && l.reason == 'Third extends first'),
      isTrue,
    );
    expect(text(), endsWith('[Third idea.](note:${c.id})'));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(state.editingNoteId, isNull);

    // Click the rendered link in the reading view.
    TapGestureRecognizer? tap;
    for (final rich in tester.widgetList<RichText>(
      find.descendant(
        of: find.byType(MarkdownView),
        matching: find.byType(RichText),
      ),
    )) {
      rich.text.visitChildren((span) {
        if (span is TextSpan &&
            span.text == 'Third idea.' &&
            span.recognizer is TapGestureRecognizer) {
          tap = span.recognizer! as TapGestureRecognizer;
        }
        return tap == null;
      });
    }
    expect(tap, isNotNull);
    tap!.onTap!();
    await tester.pumpAndSettle();
    expect(state.openNoteId, c.id);
  });

  testWidgets('fleeting notes link with a reason; Promote carries it over', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final b = vault.addLiterature('Second idea.', referenceId: ref.id);
    final other = vault.capture('another loose one');
    final f = vault.capture('loose');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();
    await _toSource(tester);

    final body = find.byKey(const Key('edit-body'));
    await tester.enterText(body, 'See ');
    await tester.pump();
    await _editorLinkNote(tester);
    // Fleeting notes can be targets as well; this one links to a source note.
    expect(find.byKey(Key('link-candidate-${other.id}')), findsOneWidget);
    await tester.tap(find.byKey(Key('link-candidate-${b.id}')));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'inline-link-insert'), isFalse);
    await tester.enterText(
      find.byKey(Key('link-reason-${b.id}')),
      'It rests on this',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('inline-link-insert')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(body).controller!.text,
      'See [Second idea.](note:${b.id})',
    );
    expect(
      vault.outgoing(f.id).single,
      isA<Link>()
          .having((l) => l.toId, 'to', b.id)
          .having((l) => l.reason, 'reason', 'It rests on this'),
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Still in the inbox: linking is not promoting.
    expect(vault.inbox().map((n) => n.id), contains(f.id));

    // Promote offers the link with its reason, so it can be saved as is.
    state.startPromote(f.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promote-links-suggested')), findsOneWidget);
    await _rewrite(tester, 'A permanent idea.');
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isTrue);
    await _tapVisible(tester, find.byKey(const Key('promote-save')));
    final p = vault.notes.singleWhere((n) => n.type == NoteType.permanent);
    expect(
      vault
          .outgoing(p.id)
          .any((l) => l.toId == b.id && l.reason == 'It rests on this'),
      isTrue,
    );
  });

  testWidgets('a draft link from Capture needs its reason at Promote', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final b = vault.addLiterature('Second idea.', referenceId: ref.id);
    final f = vault.capture('See [it](note:${b.id})');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..startPromote(f.id);
    await _pump(tester, state);

    await _rewrite(tester, 'A permanent idea.');
    await tester.pump();
    final reason = find.byKey(Key('link-reason-${b.id}'));
    expect(tester.widget<TextField>(reason).controller!.text, isEmpty);
    expect(_enabled(tester, 'promote-save'), isFalse);
    await tester.enterText(reason, 'Builds on it');
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isTrue);
  });

  testWidgets('links fold to one line; derived-from is not listed', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final a = vault.addLiterature('First idea.', referenceId: ref.id);
    final f = vault.capture('loose');
    final p = vault.promote(
      f.id,
      title: 'Idea',
      body: 'Idea.',
      linksTo: {a.id: 'Grows from it'},
    );
    final state = AppState(vault)..open(p.id);
    await _pump(tester, state);

    expect(find.text('Links 1  ·  Linked from 0'), findsOneWidget);
    expect(find.text('Grows from it'), findsNothing);
    await _tapVisible(tester, find.byKey(const Key('links-toggle')));
    expect(find.text('Grows from it'), findsOneWidget);
    expect(find.text(Vault.reasonDerivedFrom), findsNothing);
  });

  testWidgets('the note editor opens in Live; Source is one click away', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Old words.', referenceId: ref.id);
    final state = AppState(vault)
      ..select(Section.notes)
      ..open(lit.id);
    await _pump(tester, state);
    state.setSourceMode(false);
    state.startEdit();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('live-editor')), findsOneWidget);
    expect(find.byKey(const Key('edit-body')), findsNothing);
    await tester.tap(find.byKey(const Key('live-block-0')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      'New **words**.',
    );
    await tester.pump();

    // Source shows the same text as plain Markdown.
    await tester.tap(find.byKey(const Key('editor-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-source-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('live-preview')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('edit-body')))
          .controller!
          .text,
      'New **words**.',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(vault.byId(lit.id)!.body, 'New **words**.');
  });

  testWidgets("leaving an edit with unsaved text asks first", (tester) async {
    final vault = Vault();
    final a = vault.capture("first");
    final b = vault.capture("second");
    final state = AppState(vault)..open(a.id);
    await _pump(tester, state);

    state.startEdit();
    await tester.pumpAndSettle();
    await _toSource(tester);
    await tester.enterText(
      find.byKey(const Key("edit-body")),
      "first, changed",
    );
    await tester.pump();

    state.open(b.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("discard-prompt")), findsOneWidget);
    expect(state.openNoteId, a.id);

    await tester.tap(find.byKey(const Key("discard-keep")));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("discard-prompt")), findsNothing);
    expect(state.editingNoteId, a.id);
    expect(find.text("first, changed"), findsWidgets);

    state.open(b.id);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key("discard-confirm")));
    await tester.pumpAndSettle();
    expect(state.openNoteId, b.id);
    expect(state.editingNoteId, isNull);
    expect(vault.byId(a.id)!.body, "first");
  });

  testWidgets("no prompt when nothing was typed", (tester) async {
    final vault = Vault();
    final a = vault.capture("first");
    final b = vault.capture("second");
    final state = AppState(vault)..open(a.id);
    await _pump(tester, state);

    state.startPromote(a.id);
    await tester.pumpAndSettle();
    state.open(b.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key("discard-prompt")), findsNothing);
    expect(state.openNoteId, b.id);
  });

  testWidgets('reading: title, content, keywords; editing: keywords on top', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('The body text.', referenceId: ref.id);
    vault.editNote(lit.id, title: 'A title', body: 'The body text.');
    vault.addKeywords(lit.id, ['exam']);
    final state = AppState(vault)
      ..select(Section.notes)
      ..open(lit.id);
    await _pump(tester, state);

    double top(Finder f) => tester.getTopLeft(f).dy;
    final keyword = find.byKey(const Key('keyword-exam'));

    expect(
      top(find.text('A title').last),
      lessThan(top(find.text('The body text.').last)),
    );
    expect(top(find.text('The body text.').last), lessThan(top(keyword)));

    state.startEdit();
    await tester.pumpAndSettle();
    expect(top(find.byKey(const Key('edit-title'))), lessThan(top(keyword)));
    expect(top(keyword), lessThan(top(find.byKey(const Key('live-editor')))));
  });

  testWidgets('fleeting notes and sources have Add link', (tester) async {
    final vault = Vault();
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    final f = vault.capture('A loose thought.');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);

    await _tapVisible(tester, find.byKey(const Key('add-link')));
    await tester.tap(find.byKey(Key('link-candidate-${lit.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(Key('link-reason-${lit.id}')),
      'Same question',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('links-save')));
    await tester.pumpAndSettle();
    expect(vault.outgoing(f.id).single.toId, lit.id);
    expect(find.text('Same question'), findsOneWidget);

    state.open(ref.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-link')), findsOneWidget);
  });

  testWidgets('first permanent note saves without links, with a hint', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('My very first thought.');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..startPromote(f.id);
    await _pump(tester, state);

    expect(find.textContaining('first permanent note'), findsOneWidget);
    expect(_enabled(tester, 'promote-save'), isFalse, reason: 'no body yet');
    await _rewrite(tester, 'Ideas need a home before they can connect.');
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isTrue);
    await _tapVisible(tester, find.byKey(const Key('promote-save')));
    final perm = vault.notes.singleWhere((n) => n.type == NoteType.permanent);
    expect(state.openNoteId, perm.id);
  });

  testWidgets('Promote writes like the editor: no toolbar, few suggestions', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('Thought to promote.');
    for (var i = 0; i < 5; i++) {
      vault.capture('Other thought $i');
    }
    // A source, so links are required (fleeting notes alone are not enough).
    final ref = vault.addReference(_cite);
    final state = AppState(vault)
      ..select(Section.inbox)
      ..startPromote(f.id);
    await _pump(tester, state);

    // Quiet, even with the shared Source setting on: no tabs or toolbar.
    expect(find.byKey(const Key('writer-tabs')), findsNothing);
    expect(find.byKey(const Key('insert-figure')), findsNothing);
    expect(find.byKey(const Key('promote-more')), findsOneWidget);
    // Three recent notes until a search is typed.
    expect(find.byKey(const Key('promote-links-hint')), findsOneWidget);
    expect(
      find.text('Connect to existing notes and explain why.'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('link-candidate-'),
      ),
      findsNWidgets(3),
    );
    await tester.enterText(find.byKey(const Key('link-search')), 'thought');
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('link-candidate-'),
      ),
      findsNWidgets(5),
    );

    // #word in the rewrite becomes a keyword of the new note.
    await _rewrite(tester, 'An idea worth #keeping.');
    await tester.pump();
    await tester.enterText(find.byKey(const Key('link-search')), 'ahrens');
    await tester.pump();
    await _tapVisible(tester, find.byKey(Key('link-candidate-${ref.id}')));
    await tester.enterText(find.byKey(Key('link-reason-${ref.id}')), 'Same');
    await tester.pump();
    await _tapVisible(tester, find.byKey(const Key('promote-save')));
    final p = vault.notes.singleWhere((n) => n.type == NoteType.permanent);
    expect(p.keywords, contains('keeping'));
  });
}

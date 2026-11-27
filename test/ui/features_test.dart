import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';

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
  await tester.pumpWidget(ZettelApp(state: state));
  await tester.pumpAndSettle();
}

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

    // Promote button on the first inbox row (oldest first).
    await tester.tap(find.byTooltip('Promote').first);
    await tester.pumpAndSettle();
    expect(state.promotingNoteId, f.id);
    expect(_enabled(tester, 'promote-save'), isFalse);

    await tester.enterText(
      find.byKey(const Key('promote-body')),
      'If you cannot restate it, you do not understand it.',
    );
    await tester.pump();
    expect(_enabled(tester, 'promote-save'), isFalse);
    expect(
      find.text('Add at least one link to an existing note.'),
      findsOneWidget,
    );

    // Fleeting notes are not offered as link targets.
    expect(find.byKey(Key('link-candidate-${other.id}')), findsNothing);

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
    await tester.enterText(
      find.byKey(const Key('literature-body')),
      'Writing is the medium of thinking, p. 12.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('literature-save')));
    await tester.pumpAndSettle();

    final lits = vault.literatureFor(ref.id);
    expect(lits.single.body, 'Writing is the medium of thinking, p. 12.');
    // Shows up as a backlink on the source.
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

    await tester.tap(find.widgetWithText(InputChip, 'learning'));
    await tester.pumpAndSettle();
    expect(state.section, Section.search);
    expect(state.searchQuery, '#learning');
    expect(state.searchResults().single.id, lit.id);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(InputChip, 'writing'),
        matching: find.byTooltip('Remove'),
      ),
    );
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

  testWidgets("leaving an edit with unsaved text asks first", (tester) async {
    final vault = Vault();
    final a = vault.capture("first");
    final b = vault.capture("second");
    final state = AppState(vault)..open(a.id);
    await _pump(tester, state);

    state.startEdit();
    await tester.pumpAndSettle();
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
}

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

const _cite = Citation(
  author: 'A',
  title: 'Source',
  sourceType: 'book',
  citationKey: 'a',
);

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

Finder _row(Note n) => find.byKey(Key('note-row-${n.id}'));

Future<void> _withKey(
  WidgetTester tester,
  LogicalKeyboardKey key,
  Future<void> Function() body,
) async {
  await tester.sendKeyDownEvent(key);
  await body();
  await tester.sendKeyUpEvent(key);
}

Future<void> _rightClick(WidgetTester tester, Finder f) async {
  await tester.tap(f, buttons: kSecondaryButton);
  await tester.pumpAndSettle();
}

void main() {
  late Vault vault;
  late List<Note> inbox;

  setUp(() {
    vault = Vault();
    inbox = [
      for (final t in ['one', 'two', 'three', 'four']) vault.capture(t),
    ];
  });

  testWidgets('click opens; Ctrl adds; Shift selects a range; Esc clears', (
    tester,
  ) async {
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);

    await tester.tap(_row(inbox[0]));
    await tester.pumpAndSettle();
    expect(state.openNoteId, inbox[0].id);
    expect(state.selectedIds, isEmpty);

    await _withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.tap(_row(inbox[2]));
      await tester.pumpAndSettle();
    });
    expect(state.selectedIds, {inbox[0].id, inbox[2].id});
    expect(state.openNoteId, inbox[0].id);

    await _withKey(tester, LogicalKeyboardKey.shiftLeft, () async {
      await tester.tap(_row(inbox[3]));
      await tester.pumpAndSettle();
    });
    expect(state.selectedIds, {inbox[2].id, inbox[3].id});

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(state.selectedIds, isEmpty);

    await _withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
    });
    expect(state.selectedIds, {for (final n in inbox) n.id});
  });

  testWidgets('right-click acts on the selection: move to a folder', (
    tester,
  ) async {
    vault.createFolder('Later');
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);

    await _withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.tap(_row(inbox[0]));
      await tester.tap(_row(inbox[1]));
      await tester.pumpAndSettle();
    });
    await _rightClick(tester, _row(inbox[1]));
    expect(find.text('2 notes selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-pick-Later')));
    await tester.pumpAndSettle();

    expect(vault.byId(inbox[0].id)!.folder, 'Later');
    expect(vault.byId(inbox[1].id)!.folder, 'Later');
    expect(vault.byId(inbox[2].id)!.folder, isNull);
  });

  testWidgets('right-click outside the selection acts on that note only', (
    tester,
  ) async {
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);
    await _withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.tap(_row(inbox[0]));
      await tester.tap(_row(inbox[1]));
      await tester.pumpAndSettle();
    });

    await _rightClick(tester, _row(inbox[3]));
    expect(state.selectedIds, {inbox[3].id});
    await tester.tap(find.byKey(const Key('menu-keyword')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('menu-keyword-input')),
      'Exam, later',
    );
    await tester.tap(find.byKey(const Key('menu-keyword-add')));
    await tester.pumpAndSettle();
    expect(vault.byId(inbox[3].id)!.keywords, containsAll(['exam', 'later']));
    expect(vault.byId(inbox[0].id)!.keywords, isEmpty);
  });

  testWidgets('delete any note type after confirming, links included', (
    tester,
  ) async {
    final ref = vault.addReference(_cite);
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    final p = vault.promote(
      inbox[0].id,
      title: 'Idea',
      body: 'An idea.',
      linksTo: {lit.id: 'Builds on it'},
    );
    final state = AppState(vault)
      ..select(Section.notes)
      ..open(p.id);
    await _pump(tester, state);

    await _rightClick(tester, _row(p));
    await tester.tap(find.byKey(const Key('menu-delete')));
    await tester.pumpAndSettle();
    expect(find.textContaining('removes 2 links'), findsOneWidget);
    expect(find.textContaining('permanent note'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-delete-notes')));
    await tester.pumpAndSettle();
    expect(vault.byId(p.id), isNull);
    expect(state.openNoteId, isNull);
    expect(vault.links.any((l) => l.fromId == p.id || l.toId == p.id), isFalse);
    // The fleeting note it came from is back in the inbox.
    expect(vault.inbox().map((n) => n.id), contains(inbox[0].id));
  });

  testWidgets('Delete key asks first; Cancel keeps the notes', (tester) async {
    final state = AppState(vault)..select(Section.inbox);
    await _pump(tester, state);
    await tester.tap(_row(inbox[1]));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm-delete-notes')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(vault.byId(inbox[1].id), isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-notes')));
    await tester.pumpAndSettle();
    expect(vault.byId(inbox[1].id), isNull);
  });

  testWidgets('folder right-click: search in folder', (tester) async {
    vault.moveToFolder(inbox[0].id, 'Calc/Limits');
    vault.moveToFolder(inbox[1].id, 'Calc');
    final state = AppState(vault)
      ..collapsedListFolders.clear()
      ..select(Section.folders);
    await _pump(tester, state);

    await _rightClick(
      tester,
      find.byKey(const Key('list-folder-@fleeting|Calc')),
    );
    await tester.tap(find.byKey(const Key('menu-folder-search')));
    await tester.pumpAndSettle();
    expect(state.section, Section.search);
    expect(find.byKey(const Key('search-folder-chip')), findsOneWidget);
    expect(state.searchResults().map((n) => n.id).toSet(), {
      inbox[0].id,
      inbox[1].id,
    });

    await tester.enterText(find.byKey(const Key('search-field')), 'two');
    await tester.pumpAndSettle();
    expect(state.searchResults().single.id, inbox[1].id);
  });
}

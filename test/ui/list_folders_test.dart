import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

Citation _cite(String key) => Citation(
  author: 'Author $key',
  title: 'Book $key',
  sourceType: 'book',
  citationKey: key,
);

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Sources as a folder tree: folders first, fold, empty ones '
      'shown, other kinds hidden', (tester) async {
    final vault = Vault();
    final a = vault.addReference(_cite('a2020'));
    final b = vault.addReference(_cite('b2021'));
    vault.addReference(_cite('c2022'));
    vault.moveToFolder(a.id, 'Calculus');
    vault.moveToFolder(b.id, 'Calculus/Limits');
    vault.createFolder('Empty');
    // A folder holding only a fleeting note does not show among sources.
    final f = vault.capture('A thought');
    vault.moveToFolder(f.id, 'Thoughts');
    final state = AppState(vault)..select(Section.sources);
    await _pump(tester, state);

    double top(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
    expect(find.byKey(const Key('list-folder-Calculus')), findsOneWidget);
    expect(
      find.byKey(const Key('list-folder-Calculus/Limits')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('list-folder-Empty')), findsOneWidget);
    expect(find.byKey(const Key('list-folder-Thoughts')), findsNothing);
    // Folder, its subfolder, its notes; unfiled notes last; indented inside.
    expect(
      top('list-folder-Calculus'),
      lessThan(top('list-folder-Calculus/Limits')),
    );
    expect(
      top('list-folder-Calculus/Limits'),
      lessThan(top('note-row-${b.id}')),
    );
    expect(top('note-row-${b.id}'), lessThan(top('note-row-${a.id}')));
    expect(
      tester.getTopLeft(find.text('Book b2021')).dx,
      greaterThan(tester.getTopLeft(find.text('Book a2020')).dx),
    );

    // Click folds the folder and everything in it.
    await tester.tap(find.byKey(const Key('list-folder-Calculus')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('note-row-${a.id}')), findsNothing);
    expect(find.byKey(const Key('list-folder-Calculus/Limits')), findsNothing);
    await tester.tap(find.byKey(const Key('list-folder-Calculus')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('note-row-${a.id}')), findsOneWidget);

    // New folder from the header.
    await tester.tap(find.byKey(const Key('list-new-folder')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Physics');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vault.folders, contains('Physics'));
    expect(find.byKey(const Key('list-folder-Physics')), findsOneWidget);
  });

  testWidgets('drag a literature note onto a folder, and back out', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(_cite('a2020'));
    final lit = vault.addLiterature('Own words.', referenceId: ref.id);
    vault.createFolder('Reading');
    final state = AppState(vault)..select(Section.literature);
    await _pump(tester, state);

    Future<void> drag(Finder from, Finder to) async {
      final g = await tester.startGesture(
        tester.getCenter(from),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await g.moveBy(const Offset(0, 20));
      await tester.pump();
      await g.moveTo(tester.getCenter(to));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
    }

    await drag(
      find.byKey(Key('note-row-${lit.id}')),
      find.byKey(const Key('list-folder-Reading')),
    );
    expect(vault.byId(lit.id)!.folder, 'Reading');

    // While dragging, a drop zone at the top takes it out of folders.
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(Key('note-row-${lit.id}'))),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await g.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(find.byKey(const Key('list-unfile')), findsOneWidget);
    await g.moveTo(tester.getCenter(find.byKey(const Key('list-unfile'))));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(vault.byId(lit.id)!.folder, isNull);
    expect(find.byKey(const Key('list-unfile')), findsNothing);
  });
}

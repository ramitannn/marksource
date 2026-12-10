import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/ui/note/note_editor.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for the native picker and the OS "open file" call.
class FakeFiles implements FileActions {
  String? nextPick;
  final opened = <String>[];

  @override
  Future<String?> pickPdf() async => nextPick;

  @override
  Future<String?> pickImage() async => nextPick;
  @override
  Future<String?> pickFolder() async => nextPick;
  @override
  Future<String?> pickAttachment() async => nextPick;

  @override
  Future<void> reveal(String path) async {}
  @override
  Future<void> open(String path) async => opened.add(path);

  @override
  bool exists(String path) => true;

  @override
  bool get canOpenExternally => true;
}

void main() {
  testWidgets('insert image writes a file URI; missing file says so', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault();
    final f = vault.capture('before');
    final files = FakeFiles()..nextPick = r'C:\no such dir\my diagram.png';
    // Inbox, not Capture, beside the note: Capture has its own toolbar.
    final state = AppState(vault, files: files)
      ..sourceMode = true
      ..select(Section.inbox)
      ..open(f.id);
    await tester.pumpWidget(MarksourceApp(state: state));

    state.startEdit();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-menu-figure')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('figure-skip-caption')));
    await tester.pumpAndSettle();

    // The file does not exist, so Live shows a clear placeholder at once.
    expect(find.text('Image not found: my diagram'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit-save')));
    await tester.pumpAndSettle();
    expect(
      vault.byId(f.id)!.body,
      'before\n\n![my diagram](file:///C:/no%20such%20dir/my%20diagram.png)',
    );
  });

  testWidgets('add a source with a PDF, then open it', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final files = FakeFiles()
      ..nextPick = r'C:\papers\how_to-take_smart_notes.pdf';
    final state = AppState(Vault(), files: files)..select(Section.sources);
    await tester.pumpWidget(MarksourceApp(state: state));

    await tester.tap(find.byKey(const Key('add-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('source-choose-pdf')));
    await tester.pumpAndSettle();

    // Title comes from the file name; key follows the author and year.
    expect(find.text('how to take smart notes'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('source-author')),
      'Sonke Ahrens',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Year'), '2017');
    await tester.pump();
    expect(find.text('ahrens2017'), findsOneWidget);

    await tester.tap(find.byKey(const Key('source-save')));
    await tester.pumpAndSettle();

    final ref = state.vault.findReference('ahrens2017')!;
    expect(ref.pdfPath, r'C:\papers\how_to-take_smart_notes.pdf');
    expect(state.openNoteId, ref.id);
    expect(find.text('how_to-take_smart_notes.pdf'), findsOneWidget);

    await tester.tap(find.byKey(const Key('open-pdf')));
    expect(files.opened, [r'C:\papers\how_to-take_smart_notes.pdf']);
  });

  testWidgets('duplicate citation key is refused in the dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault()
      ..addReference(
        const Citation(
          author: 'X',
          title: 'Old',
          sourceType: 'book',
          citationKey: 'ahrens2017',
        ),
      );
    final state = AppState(vault, files: FakeFiles())..select(Section.sources);
    await tester.pumpWidget(MarksourceApp(state: state));

    await tester.tap(find.byKey(const Key('add-source')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('source-title')), 'New');
    await tester.enterText(
      find.byKey(const Key('source-author')),
      'Sonke Ahrens',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Year'), '2017');
    await tester.pump();
    await tester.tap(find.byKey(const Key('source-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('already exists'), findsOneWidget);
    expect(vault.notes.length, 1);
  });

  testWidgets('capture reaches the inbox and the badge updates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final state = AppState(Vault());
    await tester.pumpWidget(MarksourceApp(state: state));

    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      'A thought',
    );
    await tester.tap(find.text('Save to inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Captured. 1 in inbox.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-inbox')));
    await tester.pumpAndSettle();
    expect(find.text('A thought'), findsOneWidget);

    await tester.tap(find.text('A thought'));
    await tester.pumpAndSettle();
    expect(find.text('Links 0  ·  Backlinks 0'), findsOneWidget);
    expect(find.text('Nothing links here yet.'), findsNothing);
    await tester.tap(find.byKey(const Key('links-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing links here yet.'), findsOneWidget);
    expect(state.recent.single.body, 'A thought');
  });

  testWidgets('local graph shows the neighbourhood and opens notes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'A',
        title: 'Book',
        sourceType: 'book',
        citationKey: 'a1',
      ),
    );
    final lit = vault.addLiterature('Literature note', referenceId: ref.id);
    final state = AppState(vault)..open(lit.id);

    await tester.pumpWidget(MarksourceApp(state: state));
    // Local graph lives in the note's "..." menu.
    await tester.tap(find.byKey(const Key('note-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-graph')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local-graph')), findsOneWidget);
    expect(find.text('2 links'), findsOneWidget);

    // Back to the note text.
    await tester.tap(find.byKey(const Key('toggle-graph')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local-graph')), findsNothing);
  });

  testWidgets('edit a note in Markdown and see it rendered', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault();
    final f = vault.capture('plain thought');
    final state = AppState(vault)
      ..sourceMode = true
      ..open(f.id);

    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.tap(find.byKey(const Key('edit-note')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit-title')), findsNothing); // fleeting

    // Live, like Capture: no split preview; the paragraph renders as soon
    // as it is finished.
    expect(find.byKey(const Key('live-preview')), findsNothing);
    // Capture sits beside the note here, with its own live editor.
    await tester.enterText(
      find.descendant(
        of: find.byType(NoteEditor),
        matching: find.byKey(const Key('live-block-input')),
      ),
      'a **bold** idea',
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(state.editingNoteId, f.id, reason: 'first Esc only renders');
    expect(find.textContaining('**', findRichText: true), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(state.editingNoteId, isNull);
    expect(vault.byId(f.id)!.body, 'a **bold** idea');
    // Rendered, not raw: the asterisks are gone.
    expect(find.textContaining('**', findRichText: true), findsNothing);
    expect(find.textContaining('bold', findRichText: true), findsWidgets);
  });

  testWidgets('panes resize by dragging seams, double-click resets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault();
    final f = vault.capture('thought');
    final state = AppState(vault)
      ..sourceMode = true
      ..select(Section.inbox)
      ..open(f.id);
    await tester.pumpWidget(MarksourceApp(state: state));

    await tester.drag(
      find.byKey(const Key('resize-list')),
      const Offset(100, 0),
    );
    await tester.pumpAndSettle();
    expect(state.listWidth, closeTo(AppState.listWidthDefault + 100, 1));

    await tester.drag(
      find.byKey(const Key('resize-sidebar')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    // Dragged past the threshold: folds to icons.
    expect(state.sidebarExpanded, isFalse);
    expect(find.text('Favourites'), findsNothing);

    // Dragging the icon strip wider opens it again, at least at the minimum.
    await tester.drag(
      find.byKey(const Key('resize-sidebar')),
      const Offset(100, 0),
    );
    await tester.pumpAndSettle();
    expect(state.sidebarExpanded, isTrue);
    expect(state.sidebarWidth, AppState.sidebarWidthMin);

    // Small drag that stays above the threshold just clamps at the minimum.
    await tester.drag(
      find.byKey(const Key('resize-sidebar')),
      const Offset(-30, 0),
    );
    await tester.pumpAndSettle();
    expect(state.sidebarExpanded, isTrue);
    expect(state.sidebarWidth, AppState.sidebarWidthMin);

    // List cannot squeeze the note pane below its minimum.
    await tester.drag(
      find.byKey(const Key('resize-list')),
      const Offset(2000, 0),
    );
    await tester.pumpAndSettle();
    expect(state.listWidth, lessThanOrEqualTo(1400 - 180 - 380));

    // Double-click resets, which also leaves room for a side-by-side editor.
    final listHandle = find.byKey(const Key('resize-list'));
    await tester.tap(listHandle);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(listHandle);
    await tester.pumpAndSettle();
    expect(state.listWidth, AppState.listWidthDefault);
  });

  testWidgets('reference notes have no edit button', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'A',
        title: 'Book',
        sourceType: 'book',
        citationKey: 'a1',
      ),
    );
    await tester.pumpWidget(
      MarksourceApp(state: AppState(vault)..open(ref.id)),
    );
    expect(find.byKey(const Key('edit-note')), findsNothing);
  });

  testWidgets('sidebar collapses to icons', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MarksourceApp(state: AppState(Vault())));
    expect(find.text('Favourites'), findsOneWidget);

    await tester.tap(find.byTooltip('Collapse sidebar (Ctrl+\\)'));
    await tester.pumpAndSettle();
    expect(find.text('Favourites'), findsNothing);
    expect(find.byTooltip('Expand sidebar (Ctrl+\\)'), findsOneWidget);
  });
}

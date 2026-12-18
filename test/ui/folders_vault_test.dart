import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/shell/vault_root.dart';
import 'package:material_ui/material_ui.dart';

class _Files implements FileActions {
  String? nextFolder;
  @override
  Future<String?> pickPdf() async => null;
  @override
  Future<String?> pickImage() async => null;
  @override
  Future<String?> pickFolder() async => nextFolder;
  @override
  Future<String?> pickAttachment() async => null;
  @override
  Future<void> reveal(String path) async {}
  @override
  Future<void> open(String path) async {}
  @override
  bool exists(String path) => true;
  @override
  bool get canOpenExternally => true;
}

void _size(WidgetTester tester) {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'folders: every kind of note in one tree; create, move, fold, delete',
    (tester) async {
      _size(tester);
      final vault = Vault();
      final n = vault.capture('Chain rule question');
      final ref = vault.addReference(
        const Citation(
          author: 'Stewart',
          title: 'Calculus',
          sourceType: 'book',
          citationKey: 'stewart2015',
        ),
      );
      final lit = vault.addLiterature('Own words.', referenceId: ref.id);
      final state = AppState(vault)..select(Section.folders);
      await tester.pumpWidget(MarksourceApp(state: state));
      await tester.pumpAndSettle();
      // Fleeting notes start folded; unfold them.
      expect(find.byKey(Key('note-row-${n.id}')), findsNothing);
      await tester.tap(find.byKey(const Key('list-type-fleeting')));
      await tester.pumpAndSettle();
      // One section per kind, in pipeline order, each holding its notes.
      for (final id in [n.id, ref.id, lit.id]) {
        expect(find.byKey(Key('note-row-$id')), findsOneWidget);
      }
      double y(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      expect(y('list-type-fleeting'), lessThan(y('note-row-${n.id}')));
      expect(y('note-row-${n.id}'), lessThan(y('list-type-reference')));
      expect(y('list-type-reference'), lessThan(y('note-row-${ref.id}')));
      expect(y('note-row-${ref.id}'), lessThan(y('list-type-literature')));
      expect(find.byKey(const Key('list-type-permanent')), findsNothing);
      // A section folds.
      await tester.tap(find.byKey(const Key('list-type-reference')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('note-row-${ref.id}')), findsNothing);
      await tester.tap(find.byKey(const Key('list-type-reference')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('list-new-folder')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('folder-name')), 'bad:name');
      await tester.tap(find.byKey(const Key('folder-name-ok')));
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot contain'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('folder-name')),
        'Calculus/Derivatives',
      );
      await tester.tap(find.byKey(const Key('folder-name-ok')));
      await tester.pumpAndSettle();
      expect(vault.folders, ['Calculus', 'Calculus/Derivatives']);
      // Empty folders show once, after the sections.
      expect(find.byKey(const Key('list-folder-Calculus')), findsOneWidget);
      expect(
        find.byKey(const Key('list-folder-Calculus/Derivatives')),
        findsOneWidget,
      );
      expect(y('note-row-${lit.id}'), lessThan(y('list-folder-Calculus')));

      // Move the note from its header menu: it shows inside the folder.
      state.open(n.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('move-to-Calculus/Derivatives')));
      await tester.pumpAndSettle();
      expect(n.folder, 'Calculus/Derivatives');
      expect(find.textContaining('in Calculus/Derivatives'), findsOneWidget);
      double top(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      // Now it holds a fleeting note: it shows in that section only.
      expect(
        top('list-folder-@fleeting|Calculus/Derivatives'),
        lessThan(top('note-row-${n.id}')),
      );
      expect(top('note-row-${n.id}'), lessThan(top('note-row-${ref.id}')));
      expect(find.byKey(const Key('list-folder-Calculus')), findsNothing);

      // Fold the top folder; the folder menu's Open unfolds the way down.
      await tester.tap(find.byKey(const Key('list-folder-@fleeting|Calculus')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('note-row-${n.id}')), findsNothing);
      state.showFolder('Calculus/Derivatives');
      await tester.pumpAndSettle();
      expect(find.byKey(Key('note-row-${n.id}')), findsOneWidget);

      // Delete from the folder's "...": the note moves up, nothing is lost.
      await tester.tap(find.byKey(const Key('folder-more-Calculus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu-folder-delete')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No note is deleted'), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder-delete-ok')));
      await tester.pumpAndSettle();
      expect(vault.folders, isEmpty);
      expect(n.folder, isNull);
      expect(vault.notes, hasLength(3));
    },
  );

  testWidgets('inbox and permanent lists are folder trees too', (tester) async {
    _size(tester);
    final vault = Vault();
    final f = vault.capture('Filed thought');
    vault.moveToFolder(f.id, 'Ideas');
    final state = AppState(vault)..select(Section.inbox);
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('list-folder-Ideas')), findsOneWidget);
    expect(find.byKey(const Key('list-new-folder')), findsOneWidget);
    state.select(Section.notes);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('list-new-folder')), findsOneWidget);
    expect(
      find.byKey(const Key('list-folder-Ideas')),
      findsNothing,
      reason: 'holds no permanent note',
    );
  });

  testWidgets('every save also updates the Markdown copy', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('marksource_ui_export');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(
      Directory('${tmp.path}${Platform.pathSeparator}V'),
    );
    final vault = Vault();
    final state = AppState(vault, store: store);
    final n = vault.capture('Mirror me');
    vault.moveToFolder(n.id, 'Inbox items');
    await tester.pump(); // change events arrive on the next microtask
    await tester.pump(
      Duration.zero,
    ); // both changes share one save, on a zero timer
    final dir = Directory(
      '${store.notesDir.path}${Platform.pathSeparator}Inbox items',
    );
    final files = dir.listSync().whereType<File>().toList();
    expect(files.single.readAsStringSync(), contains('Mirror me'));
    expect(state.exportWarning, isNull);
    state.dispose();
  });

  testWidgets('changes made by one action share one save', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('marksource_one_save');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = _CountingStore(
      Directory('${tmp.path}${Platform.pathSeparator}V'),
    );
    final vault = Vault();
    final state = AppState(vault, store: store);
    final ids = [for (var i = 0; i < 20; i++) vault.capture('Note $i').id];
    await tester.pump(Duration.zero);
    expect(store.saves, 1);

    // Moving a selection is one change per note, still one save.
    state.moveNotesToFolder(ids, 'Batch');
    await tester.pump(Duration.zero);
    expect(store.saves, 2);
    expect(store.load().notes.where((n) => n.folder == 'Batch'), hasLength(20));

    // A save still waiting on its timer is written by flushSaves, as
    // before a backup. (pump() delivers the change but runs no timer.)
    vault.capture('Last thought');
    await tester.pump();
    expect(store.saves, 2);
    state.flushSaves();
    expect(store.saves, 3);
    expect(store.load().notes, hasLength(21));
    state.dispose();
  });

  testWidgets(
    'change vault folder: move to an empty folder, then switch back',
    (tester) async {
      _size(tester);
      final tmp = Directory.systemTemp.createTempSync('marksource_switch');
      addTearDown(() => tmp.deleteSync(recursive: true));
      String sub(String name) => '${tmp.path}${Platform.pathSeparator}$name';

      final first = VaultStore(Directory(sub('First')));
      final vault = Vault()..capture('Lives in the first vault');
      first.save(vault);
      final files = _Files();
      final config = AppConfig(File(sub('config.json')));
      final state = AppState(vault, store: first, files: files);

      await tester.pumpWidget(
        VaultRoot(initial: state, config: config, files: files),
      );
      await tester.pumpAndSettle();

      Future<void> change(String path) async {
        files.nextFolder = path;
        tester
            .widget<MarksourceApp>(find.byType(MarksourceApp))
            .state
            .openSettings();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings-cat-files')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('setting-change-vault')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('vault-move-ok')));
        await tester.pumpAndSettle();
      }

      // Empty folder: the vault is copied there and opened.
      await change(sub('Second'));
      var open = tester.widget<MarksourceApp>(find.byType(MarksourceApp)).state;
      expect(open.store!.dir.path, sub('Second'));
      expect(open.vault.notes.single.body, 'Lives in the first vault');
      expect(first.vaultFile.existsSync(), isTrue, reason: 'old copy kept');
      expect(config.vaultPath, Directory(sub('Second')).absolute.path);
      expect(open.store!.notesDir.existsSync(), isTrue);

      // A change in the new vault does not touch the old one.
      open.vault.capture('Only in the second');
      expect(first.load().notes, hasLength(1));

      // Folder with a vault: switch to it.
      await change(sub('First'));
      open = tester.widget<MarksourceApp>(find.byType(MarksourceApp)).state;
      expect(open.store!.dir.path, sub('First'));
      expect(open.vault.notes, hasLength(1));
    },
  );
}

class _CountingStore extends VaultStore {
  _CountingStore(super.dir);

  int saves = 0;

  @override
  void save(Vault vault) {
    saves++;
    super.save(vault);
  }
}

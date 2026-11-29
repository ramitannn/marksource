import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';
import 'package:zettel_app/platform/app_config.dart';
import 'package:zettel_app/platform/files.dart';
import 'package:zettel_app/platform/store.dart';
import 'package:zettel_app/ui/vault_root.dart';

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
    'folders: create, move a note in from its header, browse, delete',
    (tester) async {
      _size(tester);
      final vault = Vault();
      final n = vault.capture('Chain rule question');
      final state = AppState(vault)..select(Section.folders);
      await tester.pumpWidget(ZettelApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new-folder')));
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
      expect(find.byKey(const Key('folder-Calculus')), findsOneWidget);

      // Move the note from its header menu.
      state.open(n.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('move-to-Calculus/Derivatives')));
      await tester.pumpAndSettle();
      expect(n.folder, 'Calculus/Derivatives');
      expect(find.textContaining('in Calculus/Derivatives'), findsOneWidget);

      // Browse down and back up with the breadcrumb.
      await tester.tap(find.byKey(const Key('folder-Calculus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder-Calculus/Derivatives')));
      await tester.pumpAndSettle();
      expect(state.currentFolder, 'Calculus/Derivatives');
      expect(find.text('Chain rule question'), findsWidgets);
      await tester.tap(find.byKey(const Key('crumb-top')));
      await tester.pumpAndSettle();
      expect(state.currentFolder, isNull);

      // Delete: the note moves up, nothing is lost.
      await tester.tap(find.byTooltip('Folder actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder-delete')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No note is deleted'), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder-delete-ok')));
      await tester.pumpAndSettle();
      expect(vault.folders, isEmpty);
      expect(n.folder, isNull);
      expect(vault.notes, hasLength(1));
    },
  );

  testWidgets('every save also updates the Markdown copy', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('zettel_ui_export');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(
      Directory('${tmp.path}${Platform.pathSeparator}V'),
    );
    final vault = Vault();
    final state = AppState(vault, store: store);
    final n = vault.capture('Mirror me');
    vault.moveToFolder(n.id, 'Inbox items');
    await tester.pump(); // change events arrive on the next microtask
    final dir = Directory(
      '${store.notesDir.path}${Platform.pathSeparator}Inbox items',
    );
    final files = dir.listSync().whereType<File>().toList();
    expect(files.single.readAsStringSync(), contains('Mirror me'));
    expect(state.exportWarning, isNull);
    state.dispose();
  });

  testWidgets(
    'change vault folder: move to an empty folder, then switch back',
    (tester) async {
      _size(tester);
      final tmp = Directory.systemTemp.createTempSync('zettel_switch');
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
        tester.widget<ZettelApp>(find.byType(ZettelApp)).state.openSettings();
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
      var open = tester.widget<ZettelApp>(find.byType(ZettelApp)).state;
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
      open = tester.widget<ZettelApp>(find.byType(ZettelApp)).state;
      expect(open.store!.dir.path, sub('First'));
      expect(open.vault.notes, hasLength(1));
    },
  );
}

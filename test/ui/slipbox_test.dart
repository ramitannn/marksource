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

void main() {
  testWidgets('slipboxes: make one, switch back and forth, each with its '
      'own notes; forget one; refuse a folder of other files', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('marksource_slipboxes');
    addTearDown(() => tmp.deleteSync(recursive: true));
    String sub(String name) => '${tmp.path}${Platform.pathSeparator}$name';

    final first = VaultStore(Directory(sub('Calculus')));
    final vault = Vault()..capture('A limit thought');
    first.save(vault);
    final files = _Files();
    final config = AppConfig(File(sub('config.json')));
    await tester.pumpWidget(
      VaultRoot(
        initial: AppState(vault, store: first, files: files),
        config: config,
        files: files,
        defaultParent: sub('Slipboxes'),
      ),
    );
    await tester.pumpAndSettle();
    AppState open() =>
        tester.widget<MarksourceApp>(find.byType(MarksourceApp)).state;
    expect(config.slipboxes, hasLength(1), reason: 'the open one is listed');

    Future<void> menu() async {
      await tester.tap(find.byKey(const Key('slipbox-switcher')));
      await tester.pumpAndSettle();
    }

    // New slipbox: a bad name is refused in the dialog, a good one opens.
    await menu();
    await tester.tap(find.byKey(const Key('slipbox-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('slipbox-name')), 'a:b');
    await tester.pump();
    await tester.tap(find.byKey(const Key('slipbox-create')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('slipbox-error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('slipbox-name')), 'Physics');
    await tester.pump();
    await tester.tap(find.byKey(const Key('slipbox-create')));
    await tester.pumpAndSettle();
    final physics = sub('Slipboxes${Platform.pathSeparator}Physics');
    expect(open().store!.dir.path, physics);
    expect(open().vault.notes, isEmpty, reason: 'its own, empty area');
    expect(
      File('$physics${Platform.pathSeparator}vault.json').existsSync(),
      isTrue,
    );
    expect(find.text('Physics'), findsWidgets);
    open().vault.capture('A force thought');
    await tester.pumpAndSettle();

    // Switch back: the first slipbox's notes, not the second's.
    await menu();
    expect(find.byKey(const Key('slipbox-item-1')), findsOneWidget);
    await tester.tap(find.text('Calculus').last);
    await tester.pumpAndSettle();
    expect(open().vault.notes.single.body, 'A limit thought');
    expect(config.vaultPath, Directory(sub('Calculus')).absolute.path);

    // And forth again: the second kept its own note.
    await menu();
    await tester.tap(find.text('Physics').last);
    await tester.pumpAndSettle();
    expect(open().vault.notes.single.body, 'A force thought');

    // A folder holding other files is never made a slipbox.
    final other = Directory(sub('Photos'))..createSync();
    File('${other.path}${Platform.pathSeparator}a.jpg').writeAsStringSync('x');
    files.nextFolder = other.path;
    await menu();
    await tester.tap(find.byKey(const Key('slipbox-open-folder')));
    await tester.pumpAndSettle();
    expect(find.text('Slipbox not opened'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(open().store!.dir.path, physics);

    // Forget the first: off the list, folder and notes untouched.
    await menu();
    await tester.tap(find.byKey(const Key('slipbox-forget-0')));
    await tester.pumpAndSettle();
    expect(config.slipboxes, hasLength(1));
    expect(first.vaultFile.existsSync(), isTrue);
  });

  testWidgets('theme and layout are app-wide: switching slipboxes keeps '
      'them; favourites stay per slipbox', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('marksource_shared_prefs');
    addTearDown(() => tmp.deleteSync(recursive: true));
    String sub(String name) => '${tmp.path}${Platform.pathSeparator}$name';

    // The second slipbox was last used with another theme and a favourite.
    final second = VaultStore(Directory(sub('Physics')));
    final physics = Vault();
    final fav = physics.capture('Momentum');
    second
      ..save(physics)
      ..saveSettings({
        'theme': 'daylight',
        'sidebarWidth': 300.0,
        'favourites': [fav.id],
      });

    final first = VaultStore(Directory(sub('Calculus')));
    final vault = Vault()..capture('A limit thought');
    first.save(vault);
    final files = _Files();
    final config = AppConfig(File(sub('config.json')));
    await tester.pumpWidget(
      VaultRoot(
        initial: AppState(vault, store: first, files: files)
          ..themeId = 'ember'
          ..sidebarWidth = 260,
        config: config,
        files: files,
        defaultParent: sub('Slipboxes'),
      ),
    );
    await tester.pumpAndSettle();
    AppState open() =>
        tester.widget<MarksourceApp>(find.byType(MarksourceApp)).state;

    open().notifyListeners(); // a setting change writes the shared part
    expect(config.preferences['theme'], 'ember');

    expect(await open().openVaultAt!(second.dir.path, copy: false), isNull);
    await tester.pumpAndSettle();
    expect(open().store!.dir.path, second.dir.path);
    expect(open().themeId, 'ember', reason: 'theme follows the app');
    expect(open().sidebarWidth, 260);
    expect(open().isFavourite(fav.id), isTrue, reason: 'its own favourites');
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/shell/vault_root.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tmp;
  late VaultStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('marksource_disk_reload');
    store = VaultStore(Directory('${tmp.path}${Platform.pathSeparator}Box'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<VaultRootState> start(WidgetTester tester, Vault vault) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store.save(vault);
    await tester.pumpWidget(
      VaultRoot(initial: AppState(store.load(), store: store)),
    );
    await tester.pumpAndSettle();
    return tester.state<VaultRootState>(find.byType(VaultRoot));
  }

  AppState open(WidgetTester tester) =>
      tester.widget<MarksourceApp>(find.byType(MarksourceApp)).state;

  /// Another writer (a script, a sync tool) adding a note to vault.json.
  void writeOutside(String body) {
    final other = VaultStore(store.dir);
    other.save(other.load()..capture(body));
  }

  testWidgets('an outside change reloads the slipbox and keeps the open '
      'note; the app\'s own saves do not', (tester) async {
    final root = await start(tester, Vault()..capture('mine'));
    final mine = open(tester).vault.notes.single.id;
    open(tester).open(mine);
    await tester.pumpAndSettle();

    // The app's own save is not an outside change.
    open(tester).vault.addKeywords(mine, ['kept']);
    open(tester).flushSaves();
    final before = open(tester);
    root.reloadIfChanged();
    await tester.pumpAndSettle();
    expect(identical(open(tester), before), isTrue, reason: 'no reload');

    writeOutside('from a script');
    root.reloadIfChanged();
    await tester.pumpAndSettle();
    final now = open(tester);
    expect(identical(now, before), isFalse, reason: 'reloaded');
    expect(now.vault.notes.map((n) => n.body), contains('from a script'));
    expect(now.openNoteId, mine, reason: 'the open note stays open');
    expect(now.vault.byId(mine)!.keywords, contains('kept'));
  });

  testWidgets('with unsaved text it asks first; Discard loads the new '
      'version', (tester) async {
    final root = await start(tester, Vault()..capture('mine'));
    final owner = Object();
    open(tester).registerDraft(owner, () => true);

    writeOutside('from a script');
    root.reloadIfChanged();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discard-prompt')), findsOneWidget);
    expect(open(tester).vault.notes, hasLength(1), reason: 'not yet');

    await tester.tap(find.byKey(const Key('discard-confirm')));
    await tester.pumpAndSettle();
    expect(open(tester).vault.notes, hasLength(2));
  });

  testWidgets('an unreadable outside change stops saves until the file is '
      'fixed', (tester) async {
    final root = await start(tester, Vault()..capture('mine'));
    store.vaultFile.writeAsStringSync('{ not json');
    root.reloadIfChanged();
    await tester.pumpAndSettle();
    final state = open(tester);
    expect(state.holdSaves, isNotNull);

    // An action in the app must not write over the broken file.
    state.vault.capture('typed in the app');
    state.flushSaves();
    await tester.pumpAndSettle();
    expect(store.vaultFile.readAsStringSync(), '{ not json');
    expect(state.saveError, isNotNull);

    // Fixing the file reloads, and saving works again.
    VaultStore(store.dir).save(Vault()..capture('mine'));
    root.reloadIfChanged();
    await tester.pumpAndSettle();
    expect(open(tester).holdSaves, isNull);
    expect(open(tester).vault.notes.single.body, 'mine');
  });
}

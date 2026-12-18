import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/store.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('marksource_worker'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Every .md under `Notes/`, by path relative to it, with its text.
  Map<String, String> notesOn(Directory dir) {
    final root = Directory('${dir.path}${Platform.pathSeparator}Notes');
    return {
      for (final f in root.listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.md'))
          f.path.substring(root.path.length + 1).replaceAll(r'\', '/'): f
              .readAsStringSync(),
    };
  }

  test('the background copy writes what the foreground one would, and '
      'catches up after a burst of changes', () async {
    final store = VaultStore(Directory('${tmp.path}/Box'));
    final vault = Vault();
    final a = vault.capture('First thought');
    vault.capture('Second thought');
    store.save(vault);
    final state = AppState(store.load(), store: store)
      ..backgroundExport = true
      ..exportMarkdown();
    await state.exportIdle;
    expect(notesOn(store.dir), hasLength(2));

    // A burst: each change saves; the exports collapse.
    // Changes reach the state as stream events; the save runs on a
    // zero-delay timer, as in the app.
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 1));
    for (var i = 0; i < 20; i++) {
      state.vault.capture('Burst $i');
      await settle();
    }
    state.vault.editNote(a.id, body: 'First thought, edited');
    await settle();
    await state.exportIdle;

    final background = notesOn(store.dir);
    expect(background, hasLength(22));
    expect(background.values.any((t) => t.contains('edited')), isTrue);

    // Same files as the synchronous export of the same vault.
    final expected = buildMarkdownExport(state.vault).files
        .map((k, v) => MapEntry(k.substring('Notes/'.length), v));
    expect(background, expected);
    expect(state.exportWarning, isNull);
    state.dispose();
  });
}

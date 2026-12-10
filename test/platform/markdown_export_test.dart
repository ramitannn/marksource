import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/store.dart';

String _sep(String rel) => rel.replaceAll('/', Platform.pathSeparator);

void main() {
  late Directory tmp;
  late VaultStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('marksource_export_test');
    store = VaultStore(Directory('${tmp.path}${Platform.pathSeparator}V'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  File file(String rel) =>
      File('${store.dir.path}${Platform.pathSeparator}${_sep(rel)}');

  test('file names are safe and unique', () {
    expect(safeFileName('What? A: "test" / [x]#1'), 'What A test x 1');
    expect(safeFileName('  ...  '), 'Untitled');
    expect(safeFileName('CON'), '_CON');
    final v = Vault();
    final a = v.addReference(
      const Citation(
        author: 'A',
        title: 'Same',
        sourceType: 'book',
        citationKey: 'a',
      ),
    );
    final b = v.addLiterature('x', referenceId: a.id);
    v.editNote(b.id, title: 'Same', body: 'x');
    expect(buildMarkdownExport(v).files.keys, [
      'Notes/Same.md',
      'Notes/Same (2).md',
    ]);
  });

  test('a note in a folder: front matter, figure path, links', () {
    final v = Vault();
    final ref = v.addReference(
      const Citation(
        author: 'James Stewart',
        title: 'Calculus',
        year: 2015,
        sourceType: 'book',
        citationKey: 'stewart2015',
      ),
    );
    v.attachPdf(ref.id, 'files/stewart.pdf');
    final lit = v.addLiterature(
      'See ![graph](files/g.png "Figure 1: secants")',
      referenceId: ref.id,
    );
    v.editNote(
      lit.id,
      title: 'Secants',
      body: 'See ![graph](files/g.png "Figure 1: secants")',
    );
    v.addKeywords(lit.id, ['exam: limits']);
    v.moveToFolder(lit.id, 'Calculus/Limits');

    final out = buildMarkdownExport(v);
    final md = out.files['Notes/Calculus/Limits/Secants.md']!;
    expect(md, startsWith('---\nid: "${lit.id}"\ntype: literature\n'));
    expect(md, contains('keywords:\n  - "exam: limits"\n'));
    expect(md, contains('# Secants'));
    // Three folders deep, so three levels up to files/.
    expect(md, contains('](../../../files/g.png "Figure 1: secants")'));
    expect(md, contains('## Links\n\n- [[Calculus]]: cites'));
    expect(out.dirs, {'Notes', 'Notes/Calculus', 'Notes/Calculus/Limits'});

    final source = out.files['Notes/Calculus.md']!;
    expect(source, contains('author: "James Stewart"'));
    expect(source, contains('[PDF: stewart.pdf](../files/stewart.pdf)'));
  });

  test('fleeting notes are named by date and first words', () {
    final v = Vault()..capture('# Why is sin x over x\nmore');
    final name = buildMarkdownExport(v).files.keys.single;
    expect(name, matches(RegExp(r'^Notes/\d{4}-\d\d-\d\d \d{4} Why is sin x')));
  });

  test('the mirror writes, follows renames and moves, keeps your files', () {
    final v = Vault();
    final n = v.capture('x');
    v.editNote(n.id, body: 'First');
    final perm = v.promote(n.id, title: 'Idea', body: 'Body', linksTo: {});
    store.exportMarkdown(v);
    expect(file('Notes/Idea.md').existsSync(), isTrue);

    // A file of the user's sits beside the export, and one in the way.
    file('Notes/mine.md').writeAsStringSync('my own');
    v.moveToFolder(perm.id, 'Calc');
    file('Notes/Calc/Idea.md')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('also mine');
    final skipped = store.exportMarkdown(v);
    expect(skipped, ['Notes/Calc/Idea.md']);
    expect(file('Notes/Calc/Idea.md').readAsStringSync(), 'also mine');
    expect(file('Notes/Idea.md').existsSync(), isFalse, reason: 'moved away');
    expect(file('Notes/mine.md').readAsStringSync(), 'my own');

    // Out of the way: the export lands there.
    file('Notes/Calc/Idea.md').deleteSync();
    expect(store.exportMarkdown(v), isEmpty);
    expect(file('Notes/Calc/Idea.md').readAsStringSync(), contains('# Idea'));

    // Rename the folder: old directory removed once empty.
    v.renameFolder('Calc', 'Calculus');
    store.exportMarkdown(v);
    expect(file('Notes/Calculus/Idea.md').existsSync(), isTrue);
    expect(Directory(file('Notes/Calc').path).existsSync(), isFalse);
  });

  test('a case-only rename keeps the file (Windows treats it as the same)', () {
    final v = Vault();
    final ref = v.addReference(
      const Citation(
        author: 'A',
        title: 'x',
        sourceType: 'b',
        citationKey: 'k',
      ),
    );
    final lit = v.addLiterature('body', referenceId: ref.id);
    v.editNote(lit.id, title: 'chain rule', body: 'body');
    store.exportMarkdown(v);
    v.editNote(lit.id, title: 'Chain rule', body: 'body two');
    store.exportMarkdown(v);
    final exported = store.notesDir.listSync().whereType<File>().where(
      (f) => f.path.toLowerCase().endsWith('chain rule.md'),
    );
    expect(exported, hasLength(1));
    expect(exported.single.readAsStringSync(), contains('body two'));
    expect(exported.single.path, endsWith('Chain rule.md'), reason: 'new case');
  });

  test('empty folders appear on disk, deleted ones go when empty', () {
    final v = Vault()..createFolder('Empty/Inner');
    store.exportMarkdown(v);
    expect(Directory(file('Notes/Empty/Inner').path).existsSync(), isTrue);
    v.deleteFolder('Empty');
    store.exportMarkdown(v);
    expect(Directory(file('Notes/Empty').path).existsSync(), isFalse);
  });

  test('copyVault copies everything and refuses to overwrite', () {
    final v = addCalculusSample(Vault());
    store.save(v);
    store.exportMarkdown(v);
    store.saveSettings({'readingScale': 1.15});
    final to = Directory('${tmp.path}${Platform.pathSeparator}Moved');
    expect(VaultStore.copyVault(store.dir, to), isNull);
    final moved = VaultStore(to);
    expect(moved.load().notes.length, v.notes.length);
    expect(moved.loadSettings()['readingScale'], 1.15);
    expect(moved.notesDir.existsSync(), isTrue);
    expect(store.vaultFile.existsSync(), isTrue, reason: 'original kept');
    expect(VaultStore.copyVault(store.dir, to), contains('already has'));
  });

  test('config remembers the vault folder; broken config means default', () {
    final config = AppConfig(
      File(
        '${tmp.path}${Platform.pathSeparator}cfg${Platform.pathSeparator}config.json',
      ),
    );
    expect(config.vaultPath, isNull);
    config.vaultPath = r'D:\Notes\Marksource';
    expect(config.vaultPath, r'D:\Notes\Marksource');
    config.file.writeAsStringSync('{ broken');
    expect(config.vaultPath, isNull);
  });

  test('the config from before the rename is copied over once', () {
    final sep = Platform.pathSeparator;
    final legacy = File('${tmp.path}${sep}Zettel${sep}config.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"vaultPath": "D:\\\\Old"}');
    final config = AppConfig(
      File('${tmp.path}${sep}Marksource${sep}config.json'),
    )..adoptLegacy(legacy);
    expect(config.vaultPath, r'D:\Old');
    expect(legacy.existsSync(), isTrue, reason: 'kept for older versions');

    // Once the new file exists, the old one is never read again.
    config.vaultPath = r'D:\New';
    config.adoptLegacy(legacy);
    expect(config.vaultPath, r'D:\New');

    // No old config: nothing is created.
    final fresh = AppConfig(File('${tmp.path}${sep}Fresh${sep}config.json'))
      ..adoptLegacy(File('${tmp.path}${sep}none.json'));
    expect(fresh.file.existsSync(), isFalse);
  });

  test('an export manifest under the old name is still honoured', () {
    final v = Vault();
    final n = v.capture('x');
    final perm = v.promote(n.id, title: 'Idea', body: 'Body', linksTo: {});
    store.exportMarkdown(v);
    final legacy = file('Notes/.zettel-export.json');
    file('Notes/.marksource-export.json').renameSync(legacy.path);

    // A fresh mirror reads the old manifest, so it still owns Idea.md and
    // removes it when the note goes; then only the new manifest remains.
    v.deleteNotes({perm.id});
    expect(VaultStore(store.dir).exportMarkdown(v), isEmpty);
    expect(file('Notes/Idea.md').existsSync(), isFalse);
    expect(file('Notes/.marksource-export.json').existsSync(), isTrue);
    expect(legacy.existsSync(), isFalse);
  });
}

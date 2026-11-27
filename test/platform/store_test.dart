import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/store.dart';

void main() {
  late Directory tmp;
  late VaultStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('zettel_store_test');
    store = VaultStore(Directory('${tmp.path}${Platform.pathSeparator}Zettel'));
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('missing folder loads as an empty vault and is created on save', () {
    final v = store.load();
    expect(v.notes, isEmpty);
    v.capture('first');
    store.save(v);
    expect(store.vaultFile.existsSync(), isTrue);
    expect(store.load().notes.single.body, 'first');
  });

  test('second save keeps the previous version as a backup', () {
    final v = Vault()..capture('one');
    store.save(v);
    v.capture('two');
    store.save(v);
    expect(store.backupFile.existsSync(), isTrue);
    expect(store.backupFile.readAsStringSync(), contains('one'));
    expect(store.backupFile.readAsStringSync(), isNot(contains('two')));
    expect(store.load().notes.length, 2);
  });

  test('unreadable file throws and is left untouched', () {
    store.dir.createSync(recursive: true);
    store.vaultFile.writeAsStringSync('{ not json');
    expect(store.load, throwsA(isA<VaultFormatError>()));
    expect(store.vaultFile.readAsStringSync(), '{ not json');
  });

  test('importFile copies into files/ and avoids name clashes', () {
    final src = File('${tmp.path}${Platform.pathSeparator}paper one.pdf')
      ..writeAsStringSync('%PDF-1.4');
    expect(store.importFile(src.path), 'files/paper one.pdf');
    expect(store.importFile(src.path), 'files/paper one-2.pdf');
    final copied = File(store.resolve('files/paper one.pdf'));
    expect(copied.readAsStringSync(), '%PDF-1.4');
    // Absolute paths pass through resolve unchanged.
    expect(store.resolve(src.path), src.path);
  });

  test('importFile refuses a missing source', () {
    expect(
      () => store.importFile('${tmp.path}${Platform.pathSeparator}nope.pdf'),
      throwsA(isA<FileSystemException>()),
    );
  });
}

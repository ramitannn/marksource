import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/store.dart';

void main() {
  late Directory tmp;
  late VaultStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('marksource_store_test');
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

  test('changedOnDisk sees outside writes, never its own saves', () {
    expect(store.changedOnDisk(), isFalse, reason: 'no file yet');
    final v = Vault()..capture('one');
    store.save(v);
    expect(store.changedOnDisk(), isFalse);
    VaultStore(store.dir).save(Vault()..capture('two'));
    expect(store.changedOnDisk(), isTrue);
    store.load();
    expect(store.changedOnDisk(), isFalse, reason: 'read again');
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
  test('the old default slipbox moves once to its new place', () {
    final sep = Platform.pathSeparator;
    final old = Directory('${tmp.path}${sep}Zettel');
    final to = Directory('${tmp.path}${sep}Slipboxes${sep}Slipbox');
    store.save(Vault()..capture('kept'));

    final first = VaultStore.moveLegacyDefault(old, to);
    expect(first.moved, isTrue);
    expect(first.dir.path, to.path);
    expect(old.existsSync(), isFalse);
    expect(VaultStore(to).load().notes.single.body, 'kept');

    // Nothing left to move: the new place is used, nothing happens.
    final again = VaultStore.moveLegacyDefault(old, to);
    expect((again.moved, again.dir.path), (false, to.path));

    // Both exist (an old copy restored by hand): neither is touched.
    VaultStore(old).save(Vault()..capture('other'));
    final both = VaultStore.moveLegacyDefault(old, to);
    expect(both.moved, isFalse);
    expect(VaultStore(old).load().notes.single.body, 'other');
    expect(VaultStore(to).load().notes.single.body, 'kept');
  });

  test('a moved slipbox is renamed in the config', () {
    final sep = Platform.pathSeparator;
    final config = AppConfig(File('${tmp.path}${sep}config.json'));
    config
      ..vaultPath = r'C:\Users\me\Documents\Zettel'
      ..rememberSlipbox(r'C:\Users\me\Documents\Zettel')
      ..rememberSlipbox(r'D:\Other');
    config.replacePath(
      r'c:\users\me\documents\zettel',
      r'C:\Users\me\Documents\Slipboxes\Slipbox',
    );
    expect(config.vaultPath, r'C:\Users\me\Documents\Slipboxes\Slipbox');
    expect(config.slipboxes, [
      r'C:\Users\me\Documents\Slipboxes\Slipbox',
      r'D:\Other',
    ]);
  });

  test('the old Slipboxes folder moves once, with every slipbox in it', () {
    final sep = Platform.pathSeparator;
    final old = Directory('${tmp.path}${sep}Slipboxes');
    final to = Directory('${tmp.path}${sep}_marksource');
    VaultStore(Directory('${old.path}${sep}Work')).save(Vault()..capture('w'));
    VaultStore(Directory('${old.path}${sep}Home')).save(Vault()..capture('h'));
    // An empty folder in the way (made by hand) does not stop the move.
    to.createSync();

    final first = VaultStore.moveOnce(old, to);
    expect(first.moved, isTrue);
    expect(old.existsSync(), isFalse);
    expect(
      VaultStore(Directory('${to.path}${sep}Work')).load().notes.single.body,
      'w',
    );

    // Done once: a later Slipboxes folder is left alone next to a full one.
    VaultStore(Directory('${old.path}${sep}New')).save(Vault());
    final again = VaultStore.moveOnce(old, to);
    expect(again.moved, isFalse);
    expect(old.existsSync(), isTrue);
  });

  test('paths inside a moved folder are rewritten in the config', () {
    final sep = Platform.pathSeparator;
    final config = AppConfig(File('${tmp.path}${sep}config.json'));
    config
      ..vaultPath = r'C:\Users\me\Documents\Slipboxes\The Milky Way'
      ..rememberSlipbox(r'C:\Users\me\Documents\Slipboxes\The Milky Way')
      ..rememberSlipbox(r'C:\Users\me\Documents\SlipboxesOld\X')
      ..rememberSlipbox(r'D:\Other');
    config.replacePrefix(
      r'c:\users\me\documents\slipboxes',
      r'C:\Users\me\Documents\_marksource',
    );
    expect(
      config.vaultPath,
      r'C:\Users\me\Documents\_marksource'
      '${sep}The Milky Way',
    );
    expect(config.slipboxes, [
      r'C:\Users\me\Documents\_marksource'
          '${sep}The Milky Way',
      r'C:\Users\me\Documents\SlipboxesOld\X',
      r'D:\Other',
    ]);
  });
}

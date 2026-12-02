import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/vault.dart';

void main() {
  test('names are cleaned and checked against Windows rules', () {
    expect(Vault.normaliseFolder('  Calculus / Limits '), 'Calculus/Limits');
    expect(Vault.normaliseFolder(r'a\b'), 'a/b');
    expect(Vault.normaliseFolder('  '), isNull);
    for (final bad in ['a:b', 'what?', 'CON', 'lpt1.txt', 'end.', '..']) {
      expect(
        () => Vault.normaliseFolder(bad),
        throwsA(isA<VaultRuleError>()),
        reason: bad,
      );
    }
  });

  test('create, move a note in, list by folder, parents appear', () {
    final v = Vault();
    final n = v.capture('x');
    v.moveToFolder(n.id, 'Calculus/Limits');
    expect(n.folder, 'Calculus/Limits');
    expect(v.folders, ['Calculus', 'Calculus/Limits']);
    expect(v.subfolders(null), ['Calculus']);
    expect(v.subfolders('Calculus'), ['Calculus/Limits']);
    expect(v.notesIn('Calculus'), isEmpty);
    expect(v.notesIn('Calculus', recursive: true).single, n);
    expect(v.notesIn(null), isEmpty);
    v.moveToFolder(n.id, null);
    expect(v.notesIn(null).single, n);
    expect(v.folders, contains('Calculus/Limits'), reason: 'empty stays');
  });

  test('case-only differences reuse the existing folder', () {
    final v = Vault()..createFolder('Calculus');
    expect(v.createFolder('calculus/limits'), 'Calculus/limits');
    expect(v.folders, ['Calculus', 'Calculus/limits']);
  });

  test('rename moves subfolders and notes; cannot move into itself', () {
    final v = Vault();
    final n = v.capture('x');
    v.moveToFolder(n.id, 'Maths/Limits');
    v.renameFolder('Maths', 'Calculus 1');
    expect(n.folder, 'Calculus 1/Limits');
    expect(v.folders, ['Calculus 1', 'Calculus 1/Limits']);
    expect(
      () => v.renameFolder('Calculus 1', 'Calculus 1/Inner'),
      throwsA(isA<VaultRuleError>()),
    );
    v.createFolder('Other');
    expect(
      () => v.renameFolder('Other', 'calculus 1'),
      throwsA(isA<VaultRuleError>()),
    );
  });

  test('delete moves notes up a level and never deletes a note', () {
    final v = Vault();
    final a = v.capture('a');
    final b = v.capture('b');
    v.moveToFolder(a.id, 'Calc/Limits');
    v.moveToFolder(b.id, 'Calc');
    v.deleteFolder('Calc/Limits');
    expect(a.folder, 'Calc');
    v.deleteFolder('Calc');
    expect(a.folder, isNull);
    expect(b.folder, isNull);
    expect(v.folders, isEmpty);
    expect(v.notes.length, 2);
  });

  test('folders survive save and load; bad names are dropped', () {
    final v = Vault()..createFolder('Empty one');
    final n = v.capture('x');
    v.moveToFolder(n.id, 'Calc/Limits');
    final json = jsonDecode(jsonEncode(v.toJson())) as Map<String, Object?>;
    final back = Vault.fromJson(json);
    expect(back.folders, ['Calc', 'Calc/Limits', 'Empty one']);
    expect(back.byId(n.id)!.folder, 'Calc/Limits');

    json['folders'] = ['ok', 'bad:name'];
    expect(Vault.fromJson(json).folders, ['Calc', 'Calc/Limits', 'ok']);
  });
}

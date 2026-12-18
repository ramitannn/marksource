import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/draft_export.dart';
import 'package:marksource/core/vault.dart';

void main() {
  late Vault vault;
  late Note ref;
  late Note lit;
  late Note a;
  late Note b;
  late Note c;

  setUp(() {
    vault = Vault();
    ref = vault.addReference(
      const Citation(
        author: 'Stewart',
        title: 'Calculus',
        year: 2015,
        sourceType: 'book',
        locator: 'pp. 450-460',
        citationKey: 'stewart2015',
      ),
    );
    lit = vault.addLiterature('Washers.', referenceId: ref.id);
    a = vault.promote(
      lit.id,
      title: 'Washers subtract the hole',
      body: 'Area is ![fig](files/w.png) [disk](note:${lit.id}) minus hole.',
      linksTo: {ref.id: 'The book this comes from'},
    );
    b = vault.promote(
      vault.capture('disk').id,
      title: 'Disks stack slices',
      body: 'Slices.',
      linksTo: {a.id: 'Washers build on it'},
    );
    c = vault.promote(
      vault.capture('shell').id,
      title: 'Shells wrap the axis',
      body: 'Shells.',
      linksTo: {b.id: 'Another way to slice'},
    );
  });

  test('an outline holds permanent notes in order, once each', () {
    final o = vault.newOutline(a.id);
    expect(o.title, 'Washers subtract the hole');
    vault.addToOutline(o.id, b.id);
    vault.addToOutline(o.id, c.id, at: 0);
    expect(o.parts.map((p) => p.noteId), [c.id, a.id, b.id]);
    expect(
      () => vault.addToOutline(o.id, b.id),
      throwsA(isA<VaultRuleError>()),
    );
    expect(
      () => vault.addToOutline(o.id, lit.id),
      throwsA(isA<VaultRuleError>()),
    );
    expect(() => vault.newOutline(lit.id), throwsA(isA<VaultRuleError>()));

    vault.moveInOutline(o.id, 0, 2);
    expect(o.parts.map((p) => p.noteId), [a.id, b.id, c.id]);
    vault.setBridge(o.id, 1, '  So for solids with a hole:  ');
    expect(o.parts[1].bridge, 'So for solids with a hole:');
    vault.removeFromOutline(o.id, 2);
    expect(o.parts.map((p) => p.noteId), [a.id, b.id]);
    expect(
      () => vault.renameOutline(o.id, ' '),
      throwsA(isA<VaultRuleError>()),
    );
    vault.renameOutline(o.id, 'Volumes');
    expect(o.title, 'Volumes');

    // Deleting a note takes it out of every draft.
    vault.deleteNotes([b.id]);
    expect(o.parts.map((p) => p.noteId), [a.id]);
    vault.deleteOutline(o.id);
    expect(vault.outlines, isEmpty);
  });

  test('outlines survive a save and load', () {
    final o = vault.newOutline(a.id, title: 'Volumes');
    vault
      ..addToOutline(o.id, b.id)
      ..setBridge(o.id, 1, 'Bridge.');
    final back = Vault.fromJson(vault.toJson());
    final o2 = back.outlines.single;
    expect(o2.id, o.id);
    expect(o2.title, 'Volumes');
    expect(o2.parts.map((p) => p.noteId), [a.id, b.id]);
    expect(o2.parts[1].bridge, 'Bridge.');
    // Ids stay unique after loading.
    expect(back.capture('x').id, isNot(o.id));
    // A vault without outlines writes no field.
    expect(Vault().toJson().containsKey('outlines'), isFalse);
  });

  test('export: headings, bridges, plain note links, sources', () {
    final o = vault.newOutline(a.id, title: 'Volumes');
    vault
      ..addToOutline(o.id, b.id)
      ..setBridge(o.id, 1, 'Without the hole:');
    final md = buildDraftMarkdown(vault, o);
    expect(md, startsWith('# Volumes\n'));
    expect(
      md.indexOf('## Washers subtract the hole'),
      lessThan(md.indexOf('Without the hole:')),
    );
    expect(
      md.indexOf('Without the hole:'),
      lessThan(md.indexOf('## Disks stack slices')),
    );
    expect(md, isNot(contains('note:')));
    expect(md, contains('disk minus hole'));
    expect(md, contains('](../files/w.png)'));
    // a derives from a literature note citing Stewart.
    expect(
      md,
      contains('## Sources\n\n- Stewart (2015). Calculus. pp. 450-460.'),
    );
    expect(draftFileName(o), 'Volumes.md');
  });
}

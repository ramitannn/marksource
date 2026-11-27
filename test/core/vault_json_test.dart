import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zettel_app/core/vault.dart';

/// Round-trips through real JSON text, as the store does.
Vault _roundTrip(Vault v) =>
    Vault.fromJson(jsonDecode(jsonEncode(v.toJson())) as Map<String, Object?>);

void main() {
  test('round trip keeps notes, links, keywords, citations and state', () {
    final v = Vault();
    final ref = v.addReference(
      const Citation(
        author: 'Sonke Ahrens',
        title: 'Smart Notes',
        year: 2017,
        sourceType: 'book',
        locator: 'pp. 10-20',
        citationKey: 'ahrens2017',
      ),
    );
    v.attachPdf(ref.id, 'files/smart notes.pdf');
    final lit = v.addLiterature('Own **words**.', referenceId: ref.id);
    final f1 = v.capture('Rewriting forces understanding.');
    final f2 = v.capture('Still in the inbox.');
    final perm = v.promote(
      f1.id,
      title: 'Rewriting tests understanding',
      body: 'Body.',
      linksTo: {lit.id: 'Explains why'},
    );
    v.addKeywords(perm.id, ['learning']);
    v.editNote(lit.id, title: 'Own words', body: 'Own **words**, edited.');

    final back = _roundTrip(v);

    expect(back.notes.map((n) => n.id), v.notes.map((n) => n.id));
    expect(back.links.length, v.links.length);
    final r = back.byId(ref.id)!;
    expect(r.citation!.locator, 'pp. 10-20');
    expect(r.citation!.year, 2017);
    expect(r.pdfPath, 'files/smart notes.pdf');
    expect(back.byId(perm.id)!.keywords, ['learning']);
    expect(back.byId(lit.id)!.title, 'Own words');
    expect(back.byId(lit.id)!.updated, isNotNull);
    expect(back.byId(f1.id)!.created, v.byId(f1.id)!.created);
    // Derived state survives: f1 was promoted, f2 was not.
    expect(back.inbox().map((n) => n.id), [f2.id]);
    expect(back.literatureFor(ref.id).single.id, lit.id);
    // Rules still apply after loading.
    expect(
      () => back.addReference(r.citation!),
      throwsA(isA<VaultRuleError>()),
    );
  });

  test('new ids after loading never collide with loaded ones', () {
    final v = Vault();
    final a = v.capture('a');
    final back = _roundTrip(v);
    final b = back.capture('b');
    expect(int.parse(b.id), greaterThan(int.parse(a.id)));
  });

  test('malformed files are refused, not half-loaded', () {
    Map<String, Object?> base() => Vault().toJson();

    expect(
      () => Vault.fromJson({'format': 'something-else', 'version': 1}),
      throwsA(isA<VaultFormatError>()),
    );
    expect(
      () => Vault.fromJson({...base(), 'version': Vault.formatVersion + 1}),
      throwsA(isA<VaultFormatError>()),
    );
    expect(
      () => Vault.fromJson({
        ...base(),
        'notes': [
          {'id': '1', 'type': 'bogus', 'created': '2026-01-01T00:00:00'},
        ],
      }),
      throwsA(isA<VaultFormatError>()),
    );
    expect(
      () => Vault.fromJson({
        ...base(),
        'links': [
          {'from': 'x', 'to': 'y', 'reason': 'r'},
        ],
      }),
      throwsA(isA<VaultFormatError>()),
    );
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zettel_app/core/sample_vault.dart';
import 'package:zettel_app/core/vault.dart';

void main() {
  test('calculus sample builds under the method rules and round-trips', () {
    final v = addCalculusSample(Vault());

    int count(NoteType t) => v.notes.where((n) => n.type == t).length;
    expect(count(NoteType.reference), 3);
    expect(count(NoteType.literature), 6);
    expect(count(NoteType.permanent), 6);
    expect(count(NoteType.fleeting), 6);
    expect(v.inbox().length, 5, reason: 'one fleeting note was promoted');

    // Every permanent note links to something besides its source.
    for (final p in v.notes.where((n) => n.type == NoteType.permanent)) {
      final own = v
          .outgoing(p.id)
          .where((l) => l.reason != Vault.reasonDerivedFrom);
      expect(own, isNotEmpty, reason: p.title);
    }
    expect(v.byKeyword('exam: derivatives').length, 3);
    expect(v.keywordColor('exam: limits'), isNotNull);

    final back = Vault.fromJson(
      jsonDecode(jsonEncode(v.toJson())) as Map<String, Object?>,
    );
    expect(back.notes.length, v.notes.length);
    expect(back.links.length, v.links.length);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';

void main() {
  final v = addCalculusSample(Vault());
  List<String> labels(List<Note> ns) => [
    for (final n in ns) n.title.isNotEmpty ? n.title : n.body,
  ];

  test('part of a word is enough', () {
    expect(labels(v.search('deriv')), isNotEmpty);
    expect(
      labels(v.search('deriv')).first,
      contains('erivative'),
      reason: 'title hits rank first',
    );
  });

  test('every word must appear, in any order', () {
    final hits = v.search('tangent secant');
    expect(hits, isNotEmpty);
    for (final n in hits) {
      final text = Vault.foldForSearch('${n.title} ${n.body}');
      expect(text, contains('tangent'));
      expect(text, contains('secant'));
    }
    expect(v.search('tangent zebra'), isEmpty);
  });

  test('accents and case are ignored', () {
    expect(labels(v.search('HOPITAL')).single, contains('Hôpital'));
    expect(Vault.foldForSearch('Ærø Façade'), 'aero facade');
  });

  test('sources match on author and citation key', () {
    expect(v.search('spivak').single.type, NoteType.reference);
    expect(v.search('stewart2015').single.type, NoteType.reference);
  });

  test('keywords: partial, inside a query or on their own', () {
    expect(v.searchKeyword('exam').length, greaterThanOrEqualTo(5));
    expect(v.searchKeyword('deriv').length, 3);
    // Exact keyword first.
    expect(v.searchKeyword('proof').first.keywords, contains('proof'));
    final both = v.search('#intuit limit');
    expect(both, isNotEmpty);
    for (final n in both) {
      expect(n.keywords.any((k) => k.contains('intuit')), isTrue);
    }
  });

  test('search follows edits after it has cached a note', () {
    final v = Vault();
    final n = v.capture('Café au lait');
    expect(v.search('cafe'), hasLength(1), reason: 'accents folded');
    v.editNote(n.id, body: 'Green tea');
    expect(v.search('cafe'), isEmpty, reason: 'old text forgotten');
    expect(v.search('green'), hasLength(1));
    v.addKeywords(n.id, ['morning']);
    expect(v.search('#morn'), hasLength(1));
    v.removeKeyword(n.id, 'morning');
    expect(v.search('#morn'), isEmpty);
    v.deleteNotes([n.id]);
    expect(v.search('green'), isEmpty);
  });
}

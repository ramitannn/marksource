import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/vault.dart';

void main() {
  group('source PDFs', () {
    late Vault vault;
    late Note ref;

    setUp(() {
      vault = Vault();
      ref = vault.addReference(
        const Citation(
          author: 'A',
          title: 'Book',
          sourceType: 'book',
          citationKey: 'a1',
        ),
      );
    });

    test('attach, replace and remove on a reference', () {
      vault.attachPdf(ref.id, r'C:\papers\one.pdf');
      expect(vault.byId(ref.id)!.pdfPath, r'C:\papers\one.pdf');
      vault.attachPdf(ref.id, '/home/x/two.PDF');
      expect(vault.byId(ref.id)!.pdfPath, '/home/x/two.PDF');
      vault.detachPdf(ref.id);
      expect(vault.byId(ref.id)!.pdfPath, isNull);
    });

    test('only reference notes hold a PDF', () {
      final lit = vault.addLiterature('x', referenceId: ref.id);
      expect(
        () => vault.attachPdf(lit.id, 'a.pdf'),
        throwsA(isA<VaultRuleError>()),
      );
    });

    test('non-PDF files are rejected', () {
      expect(
        () => vault.attachPdf(ref.id, 'notes.docx'),
        throwsA(isA<VaultRuleError>()),
      );
    });
  });

  test('removeKeyword is case-insensitive and ignores unknown keywords', () {
    final vault = Vault();
    final f = vault.capture('x');
    vault.addKeywords(f.id, ['Learning', 'writing']);
    vault.removeKeyword(f.id, 'LEARNING');
    vault.removeKeyword(f.id, 'not-there');
    expect(vault.byId(f.id)!.keywords, ['writing']);
  });

  group('editNote', () {
    late Vault vault;
    late Note ref;

    setUp(() {
      vault = Vault();
      ref = vault.addReference(
        const Citation(
          author: 'A',
          title: 'Book',
          sourceType: 'book',
          citationKey: 'a1',
        ),
      );
    });

    test('edits literature title and body in place, same id', () {
      final lit = vault.addLiterature('old', referenceId: ref.id);
      vault.editNote(lit.id, title: 'New title', body: '**new**');
      final after = vault.byId(lit.id)!;
      expect(after.title, 'New title');
      expect(after.body, '**new**');
      expect(after.updated, isNotNull);
      expect(vault.notes.length, 2);
    });

    test('reference notes cannot be edited', () {
      expect(
        () => vault.editNote(ref.id, body: 'x'),
        throwsA(isA<VaultRuleError>()),
      );
    });

    test('empty body is rejected', () {
      final f = vault.capture('thought');
      expect(
        () => vault.editNote(f.id, body: '   '),
        throwsA(isA<VaultRuleError>()),
      );
      expect(vault.byId(f.id)!.body, 'thought');
    });

    test('fleeting notes cannot gain a title', () {
      final f = vault.capture('thought');
      expect(
        () => vault.editNote(f.id, title: 'T', body: 'thought'),
        throwsA(isA<VaultRuleError>()),
      );
    });

    test('editing a fleeting note keeps it in the inbox', () {
      final f = vault.capture('thought');
      vault.editNote(f.id, body: 'better thought');
      expect(vault.inbox().single.body, 'better thought');
    });
  });

  test('first permanent note may skip links only when nothing is linkable', () {
    final v = Vault();
    final a = v.capture('First idea.');
    final b = v.capture('Second idea.');
    expect(v.hasLinkTargets(excluding: a.id), isFalse);

    final first = v.promote(a.id, title: 'First', body: 'Body.', linksTo: {});
    expect(first.type, NoteType.permanent);
    expect(v.inbox().map((n) => n.id), [b.id], reason: 'a was processed');

    // Now a permanent note exists, so the rule is back.
    expect(v.hasLinkTargets(excluding: b.id), isTrue);
    expect(
      () => v.promote(b.id, title: 'Second', body: 'Body.', linksTo: {}),
      throwsA(isA<VaultRuleError>()),
    );
    final second = v.promote(
      b.id,
      title: 'Second',
      body: 'Body.',
      linksTo: {first.id: 'Builds on it'},
    );
    expect(v.outgoing(second.id).length, 2);
  });

  test('literature note promotion must link: its source is a target', () {
    final v = Vault();
    final ref = v.addReference(
      const Citation(
        author: 'A',
        title: 'T',
        sourceType: 'book',
        citationKey: 'a2020',
      ),
    );
    final lit = v.addLiterature('Words.', referenceId: ref.id);
    expect(
      () => v.promote(lit.id, title: 'X', body: 'Body.', linksTo: {}),
      throwsA(isA<VaultRuleError>()),
    );
  });
}

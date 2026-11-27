import 'package:flutter_test/flutter_test.dart';
import 'package:zettel_app/core/vault.dart';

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
}

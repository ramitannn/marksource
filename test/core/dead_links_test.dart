import 'package:flutter_test/flutter_test.dart';
import 'package:zettel_app/core/note_links.dart';
import 'package:zettel_app/core/vault.dart';

const _cite = Citation(
  author: 'Ahrens',
  title: 'Smart Notes',
  sourceType: 'book',
  citationKey: 'ahrens2017',
);

void main() {
  test('unlinkNotes keeps the text, drops the link, keeps live links', () {
    const body = r'See [My \[draft\] idea](note:1) and [other](note:2).';
    expect(
      unlinkNotes(body, (id) => id == '1'),
      'See My [draft] idea and [other](note:2).',
    );
    expect(unlinkNotes('No links here.', (_) => true), 'No links here.');
  });

  test('deleting or discarding a note strips inline links to it', () {
    final v = Vault();
    final ref = v.addReference(_cite);
    final target = v.addLiterature('Target.', referenceId: ref.id);
    final keep = v.addLiterature('Kept.', referenceId: ref.id);
    final f = v.capture('Draft');
    final a = v.addLiterature(
      'I think ${noteLinkMarkdown('My assurances', target.id)}, '
      '${noteLinkMarkdown('kept', keep.id)} and '
      '${noteLinkMarkdown('draft', f.id)}.',
      referenceId: ref.id,
    );
    v.deleteNotes([target.id]);
    expect(
      v.byId(a.id)!.body,
      'I think My assurances, [kept](note:${keep.id}) and '
      '[draft](note:${f.id}).',
    );
    v.discard(f.id);
    expect(
      v.byId(a.id)!.body,
      'I think My assurances, [kept](note:${keep.id}) and draft.',
    );
  });

  test('dead links already saved are cleaned on load; saving one back '
      'cannot bring it back', () {
    final v = Vault();
    final ref = v.addReference(_cite);
    final lit = v.addLiterature('Body.', referenceId: ref.id);
    final json = v.toJson();
    final notes = (json['notes']! as List).cast<Map<String, Object?>>();
    notes.firstWhere((n) => n['id'] == lit.id)['body'] =
        'See [gone](note:123).';
    final loaded = Vault.fromJson(json);
    expect(loaded.byId(lit.id)!.body, 'See gone.');

    loaded.editNote(lit.id, body: 'Again [gone](note:123).');
    expect(loaded.byId(lit.id)!.body, 'Again gone.');
  });
}

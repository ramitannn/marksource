import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';

const _cite = Citation(
  author: 'A',
  title: 'Source',
  sourceType: 'book',
  citationKey: 'a',
);

void main() {
  test('inline note link syntax', () {
    expect(noteLinkMarkdown(' Chain rule ', '42'), '[Chain rule](note:42)');
    expect(noteLinkMarkdown('a [b]', '42'), r'[a \[b\]](note:42)');
    expect(noteIdOf('note:42'), '42');
    expect(noteIdOf('note:'), isNull);
    expect(noteIdOf('https://example.com'), isNull);
    expect(noteIdOf('files/x.pdf'), isNull);
  });

  test('ids of inline note links, in order, no repeats', () {
    expect(
      noteLinkIds('[a](note:1) [b](note:2) [a again](note:1) [w](https://x)'),
      ['1', '2'],
    );
    expect(noteLinkIds('no links'), isEmpty);
  });

  test('export turns inline note links into relative .md links', () {
    final v = Vault();
    final ref = v.addReference(_cite);
    final a = v.addLiterature('x', referenceId: ref.id);
    final b = v.addLiterature('y', referenceId: ref.id);
    v.editNote(b.id, title: 'Chain rule', body: 'y');
    v.moveToFolder(b.id, 'Calculus/Limits');
    v.editNote(
      a.id,
      title: 'Start',
      body: 'See ${noteLinkMarkdown('the rule', b.id)} and [gone](note:999).',
    );

    final out = buildMarkdownExport(v).files['Notes/Start.md']!;
    expect(
      out,
      contains(
        'See [the rule](../Notes/Calculus/Limits/Chain%20rule.md) '
        'and gone.',
      ),
    );
    expect(out, isNot(contains('note:')));
  });

  test('deleteNotes removes any note type with its links', () {
    final v = Vault();
    final ref = v.addReference(_cite);
    final lit = v.addLiterature('x', referenceId: ref.id);
    final f = v.capture('loose');
    v.link(f.id, lit.id, 'same topic');
    expect(v.linksTouching([ref.id]), 1);
    v.deleteNotes([ref.id, 'unknown']);
    expect(v.byId(ref.id), isNull);
    expect(v.literatureFor(ref.id), isEmpty);
    expect(v.links.length, 1);
    v.deleteNotes([lit.id]);
    expect(v.links, isEmpty);
    expect(v.byId(f.id), isNotNull);
  });
}

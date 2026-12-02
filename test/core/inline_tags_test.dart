import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/inline_tags.dart';

void main() {
  test('#words are tags, in order, lower-cased, no repeats', () {
    expect(inlineTags('#Exam about #limits and #exam again'), [
      'exam',
      'limits',
    ]);
    expect(inlineTags('(#paren) [#bracket] line\n#start'), [
      'paren',
      'bracket',
      'start',
    ]);
    expect(inlineTags('#calc/limits #ε-delta #weird-'), [
      'calc/limits',
      'ε-delta',
      'weird',
    ]);
  });

  test('headings, numbers, escapes, URLs, code and math are not tags', () {
    expect(
      inlineTags(
        '# Heading\n## Sub\nissue #12, a\\#b, x#y, &#38;, '
        'example.com/#part, [see](note:1#anchor)\n'
        '`#code` and \$\\#x\$ and\n```\n#fenced\n```',
      ),
      isEmpty,
    );
  });
}

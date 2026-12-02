import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/code_fence.dart';

void main() {
  const code = 'Before\n\n```dart\nvoid main() {\nprint(1);\n}\n```\n\nAfter';

  test('inCodeFence: inside the fence, from the end of the opening line', () {
    expect(inCodeFence(code, 3), isFalse, reason: 'prose before');
    expect(inCodeFence(code, code.indexOf('```dart') + 7), isTrue);
    expect(inCodeFence(code, code.indexOf('print')), isTrue);
    final closing = code.lastIndexOf('```') + 3;
    expect(inCodeFence(code, closing), isFalse, reason: 'after closing');
    expect(inCodeFence(code, code.length), isFalse);
  });

  test('Tab with no selection inserts one level at the cursor', () {
    final e = indentCode('ab', 1, 1);
    expect(e.text, 'a  b');
    expect((e.start, e.end), (3, 3));
  });

  test('Tab on a selection indents every line it touches', () {
    const t = 'one\ntwo\nthree';
    final e = indentCode(t, 1, 6); // from "o|ne" to "tw|o"
    expect(e.text, '  one\n  two\nthree');
    expect(e.text.substring(e.start, e.end), 'ne\n  tw');
  });

  test('a selection ending at a line start leaves that line alone', () {
    const t = 'one\ntwo\nthree';
    final e = indentCode(t, 0, 8); // "one\ntwo\n"
    expect(e.text, '  one\n  two\nthree');
  });

  test('Shift+Tab outdents by up to one level and keeps the cursor', () {
    const t = '    deep\n x\nnone';
    final e = indentCode(t, 6, 6, back: true); // in "deep"
    expect(e.text, '  deep\n x\nnone');
    expect(e.start, 4);
    final all = indentCode(t, 0, t.length, back: true);
    expect(all.text, '  deep\nx\nnone');
    final tab = indentCode('\t\tx', 3, 3, back: true);
    expect(tab.text, '\tx', reason: 'a tab is one level');
  });

  test('a cursor inside removed indentation moves to the line start', () {
    final e = indentCode('    x', 1, 1, back: true);
    expect(e.text, '  x');
    expect(e.start, 0);
  });

  test('Enter keeps the indentation, one more after an opener', () {
    final keep = newlineInCode('  a = 1', 7, 7);
    expect(keep.text, '  a = 1\n  ');
    expect(keep.caret, keep.text.length);
    final open = newlineInCode('  if x {', 8, 8);
    expect(open.text, '  if x {\n    ');
    final py = newlineInCode('def f():', 8, 8);
    expect(py.text, 'def f():\n  ');
    final mid = newlineInCode('ab', 1, 1);
    expect(mid.text, 'a\nb');
    expect(mid.caret, 2);
  });
}

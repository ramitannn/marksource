import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/md_table.dart';

const _t = 'Intro\n\n| A | B |\n| --- | :-: |\n| 1 | 2 |\n\nAfter';

int _at(String s, String marker) => s.indexOf(marker);

void main() {
  gridTests();
  test('finds the table and the cell under the cursor', () {
    final t = tableAt(_t, _at(_t, '2 |') + 1)!;
    expect(t.rows, [
      ['A', 'B'],
      ['---', ':-:'],
      ['1', '2'],
    ]);
    expect((t.row, t.col), (2, 1));
    expect(_t.substring(t.start, t.end), startsWith('| A |'));
    expect(_t.substring(t.end), '\n\nAfter');
    expect(tableAt(_t, 2), isNull, reason: 'not in a table');
    expect(tableAt('| just a pipe line |', 3), isNull, reason: 'no separator');
  });

  test('template', () {
    expect(
      tableTemplate(columns: 2, rows: 1),
      '| Column 1 | Column 2 |\n| --- | --- |\n|  |  |',
    );
  });

  test('add a row under the cursor; from the header it goes first', () {
    final e = addTableRow(_t, _at(_t, '1 |'))!;
    expect(e.text, contains('| 1 | 2 |\n|  |  |\n\nAfter'));
    expect(e.text.substring(0, e.caret).endsWith('| 1 | 2 |\n| '), isTrue);
    final h = addTableRow(_t, _at(_t, 'A'))!;
    expect(h.text, contains('| --- | :-: |\n|  |  |\n| 1 | 2 |'));
  });

  test('add and delete a column, alignment kept', () {
    final e = addTableColumn(_t, _at(_t, '1 |'))!;
    expect(
      e.text,
      contains('| A | Column 3 | B |\n| --- | --- | :-: |\n| 1 |  | 2 |'),
    );
    final d = deleteTableColumn(e.text, e.caret)!;
    expect(d.text, _t);
  });

  test('delete a row, never the header', () {
    final d = deleteTableRow(_t, _at(_t, '1 |'))!;
    expect(d.text, 'Intro\n\n| A | B |\n| --- | :-: |\n\nAfter');
    expect(deleteTableRow(_t, _at(_t, 'A')), isNull);
  });

  test('Tab walks the cells, skips the separator, adds a row at the end', () {
    var e = moveTableCell(_t, _at(_t, 'A'))!;
    expect(e.text.substring(e.caret, e.selectEnd), 'B');
    e = moveTableCell(e.text, e.caret)!;
    expect(e.text.substring(e.caret, e.selectEnd), '1');
    e = moveTableCell(e.text, e.caret, back: true)!;
    expect(e.text.substring(e.caret, e.selectEnd), 'B');
    final last = moveTableCell(_t, _at(_t, '2 |'))!;
    expect(last.text, contains('| 1 | 2 |\n|  |  |'));
    expect(last.caret, last.selectEnd, reason: 'empty new cell');
  });

  test('ragged rows are padded', () {
    const s = '| A | B | C |\n| - | - | - |\n| 1 |';
    final t = tableAt(s, s.length)!;
    expect(t.rows.last, ['1', '', '']);
  });
}

void gridTests() {
  test('parseTable / tableMarkdown round trip, pipes escaped', () {
    const md = '| A | B |\n| --- | :-: |\n| x \\| y | 2 |';
    final t = parseTable(md)!;
    expect(t.header, ['A', 'B']);
    expect(t.align, ['---', ':-:']);
    expect(t.body, [
      ['x | y', '2'],
    ]);
    expect(tableMarkdown(t.header, t.align, t.body), md);
    expect(parseTable('Text\n\n$md'), isNull, reason: 'not only a table');
    expect(parseTable('| a |'), isNull);
  });
}

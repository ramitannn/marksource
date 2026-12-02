// Markdown (GitHub) tables as text: find the table around the cursor and
// add, remove or move between rows and columns. Pure Dart: works on the
// text and a cursor offset, so the editors stay thin.
//
//   | Column 1 | Column 2 |
//   | --- | --- |
//   | a | b |
//
// Edits rewrite the whole table with even spacing (`| a | b |`); cell text
// and alignment markers (`:---:`) are kept.

/// Text after an edit, with where the cursor goes (a selection when
/// [selectEnd] is after [caret]).
typedef MdEdit = ({String text, int caret, int selectEnd});

/// The table around a cursor: its place in the text, its cells (row 1 is
/// the `---` separator) and the cell the cursor is in.
class MdTable {
  MdTable._(this.start, this.end, this.rows, this.row, this.col);

  /// Offsets of the table's first character and the end of its last line.
  final int start;
  final int end;
  final List<List<String>> rows;
  final int row;
  final int col;

  int get columns => rows.first.length;
}

final _pipe = RegExp(r'(?<!\\)\|');

bool _isRow(String line) => line.trimLeft().startsWith('|');

bool _isSeparator(String line) =>
    RegExp(r'^\s*\|?(\s*:?-{1,}:?\s*\|)+\s*:?-*:?\s*$').hasMatch(line) &&
    line.contains('-');

/// The cells of one table line, trimmed.
List<String> tableCells(String line) {
  var t = line.trim();
  if (t.startsWith('|')) t = t.substring(1);
  if (t.endsWith('|') && !t.endsWith(r'\|')) {
    t = t.substring(0, t.length - 1);
  }
  return [for (final c in t.split(_pipe)) c.trim()];
}

String _line(List<String> cells) => '| ${cells.join(' | ')} |';

/// A new table: a header of "Column 1.." and [rows] empty rows.
String tableTemplate({int columns = 3, int rows = 2}) => [
  _line([for (var i = 1; i <= columns; i++) 'Column $i']),
  _line(List.filled(columns, '---')),
  for (var r = 0; r < rows; r++) _line(List.filled(columns, '')),
].join('\n');

/// The table holding [caret], or null when the cursor is not in one. A
/// table is two or more `|` lines whose second line is the separator.
MdTable? tableAt(String text, int caret) {
  caret = caret.clamp(0, text.length);
  final lines = text.split('\n');
  final before = text.substring(0, caret);
  final at = '\n'.allMatches(before).length;
  final lineStart = before.lastIndexOf('\n') + 1;
  if (!_isRow(lines[at])) return null;
  var first = at;
  while (first > 0 && _isRow(lines[first - 1])) {
    first--;
  }
  var last = at;
  while (last < lines.length - 1 && _isRow(lines[last + 1])) {
    last++;
  }
  if (last - first < 1 || !_isSeparator(lines[first + 1])) return null;

  var start = 0;
  for (var i = 0; i < first; i++) {
    start += lines[i].length + 1;
  }
  var end = start;
  for (var i = first; i <= last; i++) {
    end += lines[i].length + (i < last ? 1 : 0);
  }
  final header = tableCells(lines[first]);
  final rows = [
    for (var i = first; i <= last; i++)
      _fit(tableCells(lines[i]), header.length, separator: i == first + 1),
  ];
  // Column: pipes before the caret on its line, less the leading one.
  final upto = lines[at].substring(0, caret - lineStart);
  final pipes = _pipe.allMatches(upto).length;
  final lead = lines[at].trimLeft().startsWith('|') ? 1 : 0;
  final col = (pipes - lead).clamp(0, header.length - 1);
  return MdTable._(start, end, rows, at - first, col);
}

List<String> _fit(List<String> cells, int n, {bool separator = false}) => [
  for (var i = 0; i < n; i++)
    i < cells.length ? cells[i] : (separator ? '---' : ''),
];

/// Rewrites [t] in [text] with [rows], the cursor at the end of cell
/// ([row], [col]), its text selected when [select].
MdEdit _rebuild(
  String text,
  MdTable t,
  List<List<String>> rows,
  int row,
  int col, {
  bool select = false,
}) {
  final lines = [for (final r in rows) _line(r)];
  final block = lines.join('\n');
  var caret = t.start;
  for (var i = 0; i < row; i++) {
    caret += lines[i].length + 1;
  }
  caret += 2;
  for (var c = 0; c < col; c++) {
    caret += rows[row][c].length + 3;
  }
  final cell = rows[row][col].length;
  return (
    text: text.replaceRange(t.start, t.end, block),
    caret: select ? caret : caret + cell,
    selectEnd: caret + cell,
  );
}

List<List<String>> _copy(MdTable t) => [
  for (final r in t.rows) [...r],
];

/// A new empty row under the cursor's row (under the header when the
/// cursor is in the header or the separator); the cursor moves into it.
MdEdit? addTableRow(String text, int caret) {
  final t = tableAt(text, caret);
  if (t == null) return null;
  final rows = _copy(t);
  final at = t.row < 2 ? 2 : t.row + 1;
  rows.insert(at, List.filled(t.columns, '', growable: true));
  return _rebuild(text, t, rows, at, 0);
}

/// A new column right of the cursor's column; the cursor moves into it.
MdEdit? addTableColumn(String text, int caret) {
  final t = tableAt(text, caret);
  if (t == null) return null;
  final rows = _copy(t);
  final at = t.col + 1;
  for (var r = 0; r < rows.length; r++) {
    rows[r].insert(
      at,
      r == 0
          ? 'Column ${t.columns + 1}'
          : r == 1
          ? '---'
          : '',
    );
  }
  final row = t.row == 1 ? 0 : t.row;
  return _rebuild(text, t, rows, row, at, select: row == 0);
}

/// Removes the cursor's row (not the header or separator).
MdEdit? deleteTableRow(String text, int caret) {
  final t = tableAt(text, caret);
  if (t == null || t.row < 2) return null;
  final rows = _copy(t)..removeAt(t.row);
  final row = t.row < rows.length ? t.row : rows.length - 1;
  return _rebuild(text, t, rows, row, t.col.clamp(0, t.columns - 1));
}

/// Removes the whole table around the cursor, with the blank lines that
/// set it apart, leaving the text before and after one blank line apart.
MdEdit? deleteTable(String text, int caret) {
  final t = tableAt(text, caret);
  if (t == null) return null;
  final before = text.substring(0, t.start).replaceFirst(RegExp(r'\s+$'), '');
  final after = text.substring(t.end).replaceFirst(RegExp(r'^\s+'), '');
  final joined = before.isEmpty || after.isEmpty
      ? '$before$after'
      : '$before\n\n$after';
  return (text: joined, caret: before.length, selectEnd: before.length);
}

/// Whether every cell of [markdown]'s table is empty or a default header
/// ("Column 1"): such a table can go without asking.
bool tableIsBlank(String markdown) {
  final t = tableAt(markdown, 0);
  if (t == null) return markdown.trim().isEmpty;
  for (var r = 0; r < t.rows.length; r++) {
    if (r == 1) continue; // the --- separator
    for (final cell in t.rows[r]) {
      if (cell.isEmpty) continue;
      if (r == 0 && RegExp(r'^Column \d+$').hasMatch(cell)) continue;
      return false;
    }
  }
  return true;
}

/// Removes the cursor's column, unless it is the only one.
MdEdit? deleteTableColumn(String text, int caret) {
  final t = tableAt(text, caret);
  if (t == null || t.columns < 2) return null;
  final rows = [
    for (final r in t.rows) [...r]..removeAt(t.col),
  ];
  final row = t.row == 1 ? 0 : t.row;
  return _rebuild(text, t, rows, row, t.col.clamp(0, t.columns - 2));
}

/// Tab in a table: the next cell, its text selected, skipping the
/// separator; past the last cell a new row is added. [back] (Shift+Tab)
/// goes the other way and stops at the first cell. Null outside a table.
MdEdit? moveTableCell(String text, int caret, {bool back = false}) {
  final t = tableAt(text, caret);
  if (t == null) return null;
  final rows = _copy(t);
  var row = t.row == 1 ? 0 : t.row;
  var col = t.col;
  if (back) {
    if (col > 0) {
      col--;
    } else if (row > 0) {
      row = row == 2 ? 0 : row - 1;
      col = t.columns - 1;
    }
  } else if (col < t.columns - 1) {
    col++;
  } else {
    row = row == 0 ? 2 : row + 1;
    col = 0;
    if (row >= rows.length) {
      rows.add(List.filled(t.columns, '', growable: true));
    }
  }
  return _rebuild(text, t, rows, row, col, select: true);
}

/// A paragraph that is one table and nothing else, split into its header,
/// alignment markers (`---`, `:-:`) and body rows; null otherwise. Cell
/// text is unescaped (`\|` becomes `|`), for editing in a grid.
({List<String> header, List<String> align, List<List<String>> body})?
parseTable(String block) {
  final text = block.trimRight();
  if (text.isEmpty) return null;
  final t = tableAt(text, 0);
  if (t == null || t.start != 0 || t.end != text.length) return null;
  String plain(String c) => c.replaceAll(r'\|', '|');
  return (
    header: [for (final c in t.rows[0]) plain(c)],
    align: t.rows[1],
    body: [
      for (final r in t.rows.skip(2)) [for (final c in r) plain(c)],
    ],
  );
}

/// The Markdown for a table edited as a grid; `|` in a cell is escaped.
String tableMarkdown(
  List<String> header,
  List<String> align,
  List<List<String>> body,
) {
  String cell(String c) => c.replaceAll('\n', ' ').replaceAll(_pipe, r'\|');
  return [
    _line([for (final c in header) cell(c)]),
    _line(align),
    for (final r in body) _line([for (final c in r) cell(c)]),
  ].join('\n');
}

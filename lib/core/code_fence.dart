/// Editing inside a fenced code block (```), as plain text: whether the
/// cursor is in one, indenting and outdenting lines, and Enter that keeps
/// the indentation. Pure Dart, no Flutter, so it is tested headless.
library;

/// One level of indentation in code.
const codeIndent = '  ';

bool _isFence(String line) => line.trimLeft().startsWith('```');

/// Start of the line holding [offset].
int _lineStart(String text, int offset) =>
    offset <= 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

/// True when [offset] in [text] lies inside a fenced code block: an odd
/// number of fence lines start before it (the opening fence line counts,
/// so the end of "```dart" is inside; the end of the closing "```" is not).
bool inCodeFence(String text, int offset) {
  final before = text.substring(0, offset.clamp(0, text.length));
  var fences = 0;
  for (final line in before.split('\n')) {
    if (_isFence(line)) fences++;
  }
  return fences.isOdd;
}

/// A plain edit: new text and selection.
typedef CodeEdit = ({String text, int start, int end});

/// Tab in code. With no selection: [codeIndent] at the cursor. With a
/// selection (or [back], Shift+Tab): every line the selection touches is
/// indented, or outdented by up to one level; the selection follows.
CodeEdit indentCode(String text, int start, int end, {bool back = false}) {
  if (!back && start == end) {
    return (
      text: text.replaceRange(start, end, codeIndent),
      start: start + codeIndent.length,
      end: start + codeIndent.length,
    );
  }
  final first = _lineStart(text, start);
  // A selection ending at the very start of a line leaves that line alone.
  final last = end > start && end > 0 && text[end - 1] == '\n' ? end - 1 : end;
  final lineEnd = text.indexOf('\n', last);
  final stop = lineEnd == -1 ? text.length : lineEnd;
  final lines = text.substring(first, stop).split('\n');
  // Per line: where it started, and characters added (+) or cut (-) at
  // its start.
  final starts = <int>[];
  final changes = <int>[];
  final out = <String>[];
  var pos = first;
  for (final line in lines) {
    starts.add(pos);
    if (back) {
      var cut = 0;
      while (cut < codeIndent.length && cut < line.length) {
        final ch = line[cut];
        if (ch != ' ' && ch != '\t') break;
        cut++;
        if (ch == '\t') break; // a tab is one level
      }
      out.add(line.substring(cut));
      changes.add(-cut);
    } else {
      out.add('$codeIndent$line');
      changes.add(codeIndent.length);
    }
    pos += line.length + 1;
  }

  // An old offset in the changed range, mapped to the new text. A cursor
  // inside cut indentation lands at the line start.
  int map(int offset) {
    var shift = 0;
    for (var i = 0; i < starts.length; i++) {
      if (offset < starts[i]) break;
      final change = changes[i];
      if (change >= 0) {
        shift += change;
      } else {
        final col = offset - starts[i];
        shift -= col < -change ? col : -change;
        if (col < -change) break; // inside this line's cut part
      }
    }
    return offset + shift;
  }

  return (
    text: text.replaceRange(first, stop, out.join('\n')),
    start: map(start),
    end: map(end),
  );
}

/// Enter in code: a new line indented like the current one, one level more
/// after a line ending in `{`, `(`, `[` or `:`.
({String text, int caret}) newlineInCode(String text, int start, int end) {
  final lineStart = _lineStart(text, start);
  final line = text.substring(lineStart, start);
  final indent = RegExp(r'^[ \t]*').firstMatch(line)![0]!;
  final opens = RegExp(r'[{(\[:]\s*$').hasMatch(line);
  final insert = '\n$indent${opens ? codeIndent : ''}';
  return (
    text: text.replaceRange(start, end, insert),
    caret: start + insert.length,
  );
}

import 'package:flutter/rendering.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Gutter width for a note of [lines] lines: room for its largest number,
/// the same for every paragraph so the text does not shift between them.
double lineGutterWidth(int lines) =>
    '${lines < 1 ? 1 : lines}'.length * 8.0 + 14;

/// The faint style of line numbers.
TextStyle get _numberStyle => TextStyle(
  color: Palette.faint,
  fontFamily: TextStyles.mono,
  fontFamilyFallback: TextStyles.monoFallback,
  fontSize: TextSize.meta,
  height: 1,
);

/// Lines in [text], counting a trailing empty line.
int lineCount(String text) => '\n'.allMatches(text).length + 1;

/// The line each paragraph starts on once joined with a blank line between
/// them (`joinBlocks`), counting from 1: the same numbers as Source view
/// and the .md file.
List<int> blockStartLines(List<String> blocks) {
  final starts = <int>[];
  var line = 1;
  for (final b in blocks) {
    starts.add(line);
    line += lineCount(b) + 1;
  }
  return starts;
}

/// A single number beside a rendered paragraph, level with its first line
/// of reading text.
class LineNumber extends StatelessWidget {
  const LineNumber(this.number, {super.key, required this.width});

  final int number;
  final double width;

  @override
  Widget build(BuildContext context) {
    final reading = TextStyles.reading;
    final lineHeight = (reading.fontSize ?? 17) * (reading.height ?? 1.4);
    return SizedBox(
      width: width,
      height: lineHeight,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            '$number',
            key: ValueKey('line-number-$number'),
            style: _numberStyle,
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

/// [child] with a gutter on its left holding [number] (null: an empty
/// gutter), for paragraphs that are not a text field.
class NumberedBlock extends StatelessWidget {
  const NumberedBlock({
    super.key,
    required this.number,
    required this.width,
    required this.child,
  });

  final int? number;
  final double width;
  final Widget child;

  // On the first line's baseline, so the number sits level with a heading
  // as well as with body text. A paragraph with no text (a figure) has no
  // baseline and gets the number at its top.
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      SizedBox(
        width: width,
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              number == null ? '' : '$number',
              key: number == null ? null : ValueKey('line-number-$number'),
              style: _numberStyle,
              maxLines: 1,
            ),
          ),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

/// [child] (a multi-line text field over [controller]) with a gutter
/// numbering its lines from [first]. A number sits beside the start of each
/// line as typed; a line that wraps gets one number, not one per screen
/// row. Positions come from the field's own layout, read after each frame.
class NumberedField extends StatefulWidget {
  const NumberedField({
    super.key,
    required this.controller,
    required this.child,
    required this.width,
    this.first = 1,
  });

  final TextEditingController controller;
  final Widget child;
  final double width;
  final int first;

  @override
  State<NumberedField> createState() => _NumberedFieldState();
}

class _NumberedFieldState extends State<NumberedField> {
  final _field = GlobalKey();

  /// Top and height of each line's first row, relative to this widget.
  List<(double, double)> _rows = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(NumberedField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_schedule);
      widget.controller.addListener(_schedule);
    }
    _schedule();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  static RenderEditable? _findEditable(RenderObject root) {
    if (root is RenderEditable) return root;
    RenderEditable? found;
    root.visitChildren((child) => found ??= _findEditable(child));
    return found;
  }

  void _measure() {
    if (!mounted) return;
    final self = context.findRenderObject();
    final root = _field.currentContext?.findRenderObject();
    if (self is! RenderBox || root == null || !self.hasSize) return;
    final editable = _findEditable(root);
    if (editable == null || !editable.hasSize) return;
    final text = widget.controller.text;
    final rows = <(double, double)>[];
    var offset = 0;
    while (true) {
      final caret = editable.getLocalRectForCaret(TextPosition(offset: offset));
      final top = self.globalToLocal(editable.localToGlobal(caret.topLeft)).dy;
      rows.add((top, caret.height));
      final next = text.indexOf('\n', offset);
      if (next == -1) break;
      offset = next + 1;
    }
    if (!_same(rows, _rows)) setState(() => _rows = rows);
  }

  static bool _same(List<(double, double)> a, List<(double, double)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].$1 - b[i].$1).abs() > 0.5 || (a[i].$2 - b[i].$2).abs() > 0.5) {
        return false;
      }
    }
    return true;
  }

  // The field sets the height; the numbers sit over its left margin. A
  // width change re-wraps the text, so every layout measures again (cheap:
  // nothing rebuilds unless a number moved).
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _schedule();
      return Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(left: widget.width),
            child: KeyedSubtree(key: _field, child: widget.child),
          ),
          for (var i = 0; i < _rows.length; i++)
            Positioned(
              left: 0,
              width: widget.width - 12,
              top: _rows[i].$1,
              height: _rows[i].$2,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${widget.first + i}',
                  key: ValueKey('line-number-${widget.first + i}'),
                  style: _numberStyle,
                  maxLines: 1,
                ),
              ),
            ),
        ],
      );
    },
  );
}

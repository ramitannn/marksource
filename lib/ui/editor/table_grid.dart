import 'package:flutter/services.dart';
import 'package:marksource/core/md_table.dart';
import 'package:marksource/ui/editor/editor_assist.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A Markdown table edited as a grid, in the live editor: one field per
/// cell, the header shaded, row numbers in a gutter as guides. The
/// Markdown stays the source of truth: every keystroke rewrites it through
/// [onChanged] (`core/md_table.dart`).
///
/// Keys: Tab / Shift+Tab next or previous cell (Tab past the last cell adds
/// a row), Enter the cell below (a new row at the bottom), Up/Down between
/// rows and out of the table at its edges, Esc finishes.
class TableGrid extends StatefulWidget {
  const TableGrid({
    super.key,
    required this.markdown,
    required this.caret,
    required this.onChanged,
    required this.onDone,
    required this.onRaw,
    this.onLeaveUp,
    this.onLeaveDown,
    this.onDelete,
    this.commands = const [],
    this.actions = const [],
  });

  /// The table as Markdown, only a table (see [parseTable]).
  final String markdown;

  /// Offset in [markdown] that picks the cell to start in.
  final int caret;
  final ValueChanged<String> onChanged;

  /// Esc: render the table.
  final VoidCallback onDone;

  /// "Markdown": edit the table as text instead.
  final VoidCallback onRaw;
  final VoidCallback? onLeaveUp;
  final VoidCallback? onLeaveDown;

  /// "Delete table": removes the whole table (the owner asks first when it
  /// holds anything).
  final VoidCallback? onDelete;

  /// The slash menu and bubble inside cells (inline ones only).
  final List<SlashCommand> commands;
  final List<SelectionAction> actions;

  @override
  State<TableGrid> createState() => TableGridState();
}

class TableGridState extends State<TableGrid> {
  late List<String> _align;

  /// Header first, then the body rows.
  late List<List<String>> _rows;
  final _cells = <List<TextEditingController>>[];
  final _nodes = <List<FocusNode>>[];
  late String _emitted;
  int _row = 0;
  int _col = 0;

  int get _columns => _align.length;

  @override
  void initState() {
    super.initState();
    _load(widget.markdown);
    final t = tableAt(widget.markdown, widget.caret);
    if (t != null) {
      _row = t.row < 2 ? 0 : t.row - 1;
      _col = t.col;
    }
    _focusCell(_row, _col, select: true);
  }

  @override
  void didUpdateWidget(TableGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Changed from outside (not by this grid): start again from the text.
    if (widget.markdown != _emitted && parseTable(widget.markdown) != null) {
      setState(() => _load(widget.markdown));
    }
  }

  @override
  void dispose() {
    _disposeCells();
    super.dispose();
  }

  void _load(String markdown) {
    final t = parseTable(markdown)!;
    _align = [...t.align];
    _rows = [
      [...t.header],
      for (final r in t.body) [...r],
    ];
    _emitted = markdown;
    _buildCells();
  }

  void _disposeCells() {
    for (final r in _cells) {
      for (final c in r) {
        c.dispose();
      }
    }
    for (final r in _nodes) {
      for (final n in r) {
        n.dispose();
      }
    }
    _cells.clear();
    _nodes.clear();
  }

  void _buildCells() {
    _disposeCells();
    for (var r = 0; r < _rows.length; r++) {
      _cells.add([
        for (var c = 0; c < _columns; c++)
          TextEditingController(text: _rows[r][c])
            ..addListener(() => _edited(r, c)),
      ]);
      _nodes.add([
        for (var c = 0; c < _columns; c++)
          FocusNode()..addListener(() => _focused(r, c)),
      ]);
    }
  }

  void _focused(int r, int c) {
    if (r < _nodes.length &&
        c < _nodes[r].length &&
        _nodes[r][c].hasFocus &&
        (r != _row || c != _col)) {
      setState(() {
        _row = r;
        _col = c;
      });
    }
  }

  void _edited(int r, int c) {
    final text = _cells[r][c].text;
    if (_rows[r][c] == text) return;
    _rows[r][c] = text;
    _emit();
  }

  void _emit() {
    _emitted = tableMarkdown(_rows.first, _align, _rows.sublist(1));
    widget.onChanged(_emitted);
  }

  void _focusCell(int r, int c, {bool select = false}) {
    _row = r;
    _col = c;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || r >= _nodes.length || c >= _nodes[r].length) return;
      _nodes[r][c].requestFocus();
      final ctl = _cells[r][c];
      ctl.selection = select
          ? TextSelection(baseOffset: 0, extentOffset: ctl.text.length)
          : TextSelection.collapsed(offset: ctl.text.length);
    });
  }

  /// Where the toolbar and the cell's slash menu act: the focused cell.
  EditTarget target() =>
      (controller: _cells[_row][_col], focus: _nodes[_row][_col]);

  void _restructure(void Function() change, int row, int col) {
    setState(() {
      change();
      _buildCells();
    });
    _emit();
    _focusCell(row, col, select: true);
  }

  void addRow() {
    final at = _row + 1;
    _restructure(
      () => _rows.insert(at, List.filled(_columns, '', growable: true)),
      at,
      _col,
    );
  }

  void addColumn() {
    final at = _col + 1;
    _restructure(
      () {
        _align.insert(at, '---');
        for (var r = 0; r < _rows.length; r++) {
          _rows[r].insert(at, r == 0 ? 'Column $_columns' : '');
        }
      },
      _row,
      at,
    );
  }

  void deleteRow() {
    if (_row == 0) return;
    final row = _row < _rows.length - 1 ? _row : _row - 1;
    _restructure(() => _rows.removeAt(_row), row, _col);
  }

  void deleteColumn() {
    if (_columns < 2) return;
    final col = _col < _columns - 1 ? _col : _col - 1;
    final gone = _col;
    _restructure(
      () {
        _align.removeAt(gone);
        for (final r in _rows) {
          r.removeAt(gone);
        }
      },
      _row,
      col,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final last = _rows.length - 1;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        widget.onDone();
      case LogicalKeyboardKey.tab when keys.isShiftPressed:
        if (_col > 0) {
          _focusCell(_row, _col - 1, select: true);
        } else if (_row > 0) {
          _focusCell(_row - 1, _columns - 1, select: true);
        }
      case LogicalKeyboardKey.tab:
        if (_col < _columns - 1) {
          _focusCell(_row, _col + 1, select: true);
        } else if (_row < last) {
          _focusCell(_row + 1, 0, select: true);
        } else {
          _col = 0;
          addRow();
        }
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (_row < last) {
          _focusCell(_row + 1, _col);
        } else {
          addRow();
        }
      case LogicalKeyboardKey.arrowUp:
        if (_row > 0) {
          _focusCell(_row - 1, _col);
        } else if (widget.onLeaveUp case final up?) {
          up();
        }
      case LogicalKeyboardKey.arrowDown:
        if (_row < last) {
          _focusCell(_row + 1, _col);
        } else if (widget.onLeaveDown case final down?) {
          down();
        }
      default:
        return KeyEventResult.ignored;
    }
    // Rebuild so the row and column highlight follows.
    setState(() {});
    return KeyEventResult.handled;
  }

  Widget _cell(int r, int c) {
    final field = TextField(
      key: Key('table-cell-$r-$c'),
      controller: _cells[r][c],
      focusNode: _nodes[r][c],
      maxLines: null,
      style: r == 0
          ? TextStyles.reading.copyWith(fontWeight: FontWeight.w700)
          : TextStyles.reading,
      cursorColor: Palette.accent,
      decoration: InputDecoration(
        hintText: r == 0 ? 'Heading' : null,
        hintStyle: TextStyles.reading.copyWith(color: Palette.faint),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        isDense: true,
      ),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: widget.commands.isEmpty && widget.actions.isEmpty
          ? field
          : EditorAssist(
              controller: _cells[r][c],
              focus: _nodes[r][c],
              commands: widget.commands,
              actions: widget.actions,
              child: field,
            ),
    );
  }

  Widget _gutter(String label, {bool active = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      style: TextStyle(
        fontSize: TextSize.tiny,
        color: active ? Palette.accent : Palette.faint,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    String letter(int c) => String.fromCharCode(65 + c % 26);
    final table = Table(
      key: const Key('table-grid'),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {0: FixedColumnWidth(30)},
      defaultColumnWidth: const FlexColumnWidth(),
      border: TableBorder(
        horizontalInside: BorderSide(color: Palette.border),
        verticalInside: BorderSide(color: Palette.border),
        top: BorderSide(color: Palette.border),
        bottom: BorderSide(color: Palette.border),
        right: BorderSide(color: Palette.border),
      ),
      children: [
        // Column guides: A, B, C...
        TableRow(
          children: [
            const SizedBox.shrink(),
            for (var c = 0; c < _columns; c++)
              _gutter(letter(c), active: c == _col),
          ],
        ),
        for (var r = 0; r < _rows.length; r++)
          TableRow(
            decoration: BoxDecoration(
              color: r == 0
                  ? Palette.surface
                  : r == _row
                  ? Palette.hover
                  : null,
            ),
            children: [
              _gutter(r == 0 ? 'H' : '$r', active: r == _row),
              for (var c = 0; c < _columns; c++) _cell(r, c),
            ],
          ),
      ],
    );

    Widget button(String key, IconData icon, String label, VoidCallback? on) =>
        TextButton.icon(
          key: Key('table-$key'),
          onPressed: on,
          style: TextButton.styleFrom(
            foregroundColor: Palette.muted,
            visualDensity: VisualDensity.compact,
            textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
          ),
          icon: Icon(icon, size: 16),
          label: Text(label, maxLines: 1, softWrap: false),
        );

    return TextFieldTapRegion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wide tables scroll sideways rather than squeeze every cell.
          LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: c.maxWidth,
                  maxWidth: c.maxWidth > 30 + _columns * 120
                      ? c.maxWidth
                      : 30 + _columns * 120.0,
                ),
                child: table,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 2,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              button('add-row', Icons.table_rows_outlined, 'Row', addRow),
              button(
                'add-column',
                Icons.view_column_outlined,
                'Column',
                addColumn,
              ),
              button(
                'delete-row',
                Icons.remove,
                'Delete row',
                _row == 0 ? null : deleteRow,
              ),
              button(
                'delete-column',
                Icons.remove,
                'Delete column',
                _columns < 2 ? null : deleteColumn,
              ),
              button('raw', Icons.code, 'Markdown', widget.onRaw),
              if (widget.onDelete case final delete?)
                TextButton.icon(
                  key: const Key('table-delete-table'),
                  onPressed: delete,
                  style: TextButton.styleFrom(
                    foregroundColor: Palette.danger,
                    visualDensity: VisualDensity.compact,
                    textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text(
                    'Delete table',
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  'Tab next cell, Enter next row, Esc done',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.meta,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/md_table.dart';
import 'package:marksource/ui/editor/editor_assist.dart';
import 'package:marksource/ui/editor/line_numbers.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/editor/table_grid.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Splits Markdown into paragraphs (blocks) at blank lines. A line holding
/// only an image is always a block of its own (a figure). Blank lines
/// inside a code fence do not split.
List<String> splitBlocks(String md) {
  final blocks = <String>[];
  final current = <String>[];
  var fence = false;
  void flush() {
    if (current.isNotEmpty) blocks.add(current.join('\n'));
    current.clear();
  }

  for (final line in md.split('\n')) {
    if (line.trimLeft().startsWith('```')) fence = !fence;
    if (!fence && line.trim().isEmpty) {
      flush();
    } else if (!fence && parseImageLine(line) != null) {
      flush();
      blocks.add(line.trim());
    } else {
      current.add(line);
    }
  }
  flush();
  return blocks;
}

/// Paragraphs back to Markdown, a blank line between each. Empty blocks
/// (a fresh paragraph not typed into yet) leave no trace.
String joinBlocks(List<String> blocks) =>
    blocks.where((b) => b.trim().isNotEmpty).join('\n\n');

/// A blank line the writer asked for (Enter on an empty line). Markdown
/// collapses empty lines, so the space is kept as a non-breaking space:
/// it renders as an empty line here, in Obsidian and in Typora.
const blankLine = '&nbsp;';

final _imageRe = RegExp(r'^\s*!\[([^\]]*)\]\((\S+?)(?:\s+"(.*)")?\)\s*$');

/// A line that is only an image: `![alt](url "caption")`.
({String alt, String url, String caption})? parseImageLine(String line) {
  final m = _imageRe.firstMatch(line);
  if (m == null) return null;
  return (alt: m[1]!, url: m[2]!, caption: m[3] ?? '');
}

String imageLine(String alt, String url, String caption) {
  final c = caption.trim().replaceAll('"', "'");
  return c.isEmpty ? '![$alt]($url)' : '![$alt]($url "$c")';
}

/// Live Markdown editing in the style of Obsidian and Typora. Every
/// paragraph renders as it will read, except the one being edited, which
/// is plain text styled as you type (`# hello` turns into a heading at
/// once, with the `#` dimmed). Click a paragraph to edit it, Esc or a
/// click elsewhere to finish; click a figure to edit its caption.
///
/// [controller] holds the whole note as Markdown and stays the single
/// source of truth: the paragraphs are views onto it.
class LiveMarkdownEditor extends StatefulWidget {
  const LiveMarkdownEditor({
    super.key,
    required this.state,
    required this.controller,
    this.hint = 'Start writing. Markdown turns into formatting as you type.',
    this.commands = const [],
    this.selectionActions = const [],
    this.grow = false,
    this.autofocus = false,
    this.tags = false,
    this.restFocus,
    this.lineNumbers = true,
  });

  /// False hides the gutter whatever the setting says (Capture: a quick
  /// thought needs no line 1).
  final bool lineNumbers;

  /// Where focus goes when Esc finishes a paragraph, so the owner's
  /// shortcuts (Ctrl+Enter on Capture) keep working. Null lets it fall to
  /// the page's scope, as before.
  final FocusNode? restFocus;

  /// Colours `#tags` while typing; true where they become keywords.
  final bool tags;

  final AppState state;
  final TextEditingController controller;
  final String hint;

  /// Offered when `/` is typed in a paragraph (see [EditorAssist]).
  final List<SlashCommand> commands;

  /// Shown over selected text in a paragraph.
  final List<SelectionAction> selectionActions;

  /// True: no frame, and the editor is as tall as its text (at least
  /// [growMinHeight]) inside a page that scrolls. False: a framed box that
  /// fills the height it is given and scrolls itself.
  final bool grow;

  /// Opens a paragraph for typing as soon as the editor appears.
  final bool autofocus;

  static const growMinHeight = 220.0;

  @override
  State<LiveMarkdownEditor> createState() => LiveMarkdownEditorState();
}

class LiveMarkdownEditorState extends State<LiveMarkdownEditor> {
  late final _block = MarkdownSyntaxController(tags: widget.tags);
  final _focus = FocusNode();
  List<String> _blocks = [];
  int? _active;
  bool _syncing = false;

  /// The active paragraph is a kept blank line ([blankLine]), shown as an
  /// empty field; it stays a blank line until something is typed in it.
  bool _blank = false;

  /// The active paragraph is a table but is edited as Markdown text
  /// ("Markdown" under the grid); reset when the paragraph changes.
  bool _tableRaw = false;
  var _grid = GlobalKey<TableGridState>();

  /// The active paragraph is a table, edited as a grid of cells.
  bool get _gridMode =>
      _active != null &&
      !_tableRaw &&
      _active! < _blocks.length &&
      parseTable(_blocks[_active!]) != null;

  @override
  void initState() {
    super.initState();
    _blocks = splitBlocks(widget.controller.text);
    widget.controller.addListener(_onSourceChanged);
    _block.addListener(_onBlockChanged);
    if (widget.autofocus) {
      // Cursor at the end of the last paragraph, carrying on the text; a
      // figure at the end gets a fresh paragraph below it instead.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _active != null) return;
        if (_blocks.isEmpty || parseImageLine(_blocks.last) != null) {
          _activateEnd();
        } else {
          _activate(_blocks.length - 1);
        }
      });
    }
  }

  @override
  void didUpdateWidget(LiveMarkdownEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onSourceChanged);
      widget.controller.addListener(_onSourceChanged);
      _reload();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onSourceChanged);
    _block.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Someone else changed the text (Save cleared it, a draft was restored).
  void _onSourceChanged() {
    if (_syncing) return;
    setState(_reload);
  }

  void _reload() {
    _blocks = splitBlocks(widget.controller.text);
    _active = null;
  }

  void _push() {
    _syncing = true;
    final text = joinBlocks(_blocks);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _syncing = false;
  }

  void _onBlockChanged() {
    final i = _active;
    if (i == null || _syncing) return;
    final text = _block.text;
    final cursor = _block.selection.baseOffset;
    // Enter on an empty line (or a kept blank line) leaves a blank line
    // there and carries on in a fresh paragraph below, so the writer can
    // add space; before, the empty paragraph was dropped and Enter seemed
    // to do nothing.
    if ((text == '\n' && cursor == 1) || (_blank && text == '\n')) {
      setState(() {
        _blocks[i] = blankLine;
        _blocks.insert(i + 1, '');
      });
      _push();
      _activate(i + 1);
      return;
    }
    if (_blank) {
      if (text.isEmpty) return; // still the blank line
      _blank = false; // typed into: an ordinary paragraph now
    }
    if (text == _blocks[i]) return;
    _blocks[i] = text;
    // Enter twice at the end ends the paragraph and starts the next one.
    if (text.endsWith('\n\n') && cursor == text.length) {
      _splitActiveAt(cursor);
      return;
    }
    if (!_tableRaw && _separateTable(i, text, cursor)) return;
    _push();
    // A paragraph that has just become a table switches to the grid.
    if (!_tableRaw && parseTable(text) != null) setState(() {});
  }

  /// A table beside other text in one paragraph (inserted mid-paragraph,
  /// or pasted): it gets a paragraph of its own and opens as a grid.
  bool _separateTable(int i, String text, int cursor) {
    if (!text.contains('\n\n')) return false;
    final parts = splitBlocks(text);
    if (parts.length < 2 || !parts.any((p) => parseTable(p) != null)) {
      return false;
    }
    // Which part holds the cursor, and where in it.
    var from = 0;
    var target = parts.indexWhere((p) => parseTable(p) != null);
    var at = 0;
    for (var k = 0; k < parts.length; k++) {
      final start = text.indexOf(parts[k], from);
      final end = start + parts[k].length;
      if (cursor >= start && cursor <= end && parseTable(parts[k]) != null) {
        target = k;
        at = cursor - start;
      }
      from = end;
    }
    setState(() => _blocks.replaceRange(i, i + 1, parts));
    _push();
    _activate(i + target, at);
    return true;
  }

  /// Breaks the active paragraph at [offset] into rendered paragraphs and
  /// opens a fresh, empty one there.
  void _splitActiveAt(int offset) {
    final i = _active!;
    final text = _blocks[i];
    final before = splitBlocks(text.substring(0, offset));
    final after = splitBlocks(text.substring(offset));
    setState(() {
      _blocks.replaceRange(i, i + 1, [...before, '', ...after]);
    });
    _push();
    _activate(i + before.length, 0);
  }

  /// Starts editing paragraph [i] with the cursor at [at] (end if null).
  void _activate(int i, [int? at]) {
    final previous = _active;
    // Every paragraph's field shares one focus node, and moving to another
    // paragraph builds a new field. A node that stays focused across that
    // never tells the new field it gained focus, so the field never opens
    // its connection to the keyboard and typing goes nowhere (Enter twice
    // left the new paragraph dead). Letting go first makes the request
    // below a real focus change.
    if (previous != null && previous != i && _focus.hasFocus) {
      _focus.unfocus();
    }
    setState(() {
      // Leaving an empty paragraph removes it.
      if (previous != null &&
          previous != i &&
          previous < _blocks.length &&
          _blocks[previous].trim().isEmpty) {
        _blocks.removeAt(previous);
        if (previous < i) i--;
      }
      _active = i;
      _tableRaw = false;
      // A fresh grid per paragraph: one table's cells never carry over.
      _grid = GlobalKey<TableGridState>();
      _syncing = true;
      _blank = _blocks[i].trim() == blankLine;
      final shown = _blank ? '' : _blocks[i];
      _block.value = TextEditingValue(
        text: shown,
        selection: TextSelection.collapsed(
          offset: (at ?? shown.length).clamp(0, shown.length),
        ),
      );
      _syncing = false;
    });
    // A table focuses its own cell (TableGrid).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_gridMode) _focus.requestFocus();
    });
  }

  /// Finishes editing: the paragraph renders (and splits, if it now holds
  /// several).
  void _deactivate() {
    if (_active == null) return;
    setState(() {
      _push();
      _reload();
      _tableRaw = false;
    });
    widget.restFocus?.requestFocus();
  }

  /// Opens a new empty paragraph at the end, or the last one if it is
  /// already empty.
  void _activateEnd() {
    if (_blocks.isNotEmpty && _blocks.last.trim().isEmpty) {
      _activate(_blocks.length - 1);
      return;
    }
    setState(() => _blocks.add(''));
    _activate(_blocks.length - 1);
  }

  /// For the toolbar: the paragraph being edited, opening one at the end if
  /// none is.
  EditTarget target() {
    if (_active == null) _activateEnd();
    if (_gridMode) {
      if (_grid.currentState case final grid?) return grid.target();
    }
    return (controller: _block, focus: _focus);
  }

  /// After a figure or PDF is inserted: render it and carry on in a fresh
  /// paragraph below it.
  void afterInsert() {
    if (_active == null) return;
    _splitActiveAt(_block.selection.baseOffset.clamp(0, _block.text.length));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final i = _active;
    if (i == null) return KeyEventResult.ignored;
    final sel = _block.selection;
    final text = _block.text;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _deactivate();
      return KeyEventResult.handled;
    }
    if (!sel.isCollapsed) return KeyEventResult.ignored;
    final firstBreak = text.indexOf('\n');
    final onFirstLine = firstBreak == -1 || sel.baseOffset <= firstBreak;
    final onLastLine = sel.baseOffset > text.lastIndexOf('\n');
    if (key == LogicalKeyboardKey.arrowUp && onFirstLine && i > 0) {
      _activate(i - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown &&
        onLastLine &&
        i < _blocks.length - 1) {
      _activate(i + 1, 0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace &&
        sel.baseOffset == 0 &&
        text.isEmpty &&
        i > 0) {
      if (_blank) {
        // Backspace on a kept blank line removes it.
        setState(() {
          _blocks.removeAt(i);
          _active = null;
          _blank = false;
        });
        _push();
      }
      _activate(i - 1); // an empty paragraph is removed on the way
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Removes the table paragraph [i], asking first unless it is blank
  /// (empty cells and the default "Column n" headers).
  Future<void> _deleteTable(int i) async {
    if (!tableIsBlank(_blocks[i])) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('delete-table-dialog'),
          backgroundColor: Palette.paper,
          title: Text('Delete this table?', style: TextStyles.pageTitle),
          content: Text(
            'The table and everything in its cells go. Cancel keeps it.',
            style: TextStyles.body,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('delete-table-ok'),
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: Palette.danger),
              child: const Text('Delete table'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (i >= _blocks.length) return;
    setState(() {
      _blocks.removeAt(i);
      _active = null;
      _tableRaw = false;
    });
    _push();
    // Carry on where the table was: the paragraph before it, else after.
    if (_blocks.isEmpty) {
      _activateEnd();
    } else {
      _activate(i > 0 ? i - 1 : 0, i > 0 ? null : 0);
    }
  }

  Future<void> _editFigure(int i) async {
    final img = parseImageLine(_blocks[i]);
    if (img == null) return;
    final result = await showDialog<_FigureEdit>(
      context: context,
      builder: (_) => _FigureDialog(caption: img.caption),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.remove) {
        _blocks.removeAt(i);
      } else {
        _blocks[i] = imageLine(img.alt, img.url, result.caption);
      }
      _active = null;
    });
    _push();
  }

  @override
  Widget build(BuildContext context) {
    // Line numbers: each paragraph's first line as in the Markdown (Source
    // view and the .md file); the paragraph being typed in numbers every
    // line.
    final numbered = widget.lineNumbers && widget.state.lineNumbers;
    final starts = blockStartLines(_blocks);
    final gutter = lineGutterWidth(
      _blocks.isEmpty ? 1 : starts.last + lineCount(_blocks.last) - 1,
    );
    final children = <Widget>[];
    for (var i = 0; i < _blocks.length; i++) {
      final Widget block;
      if (i == _active && !_gridMode) {
        block = numbered
            ? NumberedField(
                controller: _block,
                first: starts[i],
                width: gutter,
                child: _editing(),
              )
            : _editing();
      } else {
        final inner = i == _active ? _tableGrid(i) : _rendered(i);
        block = numbered
            ? NumberedBlock(number: starts[i], width: gutter, child: inner)
            : inner;
      }
      children.add(
        Padding(padding: const EdgeInsets.only(bottom: 14), child: block),
      );
    }

    final content = [
      // A placeholder only: not selectable, and a click on it goes to the
      // editor below (which starts typing), not to the text.
      if (_blocks.isEmpty)
        IgnorePointer(
          child: SelectionContainer.disabled(
            child: Padding(
              // Level with where the text goes when line numbers show.
              padding: EdgeInsets.only(left: numbered ? gutter : 0),
              child: Text(
                widget.hint,
                key: const Key('live-hint'),
                style: TextStyles.reading.copyWith(color: Palette.faint),
              ),
            ),
          ),
        ),
      ...children,
    ];

    // Drag across the rendered text to select and copy it (Ctrl+C or
    // right-click); a plain click still edits the paragraph. The selection
    // area covers only the text: its gestures win every click inside it,
    // so empty space (and the placeholder) must lie outside it for a click
    // there to start typing.
    Widget selectable(Widget child) =>
        _blocks.isEmpty ? child : SelectionArea(child: child);

    if (widget.grow) {
      return GestureDetector(
        key: const Key('live-editor'),
        // A click on empty space below the text continues at the end.
        behavior: HitTestBehavior.opaque,
        onTap: _activateEnd,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LiveMarkdownEditor.growMinHeight,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 40),
              child: selectable(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: content,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('live-editor'),
      decoration: BoxDecoration(
        color: Palette.paper,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(
          color: _active != null ? Palette.accent : Palette.line,
        ),
      ),
      child: GestureDetector(
        // A click on empty space below the text continues at the end.
        behavior: HitTestBehavior.opaque,
        onTap: _activateEnd,
        child: selectable(
          ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
            children: content,
          ),
        ),
      ),
    );
  }

  /// A table paragraph being edited: a grid of cells. Inside a cell `/`
  /// offers only inline inserts (link, formula, math symbols).
  Widget _tableGrid(int i) {
    const inline = {'link', 'math', 'code'};
    return TableGrid(
      key: _grid,
      markdown: _blocks[i],
      caret: _block.selection.baseOffset.clamp(0, _blocks[i].length),
      onChanged: (md) => _block.value = TextEditingValue(
        text: md,
        selection: TextSelection.collapsed(offset: md.length),
      ),
      onDone: _deactivate,
      onRaw: () {
        setState(() => _tableRaw = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus.requestFocus();
        });
      },
      onLeaveUp: i > 0 ? () => _activate(i - 1) : null,
      onLeaveDown: () =>
          i < _blocks.length - 1 ? _activate(i + 1, 0) : _activateEnd(),
      onDelete: () => _deleteTable(i),
      commands: [
        for (final c in widget.commands)
          if (c.where == SlashWhere.math || inline.contains(c.name)) c,
      ],
      actions: widget.selectionActions,
    );
  }

  /// The paragraph being edited, plus a live preview under it while it
  /// holds a formula (`$`), so math can be checked as it is typed.
  /// The paragraph being typed in. A formula under the cursor floats as a
  /// preview beside its line (`EditorAssist.mathPreview`) instead of the
  /// whole paragraph being drawn again underneath.
  Widget _editing() => _editingField();

  Widget _editingField() {
    final field = TextField(
      key: const Key('live-block-input'),
      controller: _block,
      focusNode: _focus,
      maxLines: null,
      style: TextStyles.reading,
      // No minimum line height from the reading style: code lines are
      // tighter than prose (each line takes its own spans' height).
      strutStyle: StrutStyle.disabled,
      cursorColor: Palette.accent,
      decoration: InputDecoration(
        // The only paragraph, still empty: the hint stays as its
        // placeholder instead of vanishing on the first click.
        hintText: _blocks.length == 1 ? widget.hint : null,
        hintStyle: TextStyles.reading.copyWith(color: Palette.faint),
        hintMaxLines: 4,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
    );
    return Focus(
      onKeyEvent: _onKey,
      child: widget.commands.isEmpty && widget.selectionActions.isEmpty
          ? field
          // Inside the paragraph's Focus, so the slash menu sees Esc and
          // the arrows before the paragraph does.
          : EditorAssist(
              controller: _block,
              focus: _focus,
              commands: widget.commands,
              actions: widget.selectionActions,
              mathPreview: true,
              child: field,
            ),
    );
  }

  Widget _rendered(int i) {
    final text = _blocks[i];
    final state = widget.state;
    final img = parseImageLine(text);
    if (img != null) {
      return Tooltip(
        message: 'Click to edit the caption',
        waitDuration: const Duration(milliseconds: 600),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: Key('live-figure-$i'),
            onTap: () => _editFigure(i),
            child: NoteImage(
              uri: Uri.parse(img.url),
              alt: img.alt,
              caption: img.caption,
              resolvePath: state.resolvePath,
            ),
          ),
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        key: Key('live-block-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _activate(i),
        child: MarkdownView(
          text,
          resolvePath: state.resolvePath,
          onOpen: state.openLink,
          selectable: false,
        ),
      ),
    );
  }
}

typedef _FigureEdit = ({String caption, bool remove});

/// Caption editor for a figure: change it, clear it, or remove the figure.
class _FigureDialog extends StatefulWidget {
  const _FigureDialog({required this.caption});

  final String caption;

  @override
  State<_FigureDialog> createState() => _FigureDialogState();
}

class _FigureDialogState extends State<_FigureDialog> {
  late final _caption = TextEditingController(text: widget.caption);

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop<_FigureEdit>(context, (
    caption: _caption.text,
    remove: false,
  ));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Figure', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 440,
        child: TextField(
          key: const Key('figure-edit-caption'),
          controller: _caption,
          autofocus: true,
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(
            labelText: 'Caption',
            hintText: 'e.g. Figure 1: secant lines approaching the tangent',
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('figure-remove'),
          onPressed: () =>
              Navigator.pop<_FigureEdit>(context, (caption: '', remove: true)),
          style: TextButton.styleFrom(foregroundColor: Palette.danger),
          child: const Text('Remove figure'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('figure-save'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// For a plain Markdown (Source) field: the text as typed, except that a
/// note link's `(note:id)` is faint and small. Nothing is hidden or
/// changed, so the cursor and selection stay exact.
class MarkdownSourceController extends TextEditingController {
  MarkdownSourceController({super.text});

  static final _noteId = RegExp(r'(?<=\])\(note:[^)\s]+\)');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <InlineSpan>[];
    var pos = 0;
    for (final m in _noteId.allMatches(text)) {
      if (m.start > pos) {
        spans.add(TextSpan(text: text.substring(pos, m.start)));
      }
      spans.add(
        TextSpan(text: m[0], style: MarkdownSyntaxController.noteIdStyle),
      );
      pos = m.end;
    }
    if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));
    return TextSpan(style: style, children: spans);
  }
}

/// Styles Markdown while it is typed, without hiding anything: headings
/// grow, bold and italic show, markers (`#`, `**`, `>`) are dimmed. The
/// text itself is untouched, so the cursor and selection behave normally.
class MarkdownSyntaxController extends TextEditingController {
  MarkdownSyntaxController({super.text, this.tags = false});

  /// Colours `#tags` (where they become keywords, as on Capture).
  final bool tags;

  static final _heading = RegExp(r'^(#{1,6})(\s+)(.*)$');
  static final _quote = RegExp(r'^(>\s?)(.*)$');
  static final _list = RegExp(r'^(\s*)([-*+]|\d+\.)(\s+)(.*)$');
  static final _inline = RegExp(
    r'(\*\*[^*]+\*\*)|(__[^_]+__)|(`[^`]+`)|(\*[^*\s][^*]*\*)'
    r'|((?<![A-Za-z0-9])_[^_\s][^_]*_(?![A-Za-z0-9]))'
    r'|(!?\[[^\]]*\]\([^)]*\))'
    // Math: $$...$$ (7) and $...$ (8), same rules as the renderer.
    r'|(\$\$[^$]+\$\$)|((?<![\\$])\$(?=\S)[^$\n]*?\S\$(?![\d$]))',
  );

  /// LaTeX while it is typed: monospaced, in its own colour, `$` dimmed.
  static TextStyle get _math => TextStyle(
    fontFamily: TextStyles.mono,
    fontFamilyFallback: TextStyles.monoFallback,
    fontSize: TextSize.large,
    color: Palette.math,
  );

  static TextStyle get _dim => TextStyle(color: Palette.faint);

  /// `(note:1795950525874754)`: faint and small, so the id is there (the
  /// link needs it) but reads as a footnote, not as words.
  static TextStyle get noteIdStyle => TextStyle(
    color: Palette.faint.withValues(alpha: 0.7),
    fontSize: TextSize.tiny,
  );
  static TextStyle get _mono => TextStyle(
    fontFamily: TextStyles.mono,
    fontFamilyFallback: TextStyles.monoFallback,
    fontSize: TextSize.large,
  );

  /// A line of a code block: monospaced at the code box's line height.
  static TextStyle get _code => _mono.copyWith(height: 1.45);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // While an input method is composing, keep its underline intact.
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final base = style ?? const TextStyle();
    final lines = text.split('\n');
    final spans = <InlineSpan>[];
    var fence = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final last = i == lines.length - 1;
      // Code (fence lines and the lines between) sits tight, as in the code
      // box, not at the reading text's roomy prose line height. The line
      // break goes inside the same span: a line is as tall as its tallest
      // span, so a prose-styled break would spread code lines apart again.
      final isFence = line.trimLeft().startsWith('```');
      if (isFence || fence) {
        final style = isFence ? _code.merge(_dim) : _code;
        if (isFence) fence = !fence;
        spans.add(TextSpan(text: last ? line : '$line\n', style: style));
        continue;
      }
      spans.addAll(_line(line));
      if (!last) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(style: base, children: spans);
  }

  List<InlineSpan> _line(String line) {
    final h = _heading.firstMatch(line);
    if (h != null) {
      final size = switch (h[1]!.length) {
        1 => 26.0,
        2 => 22.0,
        3 => 19.0,
        _ => 17.0,
      };
      final heading = TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 1.35,
      );
      return [
        TextSpan(text: '${h[1]}${h[2]}', style: heading.merge(_dim)),
        TextSpan(style: heading, children: _inlines(h[3]!)),
      ];
    }
    final q = _quote.firstMatch(line);
    if (q != null) {
      return [
        TextSpan(
          text: q[1],
          style: TextStyle(color: Palette.accent),
        ),
        TextSpan(
          style: TextStyle(color: Palette.muted, fontStyle: FontStyle.italic),
          children: _inlines(q[2]!),
        ),
      ];
    }
    final l = _list.firstMatch(line);
    if (l != null) {
      return [
        TextSpan(text: l[1]),
        TextSpan(
          text: l[2],
          style: TextStyle(color: Palette.accent),
        ),
        TextSpan(text: l[3]),
        ..._inlines(l[4]!),
      ];
    }
    return _inlines(line);
  }

  List<InlineSpan> _inlines(String s) {
    final out = <InlineSpan>[];
    var pos = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > pos) out.addAll(_tagged(s.substring(pos, m.start)));
      final t = m[0]!;
      if (m[1] != null || m[2] != null) {
        out.addAll(
          _wrapped(t, 2, const TextStyle(fontWeight: FontWeight.w700)),
        );
      } else if (m[3] != null) {
        out.addAll(_wrapped(t, 1, _mono));
      } else if (m[4] != null || m[5] != null) {
        out.addAll(
          _wrapped(t, 1, const TextStyle(fontStyle: FontStyle.italic)),
        );
      } else if (m[7] != null) {
        out.addAll(_wrapped(t, 2, _math));
      } else if (m[8] != null) {
        out.addAll(_wrapped(t, 1, _math));
      } else {
        // Link or image: label in the accent colour, address dimmed; a
        // note link's id (a long timestamp) smaller still.
        final close = t.indexOf('](');
        final address = t.substring(close + 1);
        out
          ..add(
            TextSpan(
              text: t.substring(0, close + 1),
              style: TextStyle(color: Palette.accent),
            ),
          )
          ..add(
            TextSpan(
              text: address,
              style: address.startsWith('(note:') ? noteIdStyle : _dim,
            ),
          );
      }
      pos = m.end;
    }
    if (pos < s.length) out.addAll(_tagged(s.substring(pos)));
    return out;
  }

  /// Plain text with each `#tag` in the accent colour, so it is clear
  /// which words become keywords.
  List<InlineSpan> _tagged(String s) {
    if (!tags) return [TextSpan(text: s)];
    final out = <InlineSpan>[];
    var pos = 0;
    for (final m in inlineTagRe.allMatches(s)) {
      if (m.start > pos) out.add(TextSpan(text: s.substring(pos, m.start)));
      out.add(
        TextSpan(
          text: m[0],
          style: TextStyle(color: Palette.accent),
        ),
      );
      pos = m.end;
    }
    if (pos < s.length) out.add(TextSpan(text: s.substring(pos)));
    return out;
  }

  /// Marker, styled content, marker: `**`, `bold`, `**`.
  List<InlineSpan> _wrapped(String t, int n, TextStyle inner) => [
    TextSpan(text: t.substring(0, n), style: _dim),
    TextSpan(text: t.substring(n, t.length - n), style: inner),
    TextSpan(text: t.substring(t.length - n), style: _dim),
  ];
}

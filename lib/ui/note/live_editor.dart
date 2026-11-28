import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/note/markdown_tools.dart';
import 'package:zettel_app/ui/theme.dart';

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
  });

  final AppState state;
  final TextEditingController controller;
  final String hint;

  @override
  State<LiveMarkdownEditor> createState() => LiveMarkdownEditorState();
}

class LiveMarkdownEditorState extends State<LiveMarkdownEditor> {
  final _block = MarkdownSyntaxController();
  final _focus = FocusNode();
  List<String> _blocks = [];
  int? _active;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _blocks = splitBlocks(widget.controller.text);
    widget.controller.addListener(_onSourceChanged);
    _block.addListener(_onBlockChanged);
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
    if (text == _blocks[i]) return;
    _blocks[i] = text;
    // Enter on an empty line ends the paragraph and starts the next one.
    final cursor = _block.selection.baseOffset;
    if (text.endsWith('\n\n') && cursor == text.length) {
      _splitActiveAt(cursor);
      return;
    }
    _push();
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
      _syncing = true;
      _block.value = TextEditingValue(
        text: _blocks[i],
        selection: TextSelection.collapsed(offset: at ?? _blocks[i].length),
      );
      _syncing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// Finishes editing: the paragraph renders (and splits, if it now holds
  /// several).
  void _deactivate() {
    if (_active == null) return;
    setState(() {
      _push();
      _reload();
    });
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
      _activate(i - 1); // the empty paragraph is removed on the way
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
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
    final children = <Widget>[];
    for (var i = 0; i < _blocks.length; i++) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: i == _active ? _editing() : _rendered(i),
        ),
      );
    }

    return Container(
      key: const Key('live-editor'),
      decoration: BoxDecoration(
        color: Palette.paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _active != null ? Palette.accent : Palette.border,
        ),
      ),
      child: GestureDetector(
        // A click on empty space below the text continues at the end.
        behavior: HitTestBehavior.opaque,
        onTap: _activateEnd,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
          children: [
            if (_blocks.isEmpty)
              Text(
                widget.hint,
                style: TextStyles.reading.copyWith(color: Palette.faint),
              ),
            ...children,
          ],
        ),
      ),
    );
  }

  /// The paragraph being edited, plus a live preview under it while it
  /// holds a formula (`$`), so math can be checked as it is typed.
  Widget _editing() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _editingField(),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _block,
        builder: (context, value, _) {
          if (!value.text.contains(r'$')) return const SizedBox.shrink();
          return Container(
            key: const Key('live-math-preview'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: Palette.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Palette.border),
            ),
            child: MarkdownView(
              value.text,
              resolvePath: widget.state.resolvePath,
              selectable: false,
            ),
          );
        },
      ),
    ],
  );

  Widget _editingField() => Focus(
    onKeyEvent: _onKey,
    child: TextField(
      key: const Key('live-block-input'),
      controller: _block,
      focusNode: _focus,
      maxLines: null,
      style: TextStyles.reading,
      cursorColor: Palette.accent,
      decoration: const InputDecoration(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
    ),
  );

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
      title: const Text('Figure', style: TextStyles.pageTitle),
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
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFE08A7A)),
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

/// Styles Markdown while it is typed, without hiding anything: headings
/// grow, bold and italic show, markers (`#`, `**`, `>`) are dimmed. The
/// text itself is untouched, so the cursor and selection behave normally.
class MarkdownSyntaxController extends TextEditingController {
  MarkdownSyntaxController({super.text});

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
  static const _math = TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: ['Menlo', 'DejaVu Sans Mono', 'Liberation Mono'],
    fontSize: 15,
    color: Color(0xFF8CC8C0),
  );

  static const _dim = TextStyle(color: Palette.faint);
  static const _mono = TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: ['Menlo', 'DejaVu Sans Mono', 'Liberation Mono'],
    fontSize: 15,
  );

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
      if (line.trimLeft().startsWith('```')) {
        fence = !fence;
        spans.add(TextSpan(text: line, style: _mono.merge(_dim)));
      } else if (fence) {
        spans.add(TextSpan(text: line, style: _mono));
      } else {
        spans.addAll(_line(line));
      }
      if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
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
          style: const TextStyle(color: Palette.accent),
        ),
        TextSpan(
          style: const TextStyle(
            color: Palette.muted,
            fontStyle: FontStyle.italic,
          ),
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
          style: const TextStyle(color: Palette.accent),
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
      if (m.start > pos) out.add(TextSpan(text: s.substring(pos, m.start)));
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
        // Link or image: label in the accent colour, address dimmed.
        final close = t.indexOf('](');
        out
          ..add(
            TextSpan(
              text: t.substring(0, close + 1),
              style: const TextStyle(color: Palette.accent),
            ),
          )
          ..add(TextSpan(text: t.substring(close + 1), style: _dim));
      }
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

import 'dart:io' show FileSystemException;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/note/keyword_editor.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/resize_handle.dart';

/// Markdown source editor with a toolbar and a live preview that updates as
/// you type: side by side when the pane is wide, stacked when narrow.
/// `[[...]]` is plain text here: links with reasons come from the link
/// picker, never from body syntax.
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  /// Below this width the preview stacks under the editor.
  static const _splitMinWidth = 760.0;

  late final _title = TextEditingController(text: widget.note.title);
  late final _body = TextEditingController(text: widget.note.body);
  final _bodyFocus = FocusNode();
  String? _error;

  // Fleeting notes are body and timestamp only.
  bool get _hasTitle => widget.note.type != NoteType.fleeting;

  @override
  void initState() {
    super.initState();
    widget.state.registerDraft(this, _isDirty);
    _title.addListener(widget.state.draftEdited);
    _body.addListener(widget.state.draftEdited);
  }

  bool _isDirty() =>
      _body.text != widget.note.body ||
      (_hasTitle && _title.text.trim() != widget.note.title);

  @override
  void dispose() {
    _title.removeListener(widget.state.draftEdited);
    _body.removeListener(widget.state.draftEdited);
    widget.state.unregisterDraft(this);
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _save() {
    try {
      widget.state.saveEdit(
        widget.note.id,
        title: _hasTitle ? _title.text : null,
        body: _body.text,
      );
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  /// Wraps the selection in [left]/[right] (e.g. `**bold**`). With no
  /// selection, inserts the pair and puts the cursor between them.
  void _wrap(String left, [String? right]) {
    final r = right ?? left;
    final v = _body.value;
    final text = v.text;
    final start = v.selection.isValid ? v.selection.start : text.length;
    final end = v.selection.isValid ? v.selection.end : text.length;
    final selected = text.substring(start, end);
    _body.value = TextEditingValue(
      text: text.replaceRange(start, end, '$left$selected$r'),
      selection: selected.isEmpty
          ? TextSelection.collapsed(offset: start + left.length)
          : TextSelection(
              baseOffset: start + left.length,
              extentOffset: end + left.length,
            ),
    );
    _bodyFocus.requestFocus();
  }

  /// Picks an image and inserts it as Markdown on its own line at the cursor,
  /// replacing any selection.
  Future<void> _insertImage() async {
    final path = await widget.state.files.pickImage();
    if (path == null || !mounted) return;
    final v = _body.value;
    final text = v.text;
    final start = v.selection.isValid ? v.selection.start : text.length;
    final end = v.selection.isValid ? v.selection.end : text.length;
    final before = start == 0 || text[start - 1] == '\n' ? '' : '\n';
    final after = end == text.length || text[end] == '\n' ? '' : '\n';
    final String stored;
    try {
      stored = widget.state.importFile(path);
    } on FileSystemException catch (e) {
      setState(() => _error = 'Could not copy the image: ${e.message}');
      return;
    }
    final insert = '$before${imageMarkdown(stored)}$after';
    _body.value = TextEditingValue(
      text: text.replaceRange(start, end, insert),
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
    _bodyFocus.requestFocus();
  }

  /// Toggles [prefix] (e.g. `- `, `> `) on every line touched by the
  /// selection.
  void _prefixLines(String prefix) {
    final v = _body.value;
    final text = v.text;
    final start = v.selection.isValid ? v.selection.start : text.length;
    final end = v.selection.isValid ? v.selection.end : text.length;
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final lines = text.substring(lineStart, end).split('\n');
    final allHave = lines.every((l) => l.startsWith(prefix));
    final changed = lines
        .map((l) => allHave ? l.substring(prefix.length) : '$prefix$l')
        .join('\n');
    _body.value = TextEditingValue(
      text: text.replaceRange(lineStart, end, changed),
      selection: TextSelection(
        baseOffset: lineStart,
        extentOffset: lineStart + changed.length,
      ),
    );
    _bodyFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    const noBorder = InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      isDense: true,
    );

    final tools = [
      (Icons.format_bold, 'Bold (Ctrl+B)', () => _wrap('**')),
      (Icons.format_italic, 'Italic (Ctrl+I)', () => _wrap('_')),
      (Icons.title, 'Heading', () => _prefixLines('## ')),
      (Icons.format_list_bulleted, 'List', () => _prefixLines('- ')),
      (Icons.format_quote_outlined, 'Quote', () => _prefixLines('> ')),
      (Icons.code, 'Code', () => _wrap('`')),
      (Icons.image_outlined, 'Insert image', _insertImage),
    ];

    final editor = TextField(
      key: const Key('edit-body'),
      controller: _body,
      focusNode: _bodyFocus,
      autofocus: !_hasTitle,
      expands: true,
      maxLines: null,
      minLines: null,
      textAlignVertical: TextAlignVertical.top,
      style: TextStyles.reading,
      decoration: const InputDecoration(
        hintText: 'Write in Markdown',
        contentPadding: EdgeInsets.all(18),
      ),
    );

    // Rebuilds only the preview on each keystroke, not the whole editor.
    final preview = Container(
      key: const Key('live-preview'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _body,
        builder: (context, value, _) => SingleChildScrollView(
          child: value.text.trim().isEmpty
              ? const Text(
                  'Preview appears as you type.',
                  style: TextStyles.body,
                )
              : MarkdownView(value.text, resolvePath: widget.state.resolvePath),
        ),
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.state.cancelEdit,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            _wrap('**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            _wrap('_'),
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 12, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasTitle) ...[
              TextField(
                key: const Key('edit-title'),
                controller: _title,
                autofocus: true,
                style: TextStyles.noteTitle,
                decoration: noBorder.copyWith(hintText: 'Title'),
              ),
              const SizedBox(height: 10),
            ],
            // Title, then keywords, then content: tab order follows. Keyword
            // changes apply at once, like in the reading view; Cancel only
            // drops title and body edits.
            KeywordEditor(state: widget.state, note: widget.note),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final (icon, tip, action) in tools)
                  IconButton(
                    tooltip: tip,
                    onPressed: action,
                    icon: Icon(icon, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final state = widget.state;
                  const gap = 16.0; // doubles as the drag handle
                  final wide = constraints.maxWidth >= _splitMinWidth;
                  final total =
                      (wide ? constraints.maxWidth : constraints.maxHeight) -
                      gap;
                  final first = total * state.editorSplit;
                  final handle = ResizeHandle(
                    key: const Key('resize-editor'),
                    axis: wide ? Axis.horizontal : Axis.vertical,
                    onDrag: (d) => state.setEditorSplit((first + d) / total),
                    onReset: () =>
                        state.setEditorSplit(AppState.editorSplitDefault),
                  );
                  return Flex(
                    direction: wide ? Axis.horizontal : Axis.vertical,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: wide ? first : null,
                        height: wide ? null : first,
                        child: editor,
                      ),
                      SizedBox(
                        width: wide ? gap : null,
                        height: wide ? null : gap,
                        child: handle,
                      ),
                      Expanded(child: preview),
                    ],
                  );
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFE08A7A), fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(onPressed: _save, child: const Text('Save')),
                TextButton(
                  onPressed: widget.state.cancelEdit,
                  style: TextButton.styleFrom(foregroundColor: Palette.muted),
                  child: const Text('Cancel'),
                ),
                const Text(
                  'Ctrl+S saves. Esc cancels.',
                  style: TextStyles.meta,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/note/live_editor.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/note/markdown_tools.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/resize_handle.dart';

/// Where a note's text is written: Live/Source tabs, the Markdown toolbar,
/// then the text. Live (the default) formats as you type; Source is plain
/// Markdown, with a preview beside or below it when [sourcePreview] is on.
/// The choice is [AppState.sourceMode], shared by every editor.
///
/// Used by the note editor, Promote and the literature note dialog (Capture
/// has its own layout around the same pieces).
class MarkdownWriter extends StatefulWidget {
  const MarkdownWriter({
    super.key,
    required this.state,
    required this.controller,
    required this.sourceKey,
    this.height,
    this.hint = 'Start writing. Markdown turns into formatting as you type.',
    this.sourceHint = 'Write in Markdown',
    this.sourcePreview = false,
    this.linkFrom,
    this.autofocus = false,
    this.onError,
  });

  final AppState state;

  /// The whole text as Markdown; the single source of truth.
  final TextEditingController controller;

  /// Key of the Source text field (tests and focus look it up).
  final Key sourceKey;

  /// Fixed height of the text area; null fills the space given.
  final double? height;

  final String hint;
  final String sourceHint;

  /// Source mode shows a live preview beside (wide) or below (narrow).
  final bool sourcePreview;

  /// The note being edited, for the toolbar's Link note.
  final Note? linkFrom;

  final bool autofocus;

  /// A toolbar error (e.g. a file that could not be copied in).
  final ValueChanged<String>? onError;

  @override
  State<MarkdownWriter> createState() => MarkdownWriterState();
}

class MarkdownWriterState extends State<MarkdownWriter> {
  /// Below this width the Source preview stacks under the editor.
  static const _splitMinWidth = 760.0;

  final _live = GlobalKey<LiveMarkdownEditorState>();
  final _sourceFocus = FocusNode();
  String? _error;

  bool get _source => widget.state.sourceMode;

  @override
  void dispose() {
    _sourceFocus.dispose();
    super.dispose();
  }

  void _setSource(bool on) {
    // setState too: inside a dialog nothing else rebuilds on the change.
    setState(() => widget.state.setSourceMode(on));
    if (on) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sourceFocus.requestFocus();
      });
    }
  }

  /// Where toolbar buttons and Ctrl+B/I act: the paragraph being edited in
  /// Live, the whole text in Source.
  EditTarget target() {
    final live = _live.currentState;
    if (!_source && live != null) return live.target();
    return (controller: widget.controller, focus: _sourceFocus);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;

    final tabs = SegmentedButton<bool>(
      key: const Key('writer-tabs'),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12.5),
        selectedBackgroundColor: Palette.selected,
        selectedForegroundColor: Palette.text,
        foregroundColor: Palette.muted,
        side: BorderSide(color: Palette.border),
      ),
      segments: const [
        ButtonSegment(
          value: false,
          label: Text('Live'),
          tooltip: 'Formatted as you type (Ctrl+/)',
        ),
        ButtonSegment(
          value: true,
          label: Text('Source'),
          tooltip: 'Plain Markdown (Ctrl+/)',
        ),
      ],
      selected: {_source},
      onSelectionChanged: (s) => _setSource(s.first),
    );

    final toolbar = MarkdownToolbar(
      state: state,
      target: target,
      linkFrom: widget.linkFrom,
      onError: (m) {
        setState(() => _error = m);
        widget.onError?.call(m);
      },
      onBlockInserted: () => _source ? null : _live.currentState?.afterInsert(),
    );

    final header = LayoutBuilder(
      builder: (context, c) => c.maxWidth < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [tabs, const SizedBox(height: 6), toolbar],
            )
          : Row(
              children: [
                tabs,
                const SizedBox(width: 12),
                Expanded(child: toolbar),
              ],
            ),
    );

    final body = _source ? _sourceArea() : _liveArea();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
            _setSource(!_source),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            wrapSelection(target().controller, '**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            wrapSelection(target().controller, '_'),
      },
      child: Column(
        mainAxisSize: widget.height == null
            ? MainAxisSize.max
            : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 8),
          if (widget.height == null)
            Expanded(child: body)
          else
            SizedBox(height: widget.height, child: body),
          if (_error != null && widget.onError == null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Palette.danger, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  Widget _liveArea() => LiveMarkdownEditor(
    key: _live,
    state: widget.state,
    controller: widget.controller,
    hint: widget.hint,
  );

  Widget _sourceArea() {
    final editor = TextField(
      key: widget.sourceKey,
      controller: widget.controller,
      focusNode: _sourceFocus,
      autofocus: widget.autofocus,
      expands: true,
      maxLines: null,
      minLines: null,
      textAlignVertical: TextAlignVertical.top,
      style: TextStyles.reading,
      decoration: InputDecoration(
        hintText: widget.sourceHint,
        contentPadding: const EdgeInsets.all(18),
      ),
    );
    if (!widget.sourcePreview) return editor;

    // Rebuilds only the preview on each keystroke, not the whole editor.
    final preview = Container(
      key: const Key('live-preview'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => SingleChildScrollView(
          child: value.text.trim().isEmpty
              ? Text('Preview appears as you type.', style: TextStyles.body)
              : MarkdownView(
                  value.text,
                  resolvePath: widget.state.resolvePath,
                  onOpen: widget.state.openLink,
                ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final state = widget.state;
        const gap = 16.0; // doubles as the drag handle
        final wide = constraints.maxWidth >= _splitMinWidth;
        final total =
            (wide ? constraints.maxWidth : constraints.maxHeight) - gap;
        final first = total * state.editorSplit;
        final handle = ResizeHandle(
          key: const Key('resize-editor'),
          axis: wide ? Axis.horizontal : Axis.vertical,
          onDrag: (d) => state.setEditorSplit((first + d) / total),
          onReset: () => state.setEditorSplit(AppState.editorSplitDefault),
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
    );
  }
}

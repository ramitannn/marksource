import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/note/live_editor.dart';
import 'package:zettel_app/ui/note/markdown_tools.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

/// Detailed capture: Markdown formatted as you type (Live), figures with
/// captions, PDF links, optional keywords; Source shows the plain text. Still a fleeting note (text and timestamp, no title, no
/// required fields), so it lands in the inbox like a quick capture does.
/// For one line from anywhere, use quick capture (Ctrl+N).
class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.state});

  final AppState state;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  late final _body = TextEditingController(text: widget.state.captureDraft);
  final _bodyFocus = FocusNode();
  final _keyword = TextEditingController();

  /// Live (formatted as you type) or Source (plain Markdown).
  bool _source = false;
  final _live = GlobalKey<LiveMarkdownEditorState>();
  String? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Keep the draft in AppState so leaving the page does not lose it.
    _body.addListener(() => widget.state.captureDraft = _body.text);
  }

  @override
  void didUpdateWidget(CapturePage old) {
    super.didUpdateWidget(old);
    // Quick capture's "More options" can add to the draft while this page
    // is open.
    if (widget.state.captureDraft != _body.text) {
      _body.text = widget.state.captureDraft;
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _bodyFocus.dispose();
    _keyword.dispose();
    super.dispose();
  }

  List<String> get _keywords => widget.state.captureKeywords;

  void _setSource(bool on) {
    setState(() => _source = on);
    if (on) _bodyFocus.requestFocus();
  }

  /// Where toolbar buttons and Ctrl+B/I act: the paragraph being edited in
  /// Live, the whole text in Source.
  EditTarget _target() {
    final live = _live.currentState;
    if (!_source && live != null) return live.target();
    return (controller: _body, focus: _bodyFocus);
  }

  void _addKeywords(String text) {
    final words = text
        .split(',')
        .map((w) => w.trim().toLowerCase())
        .where((w) => w.isNotEmpty && !_keywords.contains(w));
    setState(() => _keywords.addAll(words));
    _keyword.clear();
  }

  void _save() {
    // A keyword typed but not yet confirmed with Enter still counts.
    if (_keyword.text.trim().isNotEmpty) _addKeywords(_keyword.text);
    final note = widget.state.captureNote(_body.text, keywords: _keywords);
    if (note == null) {
      setState(() => _error = 'Write something first.');
      return;
    }
    _body.clear();
    setState(() {
      _keywords.clear();
      _error = null;
      _status = 'Captured. ${widget.state.vault.inbox().length} in inbox.';
    });
    _bodyFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;

    final keywords = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final k in _keywords)
          InputChip(
            label: Text(k),
            onDeleted: () => setState(() => _keywords.remove(k)),
            deleteButtonTooltipMessage: 'Remove',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        SizedBox(
          width: 240,
          child: Tooltip(
            message: 'Optional. When would you want to find this again?',
            child: TextField(
              key: const Key('capture-keyword'),
              controller: _keyword,
              onSubmitted: _addKeywords,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: 'Keywords (optional)',
                prefixIcon: Icon(Icons.tag, size: 16, color: Palette.faint),
                prefixIconConstraints: BoxConstraints(minWidth: 32),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 8,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final source = TextField(
      key: const Key('capture-body'),
      controller: _body,
      focusNode: _bodyFocus,
      autofocus: true,
      expands: true,
      maxLines: null,
      minLines: null,
      textAlignVertical: TextAlignVertical.top,
      style: TextStyles.reading,
      decoration: const InputDecoration(
        hintText: 'Markdown source.',
        contentPadding: EdgeInsets.all(18),
      ),
    );

    final live = LiveMarkdownEditor(
      key: _live,
      state: state,
      controller: _body,
      hint:
          'A thought, a quote, a question. Start a line with # for a '
          'heading or - for a list; it formats as you type.',
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
            _setSource(!_source),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            wrapSelection(_target().controller, '**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            wrapSelection(_target().controller, '_'),
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          PageHeader(
            title: 'Capture',
            subtitle: 'Write it down now. Sort it in the inbox later.',
            // Icon only: this page can be squeezed to list width.
            stackAction: false,
            action: IconButton(
              key: const Key('open-quick-capture'),
              tooltip: 'Quick capture (Ctrl+N)',
              onPressed: state.openQuickCapture,
              icon: const Icon(Icons.bolt, size: 20),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                keywords,
                const SizedBox(height: 8),
                // Side by side when there is room; stacked when narrow so
                // neither the switch nor the toolbar gets squeezed.
                LayoutBuilder(
                  builder: (context, c) {
                    final tabs = SegmentedButton<bool>(
                      key: const Key('capture-tabs'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 12.5),
                        selectedBackgroundColor: Palette.selected,
                        selectedForegroundColor: Palette.text,
                        foregroundColor: Palette.muted,
                        side: const BorderSide(color: Palette.border),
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
                      target: _target,
                      onError: (m) => setState(() => _error = m),
                      onBlockInserted: () =>
                          _source ? null : _live.currentState?.afterInsert(),
                    );
                    if (c.maxWidth < 560) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [tabs, const SizedBox(height: 6), toolbar],
                      );
                    }
                    return Row(
                      children: [
                        tabs,
                        const SizedBox(width: 12),
                        Expanded(child: toolbar),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                SizedBox(height: 420, child: _source ? source : live),
                const SizedBox(height: 14),
                // Wrap, not Row: this page shrinks when a note is open.
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton(
                      key: const Key('capture-save'),
                      onPressed: _save,
                      child: const Text('Save to inbox'),
                    ),
                    const Text('Ctrl+Enter', style: TextStyles.meta),
                    if (_error != null)
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFE08A7A),
                          fontSize: 13,
                        ),
                      )
                    else if (_status != null)
                      Text(_status!, style: TextStyles.body),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

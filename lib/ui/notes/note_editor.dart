import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/markdown_writer.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/notes/keyword_editor.dart';
import 'package:material_ui/material_ui.dart';

/// Edits a note in place: title, keywords, then the text, kept as quiet
/// as Capture: no toolbar or tabs. In Live (the default) the text grows
/// with the page; `/` inserts a figure, PDF, note link or formula,
/// selecting text shows a formatting bubble, and `#word` becomes a keyword
/// on save. The "..." menu holds the same inserts and the Source view
/// (Ctrl+/): plain borderless Markdown, no split preview. Opens in Live
/// every time, like Capture.
/// `[[...]]` is plain text here: links with reasons come from the link
/// picker, never from body syntax. Link note places a clickable
/// `[text](note:id)` in the text, for a note this one links to (or is
/// linked to there and then, with a reason).
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _title = TextEditingController(text: widget.note.title);
  late final _body = MarkdownSourceController(text: widget.note.body);
  final _writer = GlobalKey<MarkdownWriterState>();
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
    super.dispose();
  }

  void _save() {
    final note = widget.note;
    // Read before saving: the editor closes on save.
    final tags = inlineTags(_body.text)
        .where((t) => !note.keywords.contains(t))
        .toList();
    try {
      widget.state.saveEdit(
        note.id,
        title: _hasTitle ? _title.text : null,
        body: _body.text,
      );
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (tags.isNotEmpty) widget.state.vault.addKeywords(note.id, tags);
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

    final top = [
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
      // changes apply at once, like in the reading view (Cancel only drops
      // title and body edits); #words in the text are added on save.
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: KeywordEditor(state: widget.state, note: widget.note),
          ),
          WriterMenu(writer: _writer, prefix: 'editor'),
        ],
      ),
      const SizedBox(height: 10),
    ];

    final writer = MarkdownWriter(
      key: _writer,
      state: widget.state,
      controller: _body,
      sourceKey: const Key('edit-body'),
      quiet: true,
      // The "..." menu's label follows Ctrl+/ too.
      onSourceChanged: (_) => setState(() {}),
      autofocus: !_hasTitle,
      linkFrom: widget.note,
      hint:
          'Write. Type / to insert a figure, PDF, link or formula; '
          '#word adds a keyword.',
      sourceHint: 'Markdown source. Type / to insert.',
      onError: (m) => setState(() => _error = m),
    );

    return CallbackShortcuts(
      bindings: {
        for (final k in Hotkeys.of(HotkeyAction.save)) k: _save,
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.state.cancelEdit,
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 12, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              // One page that scrolls, the text growing as you write, in
              // Live and in Source alike (no split preview).
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...top, writer],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Palette.danger, fontSize: TextSize.ui),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('edit-save'),
                  onPressed: _save,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Save', maxLines: 1),
                      const SizedBox(width: 10),
                      Text(
                        Hotkeys.label(HotkeyAction.save),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: TextSize.tiny,
                          fontWeight: FontWeight.w400,
                          color: Palette.onAccent.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Esc',
                  child: TextButton(
                    onPressed: widget.state.cancelEdit,
                    style: TextButton.styleFrom(foregroundColor: Palette.muted),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:io' show FileSystemException;

import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart' show VaultRuleError;
import 'package:marksource/platform/claude_skill.dart' show skillName;
import 'package:marksource/ui/ai_slipbox/ai_look.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/editor/markdown_writer.dart';
import 'package:marksource/ui/theme/colors.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/folders/folder_dialogs.dart';
import 'package:material_ui/material_ui.dart';

/// Edits one AI vault entry ([entry] null: a new one). Entries are short,
/// so this is a plain form; Save (Ctrl+S) writes it and counts as a check.
/// The action bar stays at the bottom so Save never scrolls out of view.
class AiEntryPane extends StatefulWidget {
  const AiEntryPane({super.key, required this.state, this.entry});

  final AppState state;
  final AiEntry? entry;

  @override
  State<AiEntryPane> createState() => _AiEntryPaneState();
}

class _Attachment {
  _Attachment(this.path, this.type, String summary, String pages)
    : summary = TextEditingController(text: summary),
      pages = TextEditingController(text: pages);

  final String path;
  final AttachmentType type;
  final TextEditingController summary;
  final TextEditingController pages;

  AiAttachment build() => AiAttachment(
    path: path,
    type: type,
    summary: summary.text.trim(),
    pages: pages.text.trim(),
  );

  void dispose() {
    summary.dispose();
    pages.dispose();
  }
}

class _AiEntryPaneState extends State<AiEntryPane> {
  late AiKind _kind = widget.entry?.kind ?? AiKind.knowledge;
  late final _title = TextEditingController(text: widget.entry?.title);
  late final _hook = TextEditingController(text: widget.entry?.hook);
  late final List<String> _tags = [...?widget.entry?.tags];
  final _tagInput = TextEditingController();
  late final _body = TextEditingController(text: widget.entry?.body);
  late final List<_Attachment> _files = [
    for (final a in widget.entry?.attachments ?? const <AiAttachment>[])
      _Attachment(a.path, a.type, a.summary, a.pages),
  ];
  String? _error;
  String? _saved;

  /// Folder picked for a new entry, applied when it is first saved.
  /// Existing entries move straight away, like notes.
  String? _newFolder;

  /// The body editor: quiet, like the note editor (`/`, the selection
  /// bubble, and the "..." menu for inserts and Source).
  final _writer = GlobalKey<MarkdownWriterState>();

  // The index card's border lights up while either field has focus.
  late final _titleFocus = FocusNode()..addListener(_refresh);
  late final _hookFocus = FocusNode()..addListener(_refresh);

  void _refresh() {
    if (mounted) setState(() {});
  }

  bool get _isNew => widget.entry == null;

  static final _space = RegExp(r'\s+');

  @override
  void initState() {
    super.initState();
    widget.state.registerDraft(this, _dirty);
    for (final c in [_title, _hook]) {
      c.addListener(_changed);
    }
    _body.addListener(_bodyChanged);
  }

  void _changed() {
    widget.state.draftEdited();
    // The index line and the hook counter follow the text.
    setState(() => _saved = null);
  }

  /// Body keystrokes rebuild only the word count (a [ListenableBuilder]),
  /// not the whole form.
  void _bodyChanged() {
    widget.state.draftEdited();
    if (_saved != null) setState(() => _saved = null);
  }

  bool _dirty() {
    final e = widget.entry;
    if (e == null) {
      return _title.text.trim().isNotEmpty ||
          _hook.text.trim().isNotEmpty ||
          _body.text.trim().isNotEmpty ||
          _tags.isNotEmpty ||
          _files.isNotEmpty;
    }
    return _title.text.trim() != e.title ||
        _hook.text.trim() != e.hook ||
        _body.text.trim() != e.body ||
        _kind != e.kind ||
        _tags.join(',') != e.tags.join(',') ||
        _files.length != e.attachments.length ||
        [
          for (var i = 0; i < _files.length; i++)
            _files[i].summary.text.trim() != e.attachments[i].summary ||
                _files[i].pages.text.trim() != e.attachments[i].pages,
        ].any((d) => d);
  }

  @override
  void dispose() {
    widget.state.unregisterDraft(this);
    for (final c in [_title, _hook, _body, _tagInput]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _hookFocus.dispose();
    for (final f in _files) {
      f.dispose();
    }
    super.dispose();
  }

  void _edited(VoidCallback change) {
    setState(change);
    widget.state.draftEdited();
    _saved = null;
  }

  void _setKind(AiKind k) => _edited(() {
    _kind = k;
    // A rule is only useful with its reason and how to apply it.
    if (k == AiKind.rule && _body.text.trim().isEmpty) {
      _body.text = 'Why: \n\nHow to apply: ';
    }
  });

  void _addTags(String text) {
    final fresh = AiVault.cleanTags(text.split(','))
        .where((t) => !_tags.contains(t));
    _edited(() => _tags.addAll(fresh));
    _tagInput.clear();
  }

  Future<void> _attach() async {
    final state = widget.state;
    final path = await state.files.pickAttachment();
    if (path == null || !mounted) return;
    final type = AttachmentType.fromPath(path);
    if (type == null) {
      setState(() => _error = 'Attach an image, a PDF or a video.');
      return;
    }
    final String stored;
    try {
      stored = state.importFile(path);
    } on FileSystemException catch (e) {
      setState(() => _error = 'Could not copy ${fileName(path)}: ${e.message}');
      return;
    }
    _edited(() {
      _files.add(_Attachment(stored, type, '', ''));
      _error = null;
    });
  }

  void _save() {
    // A tag typed but not confirmed with Enter still counts.
    if (_tagInput.text.trim().isNotEmpty) _addTags(_tagInput.text);
    final ai = widget.state.ai;
    final attachments = [for (final f in _files) f.build()];
    try {
      final saved = _isNew
          ? ai.add(
              kind: _kind,
              title: _title.text,
              hook: _hook.text,
              body: _body.text,
              tags: _tags,
              attachments: attachments,
              folder: _newFolder,
            )
          : ai.update(
              widget.entry!.id,
              kind: _kind,
              title: _title.text,
              hook: _hook.text,
              body: _body.text,
              tags: _tags,
              attachments: attachments,
            );
      widget.state.unregisterDraft(this);
      setState(() {
        _error = null;
        _saved = 'Saved. Claude sees it in the index now.';
      });
      if (_isNew) widget.state.openAiEntry(saved.id);
    } on AiVaultError catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Palette.paper,
          title: Text(title, style: TextStyles.pageTitle),
          content: SizedBox(
            width: 440,
            child: Text(text, style: TextStyles.body),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('ai-confirm-ok'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _delete() async {
    final e = widget.entry;
    if (e == null) return;
    if (!await _confirm(
      'Delete "${e.title}"?',
      'Claude will no longer see it. Attached files stay in files/.',
      'Delete',
    )) {
      return;
    }
    widget.state
      ..unregisterDraft(this)
      ..ai.delete(e.id)
      ..openAiEntry(null);
  }

  Future<void> _split() async {
    final e = widget.entry;
    if (e == null) return;
    if (_dirty()) {
      setState(() => _error = 'Save your changes first, then split.');
      return;
    }
    final n = AiVault.sectionsOf(e.body).sections.length;
    if (!await _confirm(
      'Split into $n entries?',
      'Each "## " section becomes its own entry, with the same kind and tags '
          'and its first sentence as "when to use" (check those). This entry '
          'keeps its intro and a list of the new ones. Claude then opens only '
          'the section a question needs.',
      'Split',
    )) {
      return;
    }
    try {
      widget.state.unregisterDraft(this);
      widget.state.ai.splitByHeadings(e.id);
      widget.state.openAiEntry(e.id);
    } on AiVaultError catch (err) {
      setState(() => _error = err.message);
    }
  }

  void _openFile(_Attachment f) {
    final full = widget.state.resolvePath(f.path);
    if (f.type == AttachmentType.pdf) {
      widget.state.openPdf(full, title: fileName(f.path));
    } else {
      widget.state.files.open(full);
    }
  }

  /// What opening the saved entry costs, from the export built once per
  /// change (not per keystroke).
  int? _tokens(AiEntry e) => switch (widget.state.aiEntryFile(e.id)) {
    final file? => estimateTokens(file),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final ai = state.ai;
    final e = widget.entry;
    final hookLength = _hook.text.trim().length;
    final advice = AiVault.hookAdvice(_hook.text);
    final tokens = e == null ? null : _tokens(e);
    final canSplit =
        e != null && AiVault.sectionsOf(e.body).sections.length >= 2;

    // The index card: everything Claude reads before opening the entry,
    // with the resulting index line attached under "when to use".
    // The index card: what Claude reads before opening the entry, as one
    // grouped block (title, when to use, the resulting index line).
    final focused = _titleFocus.hasFocus || _hookFocus.hasFocus;
    const plain = InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(vertical: 13),
    );
    Widget row(
      String label,
      Widget field, {
      Widget? trailing,
      Widget? footer,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: SizedBox(
              width: 92,
              child: Text(label, maxLines: 1, style: TextStyles.meta),
            ),
          ),
          Expanded(
            child: footer == null
                ? field
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [field, footer],
                  ),
          ),
          if (trailing != null)
            Padding(padding: const EdgeInsets.only(top: 15), child: trailing),
        ],
      ),
    );

    final pills = Wrap(
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 6,
      children: [
        _AiFolderMenu(
          ai: ai,
          folder: e?.folder ?? _newFolder,
          onPick: (f) => e == null
              ? setState(() => _newFolder = f)
              : ai.moveToFolder(e.id, f),
        ),
        _KindMenu(kind: _kind, onPick: _setKind),
      ],
    );
    final tags = _TagChips(
      ai: ai,
      tags: _tags,
      input: _tagInput,
      onAdd: _addTags,
      onRemove: (t) => _edited(() => _tags.remove(t)),
      onFilter: state.filterAiTag,
    );

    final card = Column(
      key: const Key('ai-index-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'What Claude reads first',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.groupLabel,
        ),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: motion(context, 120),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Palette.surface,
            borderRadius: BorderRadius.circular(Radii.large),
            border: Border.all(
              color: focused
                  ? Palette.accent.withValues(alpha: 0.7)
                  : Palette.line,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row(
                'Title',
                TextField(
                  key: const Key('ai-title'),
                  controller: _title,
                  focusNode: _titleFocus,
                  autofocus: _isNew,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.large,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: plain.copyWith(hintText: 'Short and specific'),
                ),
              ),
              Divider(height: 1, color: Palette.line),
              row(
                'When to use',
                TextField(
                  key: const Key('ai-hook'),
                  controller: _hook,
                  focusNode: _hookFocus,
                  maxLength: AiVault.hookMax,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.large,
                  ),
                  decoration: plain.copyWith(
                    hintText:
                        'The situation to open it for, e.g. "Working on the '
                        'Marksource Flutter app"',
                  ),
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                ),
                footer: _IndexLine(
                  title: _title.text.trim(),
                  hook: _hook.text.trim(),
                  tags: _tags,
                  attachments: [
                    for (final f in _files) f.type.label.toLowerCase(),
                  ],
                  advice: advice,
                ),
                trailing: Text(
                  '$hookLength/${AiVault.hookMax}',
                  style: TextStyle(
                    color: hookLength > AiVault.hookMax - 20
                        ? Palette.warning
                        : Palette.faint,
                    fontSize: TextSize.tiny,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Tags, then where the entry goes and what it is, on one line; the
        // pills move under the tags when the pane is narrow.
        LayoutBuilder(
          builder: (context, c) => c.maxWidth < 520
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [tags, const SizedBox(height: 8), pills],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: tags),
                    const SizedBox(width: 8),
                    // A long folder name wraps instead of overflowing.
                    Flexible(child: pills),
                  ],
                ),
        ),
      ],
    );

    final bodyHeader = Row(
      children: [
        Text('Body', style: TextStyles.groupLabel),
        const SizedBox(width: 10),
        // The only part of the form that follows each body keystroke.
        Expanded(
          child: ListenableBuilder(
            listenable: _body,
            builder: (context, _) {
              final text = _body.text.trim();
              final words = text.isEmpty ? 0 : text.split(_space).length;
              final cost = tokens ?? estimateTokens(_body.text);
              // Faint until opening it gets expensive, then the same amber
              // and red as the index budget.
              final long = cost > 1000 || words > AiEntry.wordBudget;
              return Tooltip(
                message: long
                    ? 'Claude reads the whole body each time it opens the '
                          'entry. ${canSplit ? 'Split by headings (below) or move' : 'Split it at "## " headings or move'} '
                          'detail into an attachment summary.'
                    : 'Opened only when the index line fits the question.',
                child: Text(
                  '$words words, about $cost tokens when opened',
                  key: const Key('ai-words'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: long
                        ? tokenColor(cost < 1001 ? 1001 : cost)
                        : Palette.faint,
                    fontSize: TextSize.meta,
                  ),
                ),
              );
            },
          ),
        ),
        WriterMenu(writer: _writer, prefix: 'ai', files: false, links: false),
      ],
    );

    final form = ListView(
      key: const Key('ai-form'),
      padding: const EdgeInsets.fromLTRB(24, 16, 20, 24),
      children: [
        Row(
          children: [
            if (e != null) ...[
              Icon(aiKindIcon(e.kind), size: 18, color: aiEntryColor(ai, e)),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                _isNew ? 'New entry' : e!.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.pageTitle,
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => state.openAiEntry(null),
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
        if (e != null)
          Text(
            [
              'Checked ${shortDate(e.checked)}',
              if (e.isStale(DateTime.now())) 'stale, check it is still true',
              if (e.fromAssistant) 'suggested by Claude',
            ].join(', '),
            style: TextStyles.meta,
          ),
        const SizedBox(height: 14),
        card,
        const SizedBox(height: 20),
        bodyHeader,
        const SizedBox(height: 6),
        // Grows with its text; the form scrolls as one page.
        MarkdownWriter(
          key: _writer,
          state: state,
          controller: _body,
          sourceKey: const Key('ai-body'),
          quiet: true,
          files: false,
          links: false,
          tags: false,
          hint:
              'What Claude should know. Short is cheaper: one idea per '
              'entry. Type / for headings, lists, tables and math.',
          onError: (m) => setState(() => _error = m),
          onSourceChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: Text('Attachments', style: TextStyles.groupLabel)),
            TextButton.icon(
              key: const Key('ai-attach'),
              onPressed: _attach,
              icon: const Icon(Icons.attach_file, size: 16),
              label: const Text(
                'Image, PDF or video',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (_files.isEmpty)
          Text(
            'None. Each attachment needs a short summary: Claude reads it '
            'first and opens the file only when that is not enough.',
            style: TextStyles.meta,
          ),
        for (final f in _files)
          _AttachmentEditor(
            key: ObjectKey(f),
            file: f,
            onOpen: () => _openFile(f),
            onRemove: () {
              _edited(() => _files.remove(f));
              f.dispose();
            },
            onChanged: () => state.draftEdited(),
          ),
        const SizedBox(height: 20),
        _RelatedSection(state: state, entry: e),
      ],
    );

    final bar = Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 12),
      decoration: BoxDecoration(
        color: Palette.paper,
        border: Border(top: BorderSide(color: Palette.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null || _saved != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error ?? _saved!,
                key: Key(_error != null ? 'ai-error' : 'ai-saved'),
                style: _error != null
                    ? TextStyle(color: Palette.danger, fontSize: TextSize.ui)
                    : TextStyles.body,
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                key: const Key('ai-save'),
                onPressed: _save,
                child: Text(_isNew ? 'Add to AI slipbox' : 'Save'),
              ),
              Text(Hotkeys.label(HotkeyAction.save), style: TextStyles.meta),
              if (e != null) ...[
                TextButton(
                  key: const Key('ai-checked'),
                  onPressed: () => ai.markChecked(e.id),
                  child: const Text('Still true'),
                ),
                if (canSplit)
                  TextButton.icon(
                    key: const Key('ai-split'),
                    onPressed: _split,
                    icon: const Icon(Icons.call_split, size: 16),
                    label: const Text('Split by headings'),
                  ),
                TextButton(
                  key: const Key('ai-delete'),
                  onPressed: _delete,
                  style: TextButton.styleFrom(foregroundColor: Palette.muted),
                  child: const Text('Delete'),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return CallbackShortcuts(
      bindings: {for (final k in Hotkeys.of(HotkeyAction.save)) k: _save},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: form),
          bar,
        ],
      ),
    );
  }
}

/// Tags as chips, like keywords on notes: the dot sets the tag's colour,
/// the name filters the list by it, x removes it from this entry.
class _TagChips extends StatelessWidget {
  const _TagChips({
    required this.ai,
    required this.tags,
    required this.input,
    required this.onAdd,
    required this.onRemove,
    required this.onFilter,
  });

  final AiVault ai;
  final List<String> tags;
  final TextEditingController input;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final ValueChanged<String> onFilter;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(Radii.medium);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final t in tags)
          Container(
            height: 30,
            decoration: BoxDecoration(
              color: Palette.surface,
              borderRadius: shape,
              border: Border.all(
                color:
                    aiTagColor(ai, t)?.withValues(alpha: 0.55) ?? Palette.line,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: shape,
              clipBehavior: Clip.antiAlias,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ColorMenu(
                    current: ai.tagColor(t),
                    onPick: (c) => ai.setTagColor(t, c),
                    trigger: (toggle) => Tooltip(
                      message: 'Colour for #$t',
                      child: InkWell(
                        key: Key('ai-tag-dot-$t'),
                        onTap: toggle,
                        child: SizedBox(
                          width: 26,
                          height: 30,
                          child: Center(
                            child: ColorDot(color: aiTagColor(ai, t)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: 'Show entries tagged #$t',
                    child: InkWell(
                      key: Key('ai-tag-$t'),
                      onTap: () => onFilter(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        child: Text(
                          t,
                          maxLines: 1,
                          style: TextStyle(
                            color: aiTagColor(ai, t) ?? Palette.muted,
                            fontSize: TextSize.meta,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: 'Remove',
                    child: InkWell(
                      key: Key('ai-tag-remove-$t'),
                      onTap: () => onRemove(t),
                      child: SizedBox(
                        width: 26,
                        height: 30,
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: Palette.faint,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SizedBox(
          width: 200,
          child: TextField(
            key: const Key('ai-tags'),
            controller: input,
            onSubmitted: onAdd,
            style: const TextStyle(fontSize: TextSize.ui),
            decoration: InputDecoration(
              hintText: 'Add tag',
              prefixIcon: Icon(Icons.tag, size: 16, color: Palette.faint),
              prefixIconConstraints: BoxConstraints(minWidth: 32),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            ),
          ),
        ),
      ],
    );
  }
}

class _AttachmentEditor extends StatelessWidget {
  const _AttachmentEditor({
    super.key,
    required this.file,
    required this.onOpen,
    required this.onRemove,
    required this.onChanged,
  });

  final _Attachment file;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final icon = switch (file.type) {
      AttachmentType.image => Icons.image_outlined,
      AttachmentType.pdf => Icons.picture_as_pdf_outlined,
      AttachmentType.video => Icons.movie_outlined,
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 12),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Palette.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  fileName(file.path),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
                ),
              ),
              IconButton(
                tooltip: 'Open',
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new, size: 16),
              ),
              IconButton(
                tooltip: 'Remove from this entry',
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
          TextField(
            key: Key('ai-summary-${fileName(file.path)}'),
            controller: file.summary,
            minLines: 2,
            maxLines: 6,
            onChanged: (_) => onChanged(),
            style: const TextStyle(fontSize: TextSize.ui),
            decoration: InputDecoration(
              labelText: file.type == AttachmentType.video
                  ? 'Summary or transcript (Claude cannot watch video)'
                  : 'Summary: what it shows or says',
              isDense: true,
            ),
          ),
          if (file.type == AttachmentType.pdf) ...[
            const SizedBox(height: 8),
            TextField(
              key: Key('ai-pages-${fileName(file.path)}'),
              controller: file.pages,
              onChanged: (_) => onChanged(),
              style: const TextStyle(fontSize: TextSize.ui),
              decoration: const InputDecoration(
                labelText: 'Pages worth opening (optional, e.g. 4-9, 12)',
                isDense: true,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The AI vault's right pane with nothing open: what the vault is for.
class AiEmptyPane extends StatelessWidget {
  const AiEmptyPane({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AiBadge(size: 40),
            const SizedBox(height: 14),
            Text('Knowledge kept for Claude', style: TextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(
              'Claude reads one small index, then opens only the entries that '
              'fit the question. Keep entries short, give each a clear "when '
              'to use" line, and summarise attachments so the files are '
              'opened only when needed.',
              style: TextStyles.body,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('ai-new-empty'),
                  onPressed: () => state.openAiEntry(''),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New entry'),
                ),
                OutlinedButton.icon(
                  key: const Key('ai-graph-empty'),
                  onPressed: state.toggleAiGraph,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Palette.text,
                    side: BorderSide(color: Palette.line),
                  ),
                  icon: const Icon(Icons.hub_outlined, size: 18),
                  label: const Text('Graph'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Connect Claude Code in Settings > AI slipbox, then ask '
              '/$skillName followed by your question.',
              style: TextStyles.meta,
            ),
          ],
        ),
      ),
    ),
  );
}

/// The line Claude sees in INDEX.md, as a quiet footer under "when to
/// use". When the hook will not help Claude decide, one amber line says
/// why (shown only then).
class _IndexLine extends StatelessWidget {
  const _IndexLine({
    required this.title,
    required this.hook,
    required this.tags,
    required this.attachments,
    required this.advice,
  });

  final String title;
  final String hook;
  final List<String> tags;
  final List<String> attachments;
  final String? advice;

  @override
  Widget build(BuildContext context) {
    final extras = [
      if (tags.isNotEmpty) tags.join(', '),
      if (attachments.isNotEmpty) attachments.join(' + '),
    ];
    final line =
        '${title.isEmpty ? '(title)' : title}: ${hook.isEmpty ? '(when to use)' : hook}'
        '${extras.isEmpty ? '' : ' (${extras.join('; ')})'}';
    final tip = advice;
    return Padding(
      key: const Key('ai-index-preview'),
      padding: const EdgeInsets.only(bottom: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: 'The line Claude sees in INDEX.md',
            child: Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: TextStyles.mono,
                fontFamilyFallback: TextStyles.monoFallback,
                fontSize: TextSize.tiny,
                height: 1.4,
                color: Palette.faint,
              ),
            ),
          ),
          if (tip != null) ...[
            const SizedBox(height: 4),
            Text(
              tip,
              key: const Key('ai-hook-advice'),
              style: TextStyle(color: Palette.warning, fontSize: TextSize.meta),
            ),
          ],
        ],
      ),
    );
  }
}

class _KindMenu extends StatelessWidget {
  const _KindMenu({required this.kind, required this.onPick});

  final AiKind kind;
  final ValueChanged<AiKind> onPick;

  @override
  Widget build(BuildContext context) {
    Color c(AiKind k) => Color(0xFF000000 | aiKindColors[k]!);
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => Tooltip(
        message: kind.help,
        child: TextButton.icon(
          key: const Key('ai-kind'),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          style: TextButton.styleFrom(
            foregroundColor: Palette.text,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
            shape: StadiumBorder(side: BorderSide(color: Palette.line)),
          ),
          icon: Icon(aiKindIcon(kind), size: 15, color: c(kind)),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(kind.label, style: const TextStyle(fontSize: TextSize.meta)),
              Icon(Icons.arrow_drop_down, size: 18, color: Palette.muted),
            ],
          ),
        ),
      ),
      menuChildren: [
        for (final k in AiKind.values)
          MenuItemButton(
            key: Key('ai-kind-${k.slug}'),
            onPressed: () => onPick(k),
            leadingIcon: Icon(aiKindIcon(k), size: 16, color: c(k)),
            trailingIcon: k == kind
                ? Icon(Icons.check, size: 16, color: Palette.text)
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k.label),
                Text(k.help, style: TextStyles.meta),
              ],
            ),
          ),
      ],
    );
  }
}

/// The entry's folder as a small pill, like the kind pill: no folder, any
/// folder (indented by depth), or a new one.
class _AiFolderMenu extends StatelessWidget {
  const _AiFolderMenu({
    required this.ai,
    required this.folder,
    required this.onPick,
  });

  final AiVault ai;
  final String? folder;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final outer = context;
    MenuItemButton item(String? f) => MenuItemButton(
      key: Key('ai-move-${f ?? 'none'}'),
      onPressed: () => onPick(f),
      leadingIcon: Padding(
        padding: EdgeInsets.only(
          left: f == null ? 0 : 14.0 * (f.split('/').length - 1),
        ),
        child: Icon(
          f == null ? Icons.folder_off_outlined : Icons.folder_outlined,
          size: 16,
        ),
      ),
      trailingIcon: f == folder
          ? Icon(Icons.check, size: 16, color: Palette.text)
          : null,
      child: Text(f == null ? 'No folder' : f.split('/').last),
    );
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => Tooltip(
        message: folder == null
            ? 'Put it in a folder: INDEX.md groups entries by folder'
            : 'In $folder',
        child: TextButton.icon(
          key: const Key('ai-folder'),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          style: TextButton.styleFrom(
            foregroundColor: Palette.text,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
            shape: StadiumBorder(side: BorderSide(color: Palette.line)),
          ),
          icon: Icon(
            folder == null ? Icons.folder_off_outlined : Icons.folder_outlined,
            size: 15,
            color: Palette.muted,
          ),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  folder == null ? 'No folder' : folder!.split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: TextSize.meta),
                ),
              ),
              Icon(Icons.arrow_drop_down, size: 18, color: Palette.muted),
            ],
          ),
        ),
      ),
      menuChildren: [
        item(null),
        for (final f in ai.folders) item(f),
        const Divider(height: 8),
        MenuItemButton(
          key: const Key('ai-move-new'),
          leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 16),
          onPressed: () => askFolderName(
            outer,
            title: 'New folder',
            action: 'Create and move',
            apply: (name) {
              try {
                onPick(ai.createFolder(name));
              } on AiVaultError catch (e) {
                throw VaultRuleError(e.message);
              }
            },
          ),
          child: const Text('New folder...'),
        ),
      ],
    );
  }
}

/// Related entries ("see also", with an optional reason) and the entries
/// that link here. Links apply straight away, like tags on notes.
class _RelatedSection extends StatelessWidget {
  const _RelatedSection({required this.state, required this.entry});

  final AppState state;
  final AiEntry? entry;

  @override
  Widget build(BuildContext context) {
    final ai = state.ai;
    final e = entry;
    final header = Row(
      children: [
        Expanded(child: Text('Related entries', style: TextStyles.groupLabel)),
        if (e != null)
          TextButton.icon(
            key: const Key('ai-link-add'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _LinkDialog(ai: ai, from: e),
            ),
            icon: const Icon(Icons.add_link, size: 16),
            label: const Text('Link an entry'),
          ),
      ],
    );
    if (e == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Text('Save the entry first, then link it.', style: TextStyles.meta),
        ],
      );
    }
    final links = [
      for (final l in e.links)
        if (ai.byId(l.to) case final t?) (t, l.reason),
    ];
    final back = ai.backlinks(e.id);
    // Forward rows and backlink rows get different keys: two entries that
    // link to each other appear in both lists.
    Widget row(
      AiEntry t,
      String reason, {
      String prefix = 'ai-related',
      VoidCallback? onRemove,
    }) => InkWell(
      key: Key('$prefix-${t.id}'),
      borderRadius: BorderRadius.circular(Radii.medium),
      hoverColor: Palette.hover,
      onTap: () => state.openAiEntry(t.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 0, 6),
        child: Row(
          children: [
            Icon(aiKindIcon(t.kind), size: 15, color: aiEntryColor(ai, t)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Palette.text,
                      fontSize: TextSize.ui,
                    ),
                  ),
                  if (reason.isNotEmpty)
                    Text(
                      reason,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.meta,
                    ),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                tooltip: 'Remove link',
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 15),
              ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (links.isEmpty)
          Text(
            'None. Link entries that belong together, like a key feature and '
            'the method it implements; Claude can follow the link when it '
            'helps.',
            style: TextStyles.meta,
          ),
        for (final (t, reason) in links)
          row(t, reason, onRemove: () => ai.unlink(e.id, t.id)),
        if (back.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Linked from (${back.length})', style: TextStyles.groupLabel),
          const SizedBox(height: 2),
          for (final (t, reason) in back) row(t, reason, prefix: 'ai-backlink'),
        ],
      ],
    );
  }
}

/// Picks an entry to link to, with an optional one-line reason.
class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.ai, required this.from});

  final AiVault ai;
  final AiEntry from;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _search = TextEditingController();
  final _reason = TextEditingController();
  String? _picked;

  @override
  void dispose() {
    _search.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ai = widget.ai;
    final linked = {for (final l in widget.from.links) l.to};
    final candidates = ai
        .search(_search.text)
        .where((x) => x.id != widget.from.id && !linked.contains(x.id))
        .take(8)
        .toList();
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text(
        'Link "${widget.from.title}" to...',
        style: TextStyles.pageTitle,
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('ai-link-search'),
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Find an entry',
                prefixIcon: Icon(Icons.search, size: 18, color: Palette.faint),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            if (candidates.isEmpty)
              Padding(
                padding: EdgeInsets.all(8),
                child: Text('No other entries match.', style: TextStyles.body),
              ),
            for (final c in candidates)
              Material(
                color: _picked == c.id ? Palette.selected : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.medium),
                child: InkWell(
                  key: Key('ai-link-pick-${c.id}'),
                  borderRadius: BorderRadius.circular(Radii.medium),
                  onTap: () => setState(() => _picked = c.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          aiKindIcon(c.kind),
                          size: 15,
                          color: aiEntryColor(ai, c),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Palette.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('ai-link-reason'),
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'Why they belong together (optional)',
                hintText: 'e.g. The method this feature implements',
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('ai-link-ok'),
          onPressed: _picked == null
              ? null
              : () {
                  ai.link(widget.from.id, _picked!, _reason.text);
                  Navigator.pop(context);
                },
          child: const Text('Link'),
        ),
      ],
    );
  }
}

import 'package:marksource/app_state.dart';
import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/editor/markdown_writer.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/notes/link_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Turns a fleeting or literature note into a NEW permanent note. The
/// original sits beside a blank rewrite (rewriting is the point, so nothing
/// is copied across), and Save stays disabled until there is at least one
/// link with a reason. This friction is deliberate; see CLAUDE.md.
/// The rewrite is written like a note in the editor: borderless Live text,
/// `/` and the selection bubble for inserts, "..." for the mouse and the
/// Source switch; `#word` becomes a keyword of the new note.
class PromoteView extends StatefulWidget {
  const PromoteView({super.key, required this.state, required this.source});

  final AppState state;
  final Note source;

  @override
  State<PromoteView> createState() => _PromoteViewState();
}

class _PromoteViewState extends State<PromoteView> {
  static const _sideBySideMin = 760.0;

  final _title = TextEditingController();
  late final _body = MarkdownSourceController();
  final _writer = GlobalKey<MarkdownWriterState>();

  /// The page is scrolled: a faint line then parts it from the header.
  bool _scrolled = false;
  final _links = <LinkDraft>[];
  String? _error;

  /// What the original already connects to, offered up front: its links
  /// (with their reasons, to edit) and the notes its text links to inline
  /// (draft links from Capture, reason still to give). Removing any of them
  /// is allowed.
  /// The Claude draft being reviewed, if it is for this note.
  late final PendingDraft? _draft = switch (widget.state.reviewing) {
    final d? when d.draft.sourceId == widget.source.id => d,
    _ => null,
  };

  late final Map<String, String> _suggested = () {
    final vault = widget.state.vault;
    final out = <String, String>{};
    for (final MapEntry(key: id, value: reason)
        in _draft?.draft.links.entries ?? <MapEntry<String, String>>[]) {
      if (vault.byId(id) != null) out[id] = reason;
    }
    for (final l in vault.outgoing(widget.source.id)) {
      if (l.reason != Vault.reasonDerivedFrom &&
          l.reason != Vault.reasonCites) {
        out.putIfAbsent(l.toId, () => l.reason);
      }
    }
    for (final id in noteLinkIds(widget.source.body)) {
      if (vault.byId(id) != null) out.putIfAbsent(id, () => '');
    }
    out.remove(widget.source.id);
    return out;
  }();

  @override
  void initState() {
    super.initState();
    if (_draft case final d?) {
      _title.text = d.draft.title;
      _body.text = d.draft.body;
    }
    for (final e in _suggested.entries) {
      _links.add(LinkDraft(e.key)..reason.text = e.value);
    }
    widget.state.registerDraft(this, _isDirty);
    _title.addListener(widget.state.draftEdited);
    _body.addListener(widget.state.draftEdited);
    _body.addListener(_onBody);
  }

  // Save's state follows the text.
  void _onBody() => setState(() {});

  bool _isDirty() =>
      _title.text.trim() != (_draft?.draft.title ?? '').trim() ||
      _body.text.trim() != (_draft?.draft.body ?? '').trim() ||
      _links.length != _suggested.length ||
      _links.any((d) => _suggested[d.targetId] != d.reason.text);

  @override
  void dispose() {
    _title.removeListener(widget.state.draftEdited);
    _body.removeListener(widget.state.draftEdited);
    _body.removeListener(_onBody);
    widget.state.unregisterDraft(this);
    _title.dispose();
    _body.dispose();
    for (final d in _links) {
      d.dispose();
    }
    super.dispose();
  }

  String? get _problem {
    if (_body.text.trim().isEmpty) return 'Write the idea in your own words.';
    return linksProblem(_links, required: _linksRequired);
  }

  /// False only for the vault's first permanent note: nothing to link to.
  bool get _linksRequired =>
      widget.state.vault.hasLinkTargets(excluding: widget.source.id);

  void _save() {
    if (_problem != null) return;
    final body = _body.text.trim();
    try {
      final note = widget.state.promote(
        widget.source.id,
        title: _title.text.trim(),
        body: body,
        linksTo: linksAsMap(_links),
      );
      final tags = inlineTags(body);
      if (tags.isNotEmpty) widget.state.vault.addKeywords(note.id, tags);
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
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

    final original = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Original', style: TextStyles.groupLabel),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Palette.surface,
            borderRadius: BorderRadius.circular(Radii.medium),
          ),
          child: MarkdownView(
            widget.source.body,
            resolvePath: widget.state.resolvePath,
            onOpen: widget.state.openLink,
          ),
        ),
      ],
    );

    final rewrite = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 22,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _draft == null
                      ? 'Your rewrite'
                      : "Claude's draft: make it yours, then save",
                  key: const Key('promote-rewrite-label'),
                  style: TextStyles.groupLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Keeps the label row as short as the Original's.
              SizedBox(
                width: 40,
                child: OverflowBox(
                  maxHeight: 40,
                  child: WriterMenu(writer: _writer, prefix: 'promote'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('promote-title'),
          controller: _title,
          style: TextStyles.noteTitle.copyWith(fontSize: 21),
          decoration: noBorder.copyWith(hintText: 'The idea, as a title'),
        ),
        const SizedBox(height: 10),
        MarkdownWriter(
          key: _writer,
          state: widget.state,
          controller: _body,
          sourceKey: const Key('promote-body'),
          quiet: true,
          autofocus: true,
          linkFrom: widget.source,
          onSourceChanged: (_) => setState(() {}),
          onError: (m) => setState(() => _error = m),
          hint:
              'Full sentences, one idea. It must make sense on its own. '
              'Type / to insert.',
          sourceHint:
              'Full sentences, one idea. It must make sense on its own.',
        ),
      ],
    );

    final problem = _problem;

    final page = ListView(
      padding: const EdgeInsets.fromLTRB(40, 12, 24, 32),
      children: [
        Text('Promote to a permanent note', style: TextStyles.pageTitle),
        const SizedBox(height: 4),
        Text(
          'This creates a new note. The original stays as it is.',
          style: TextStyles.body,
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, c) => c.maxWidth >= _sideBySideMin
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: original),
                    const SizedBox(width: 20),
                    Expanded(child: rewrite),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [original, const SizedBox(height: 18), rewrite],
                ),
        ),
        const SizedBox(height: 26),
        Text('Links', style: TextStyles.groupLabel),
        const SizedBox(height: 2),
        // One line; the original's links (if any) are already listed below
        // with their reasons, which says the rest.
        Text(
          _linksRequired
              ? 'Connect to existing notes and explain why.'
              : 'Your first permanent note: nothing to link to yet, so it '
                    'can be saved without links.',
          key: Key(
            _suggested.isNotEmpty
                ? 'promote-links-suggested'
                : 'promote-links-hint',
          ),
          style: TextStyles.body,
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: LinkPicker(
            state: widget.state,
            drafts: _links,
            exclude: {widget.source.id},
            idleLimit: 3,
            onChanged: () {
              setState(() {});
              widget.state.draftEdited();
            },
          ),
        ),
        const SizedBox(height: 22),
        if (_error != null || problem != null) ...[
          Text(
            _error ?? problem!,
            key: const Key('promote-problem'),
            style: _error != null
                ? TextStyle(color: Palette.danger, fontSize: TextSize.ui)
                : TextStyles.body,
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(
              key: const Key('promote-save'),
              onPressed: problem == null ? _save : null,
              child: const Text('Save permanent note'),
            ),
            TextButton(
              onPressed: widget.state.cancelPromote,
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );

    // A faint line under the header once the page scrolls, so text does not
    // run straight into it.
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) {
        final scrolled = n.metrics.pixels > 0;
        if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
        return false;
      },
      child: DecoratedBox(
        key: const Key('promote-scroll'),
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: _scrolled ? Palette.line : Colors.transparent,
            ),
          ),
        ),
        child: page,
      ),
    );
  }
}

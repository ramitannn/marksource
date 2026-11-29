import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/note_links.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/note/link_picker.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/note/markdown_writer.dart';
import 'package:zettel_app/ui/theme.dart';

/// Turns a fleeting or literature note into a NEW permanent note. The
/// original sits beside a blank rewrite (rewriting is the point, so nothing
/// is copied across), and Save stays disabled until there is at least one
/// link with a reason. This friction is deliberate; see CLAUDE.md.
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
  final _body = TextEditingController();
  final _links = <LinkDraft>[];
  String? _error;

  /// What the original already connects to, offered up front: its links
  /// (with their reasons, to edit) and the notes its text links to inline
  /// (draft links from Capture, reason still to give). Removing any of them
  /// is allowed.
  late final Map<String, String> _suggested = () {
    final vault = widget.state.vault;
    final out = <String, String>{};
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
      _title.text.trim().isNotEmpty ||
      _body.text.trim().isNotEmpty ||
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
    try {
      widget.state.promote(
        widget.source.id,
        title: _title.text.trim(),
        body: _body.text.trim(),
        linksTo: linksAsMap(_links),
      );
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
            borderRadius: BorderRadius.circular(8),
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
        Text('Your rewrite', style: TextStyles.groupLabel),
        const SizedBox(height: 8),
        TextField(
          key: const Key('promote-title'),
          controller: _title,
          style: TextStyles.noteTitle.copyWith(fontSize: 21),
          decoration: noBorder.copyWith(hintText: 'The idea, as a title'),
        ),
        const SizedBox(height: 10),
        MarkdownWriter(
          state: widget.state,
          controller: _body,
          sourceKey: const Key('promote-body'),
          height: 300,
          autofocus: true,
          hint: 'Full sentences, one idea. It must make sense on its own.',
          sourceHint:
              'Full sentences, one idea. It must make sense on its own.',
        ),
      ],
    );

    final problem = _problem;

    return ListView(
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
        Text(
          _linksRequired
              ? 'Connect it to what is already in your vault, and say why.'
              : 'This is your first permanent note, so there is nothing to '
                    'link to yet. It can be saved without links; every note '
                    'after it must link to at least one.',
          key: const Key('promote-links-hint'),
          style: TextStyles.body,
        ),
        if (_suggested.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            "The original's links are below: check each reason, give the "
            'missing ones, or remove a link.',
            key: const Key('promote-links-suggested'),
            style: TextStyles.body,
          ),
        ],
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: LinkPicker(
            state: widget.state,
            drafts: _links,
            exclude: {widget.source.id},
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
                ? TextStyle(color: Palette.danger, fontSize: 13)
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
  }
}

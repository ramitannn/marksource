import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/note_links.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/note/link_picker.dart';
import 'package:zettel_app/ui/note/markdown.dart';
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

  /// Notes the original links to in its text. Offered as links up front,
  /// each still needing a reason; removing one is allowed.
  late final List<String> _suggested = [
    for (final id in noteLinkIds(widget.source.body))
      if (widget.state.vault.byId(id) case final n?
          when n.type != NoteType.fleeting && n.id != widget.source.id)
        id,
  ];

  @override
  void initState() {
    super.initState();
    _links.addAll(_suggested.map(LinkDraft.new));
    widget.state.registerDraft(this, _isDirty);
    _title.addListener(widget.state.draftEdited);
    _body.addListener(widget.state.draftEdited);
  }

  bool _isDirty() =>
      _title.text.trim().isNotEmpty ||
      _body.text.trim().isNotEmpty ||
      _links.any((d) => d.reason.text.trim().isNotEmpty) ||
      !_sameIds(_links.map((d) => d.targetId), _suggested);

  static bool _sameIds(Iterable<String> a, List<String> b) {
    final x = a.toList();
    if (x.length != b.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _title.removeListener(widget.state.draftEdited);
    _body.removeListener(widget.state.draftEdited);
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
        TextField(
          key: const Key('promote-body'),
          controller: _body,
          autofocus: true,
          minLines: 7,
          maxLines: 20,
          style: TextStyles.reading,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText:
                'Full sentences, one idea. It must make sense on its own.',
            contentPadding: EdgeInsets.all(16),
          ),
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
            'The links in the original are below: give each a reason, or '
            'remove it.',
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

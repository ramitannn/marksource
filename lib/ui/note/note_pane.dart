import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/graph/graph.dart';
import 'package:marksource/ui/look/colors.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:marksource/ui/note/keyword_editor.dart';
import 'package:marksource/ui/note/note_dialogs.dart';
import 'package:marksource/ui/note/note_editor.dart';
import 'package:marksource/ui/note/promote_view.dart';
import 'package:marksource/ui/pages/add_source_dialog.dart';
import 'package:marksource/ui/widgets/folder_dialogs.dart';
import 'package:material_ui/material_ui.dart';

class NotePane extends StatelessWidget {
  const NotePane({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    // "Derived from" is bookkeeping for the inbox, not a connection worth
    // reading, so it is left out of both lists.
    bool shown(Link l) => l.reason != Vault.reasonDerivedFrom;
    final outgoing = vault.outgoing(note.id).where(shown).toList();
    final incoming = vault.links
        .where((l) => l.toId == note.id && shown(l))
        .toList();
    final expanded = state.linksExpanded;
    final c = note.citation;
    final editing = state.editingNoteId == note.id;
    final promoting = state.promotingNoteId == note.id;
    final busy = editing || promoting;
    final smallButton = TextButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: TextSize.meta),
    );

    final meta = Row(
      children: [
        Icon(
          note.type.icon,
          size: 16,
          color: vault.displayColor(note) ?? Palette.accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            [
              '${note.type.noun}, ${longDate(note.created)}',
              if (note.updated != null) 'edited ${shortDate(note.updated!)}',
              if (note.folder != null) 'in ${note.folder}',
            ].join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.body,
          ),
        ),
      ],
    );
    final actions = <Widget>[
      // The main task on a fleeting or literature note: an accent pill.
      if (!busy && AppState.canPromote(note))
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton.icon(
            key: const Key('promote-note'),
            onPressed: () => state.startPromote(note.id),
            style: FilledButton.styleFrom(
              backgroundColor: Palette.accent.withValues(alpha: 0.16),
              foregroundColor: Palette.text,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: TextSize.ui),
              shape: StadiumBorder(
                side: BorderSide(color: Palette.accent.withValues(alpha: 0.6)),
              ),
            ),
            icon: Icon(Icons.upgrade, size: 18, color: Palette.accent),
            label: const Text('Promote', maxLines: 1),
          ),
        ),
      if (!busy && Vault.isEditable(note))
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Tooltip(
            message: 'Edit${Hotkeys.hint(HotkeyAction.editNote)}',
            child: OutlinedButton.icon(
              key: const Key('edit-note'),
              onPressed: state.startEdit,
              style: OutlinedButton.styleFrom(
                foregroundColor: Palette.muted,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: TextSize.ui),
                // Quiet: Promote is the one marked action on a note.
                shape: const StadiumBorder(),
                side: BorderSide.none,
              ),
              icon: Icon(Icons.edit_outlined, size: 16, color: Palette.muted),
              label: const Text('Edit', maxLines: 1),
            ),
          ),
        ),
      if (state.showGraph && !busy) ...[
        SegmentedButton<int>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: TextSize.meta),
            selectedBackgroundColor: Palette.selected,
            selectedForegroundColor: Palette.text,
            foregroundColor: Palette.muted,
            side: BorderSide(color: Palette.line),
          ),
          segments: const [
            ButtonSegment(value: 1, label: Text('1 link')),
            ButtonSegment(value: 2, label: Text('2 links')),
          ],
          selected: {state.graphDepth},
          onSelectionChanged: (s) => state.setGraphDepth(s.first),
        ),
        // While the graph shows, the way back stays in sight.
        IconButton(
          key: const Key('toggle-graph'),
          tooltip: 'Show note',
          icon: Icon(Icons.notes, size: 20, color: Palette.accent),
          onPressed: state.toggleGraph,
        ),
      ],
      _NoteMenu(state: state, note: note, busy: busy),
      IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close, size: 20),
        onPressed: state.closeNote,
      ),
    ];

    // Wide: date and buttons on one row. Narrow (e.g. beside the graph):
    // date on its own line, buttons below, wrapping instead of overflowing.
    final header = LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 620;
        final buttons = Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            narrow ? 20 : 40,
            14,
            narrow ? 8 : 24,
            0,
          ),
          child: narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    meta,
                    const SizedBox(height: 4),
                    Align(alignment: Alignment.centerRight, child: buttons),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: meta),
                    const SizedBox(width: 8),
                    buttons,
                  ],
                ),
        );
      },
    );

    // Narrow pane (beside the graph): smaller margins and title, so long
    // words keep their line.
    final reading = LayoutBuilder(
      builder: (context, box) => ListView(
        padding: box.maxWidth < 620
            ? const EdgeInsets.fromLTRB(20, 0, 12, 48)
            : const EdgeInsets.fromLTRB(40, 0, 24, 48),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              // Settings > Display > Text width: about 70 characters a
              // line (Readable), wider, or the whole pane.
              constraints: BoxConstraints(maxWidth: state.textMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 18),
                  if (note.title.isNotEmpty) ...[
                    Text(
                      note.title,
                      style: box.maxWidth < 620
                          ? TextStyles.noteTitle.copyWith(fontSize: 22)
                          : TextStyles.noteTitle,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (c != null)
                    Text(
                      [
                        c.author,
                        if (c.year != null) '${c.year}',
                        c.sourceType,
                        if (c.locator != null) c.locator!,
                      ].join(', '),
                      style: TextStyles.body.copyWith(fontSize: TextSize.large),
                    ),
                  // Title, keywords, then content.
                  if (c != null) const SizedBox(height: 14),
                  KeywordEditor(state: state, note: note),
                  const SizedBox(height: 14),
                  if (note.type == NoteType.reference) ...[
                    const SizedBox(height: 16),
                    SourcePdf(state: state, note: note),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        key: const Key('write-literature'),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              LiteratureDialog(state: state, reference: note),
                        ),
                        icon: const Icon(Icons.format_quote_outlined, size: 18),
                        label: const Text('Write literature note'),
                      ),
                    ),
                  ],
                  if (note.body.isNotEmpty)
                    MarkdownView(
                      note.body,
                      resolvePath: state.resolvePath,
                      onOpen: state.openLink,
                    ),
                  _LinksToggle(
                    outgoing: outgoing.length,
                    incoming: incoming.length,
                    expanded: expanded,
                    onTap: () => state.setLinksExpanded(!expanded),
                    action: TextButton.icon(
                      key: const Key('add-link'),
                      onPressed: () async {
                        final before = vault.outgoing(note.id).length;
                        await showDialog<void>(
                          context: context,
                          builder: (_) =>
                              AddLinksDialog(state: state, note: note),
                        );
                        // Show what was just added.
                        if (vault.outgoing(note.id).length > before) {
                          state.setLinksExpanded(true);
                        }
                      },
                      style: smallButton,
                      icon: const Icon(Icons.add_link, size: 16),
                      label: const Text('Add link'),
                    ),
                  ),
                  if (expanded) ...[
                    _SectionTitle('Links', outgoing.length),
                    if (outgoing.isEmpty)
                      const _Muted(
                        'No links yet. Use "Add link" to connect this note, '
                        'with a reason.',
                      ),
                    for (final l in outgoing)
                      _LinkItem(
                        key: ValueKey('out-${l.toId}-${l.reason}'),
                        state: state,
                        link: l,
                        target: vault.byId(l.toId),
                        incoming: false,
                      ),
                    _SectionTitle('Backlinks', incoming.length),
                    if (incoming.isEmpty)
                      const _Muted('Nothing links here yet.'),
                    for (final l in incoming)
                      _LinkItem(
                        key: ValueKey('in-${l.fromId}-${l.reason}'),
                        state: state,
                        link: l,
                        target: vault.byId(l.fromId),
                        incoming: true,
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          // Settings > Text size scales the note's text, not the header.
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(state.readingScale)),
            child: promoting
                ? PromoteView(
                    key: ValueKey('promote-${note.id}'),
                    state: state,
                    source: note,
                  )
                : editing
                ? NoteEditor(
                    key: ValueKey('edit-${note.id}'),
                    state: state,
                    note: note,
                  )
                : state.showGraph
                ? LocalGraph(
                    state: state,
                    centreId: note.id,
                    depth: state.graphDepth,
                  )
                : reading,
          ),
        ),
      ],
    );
  }
}

/// A link shown reason first: the reason is the valuable part of a link, the
/// target note is its attribution.
class _LinkItem extends StatefulWidget {
  const _LinkItem({
    super.key,
    required this.state,
    required this.link,
    required this.target,
    required this.incoming,
  });

  final AppState state;
  final Link link;
  final Note? target;

  /// A backlink: [target] is the note the link comes from.
  final bool incoming;

  @override
  State<_LinkItem> createState() => _LinkItemState();
}

/// The reason can be edited in place (the pencil on hover): Enter saves,
/// Esc cancels. Links the app makes itself ("cites") show a fixed label.
class _LinkItemState extends State<_LinkItem> {
  bool _hover = false;
  bool _editing = false;
  late final _reason = TextEditingController(text: widget.link.reason);
  final _focus = FocusNode();
  String? _error;

  Link get link => widget.link;
  bool get _internal => Vault.isInternalReason(link.reason);

  @override
  void dispose() {
    _reason.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    _reason.text = link.reason;
    _reason.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _reason.text.length,
    );
    setState(() {
      _editing = true;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _cancel() => setState(() {
    _editing = false;
    _error = null;
  });

  void _save() {
    try {
      widget.state.vault.setLinkReason(link.fromId, link.toId, _reason.text);
      // The row is rebuilt under a new key when the reason changed.
      if (mounted) _cancel();
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  /// What the app's own link says, in words.
  String get _internalLabel => link.reason == Vault.reasonCites
      ? (widget.incoming
            ? 'Literature note on this reference'
            : 'Cites this reference')
      : 'Derived from';

  Widget _reasonView() {
    if (_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            },
            child: TextField(
              key: Key('link-reason-edit-${link.fromId}-${link.toId}'),
              controller: _reason,
              focusNode: _focus,
              style: TextStyles.reason,
              maxLines: null,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Why does this connect?',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Palette.danger,
                  fontSize: TextSize.meta,
                ),
              ),
            ),
          const SizedBox(height: 4),
          Text('Enter saves, Esc cancels', style: TextStyles.meta),
        ],
      );
    }
    if (_internal) {
      return Tooltip(
        message:
            'Made by the app: a literature note always cites its reference '
            'note, so this link keeps its meaning.',
        child: Row(
          children: [
            Icon(Icons.lock_outline, size: 13, color: Palette.faint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _internalLabel,
                key: Key('link-internal-${link.fromId}-${link.toId}'),
                style: TextStyles.body.copyWith(color: Palette.muted),
              ),
            ),
          ],
        ),
      );
    }
    return Text(link.reason, style: TextStyles.reason);
  }

  /// Removes the link (hover); disabled, with the reason, when it must stay.
  Widget _removeButton() {
    final vault = widget.state.vault;
    final why = vault.whyKeepLink(link.fromId, link.toId);
    return Align(
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: _hover ? 1 : 0,
        duration: const Duration(milliseconds: 120),
        child: IconButton(
          key: Key('link-remove-${link.fromId}-${link.toId}'),
          tooltip: why ?? 'Remove link',
          onPressed: why == null
              ? () => vault.unlink(link.fromId, link.toId)
              : null,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.close, size: 16, color: Palette.muted),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    if (t == null) return const SizedBox.shrink();
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.medium),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.medium),
            hoverColor: Palette.hover,
            onTap: _editing ? null : () => widget.state.open(t.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: Palette.accent.withValues(
                          alpha: _internal ? 0.2 : 0.5,
                        ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _reasonView(),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(t.type.icon, size: 14, color: Palette.faint),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  t.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyles.body,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!_internal && !_editing)
                      Align(
                        alignment: Alignment.topCenter,
                        child: AnimatedOpacity(
                          opacity: _hover ? 1 : 0,
                          duration: const Duration(milliseconds: 120),
                          child: IconButton(
                            key: Key('link-edit-${link.fromId}-${link.toId}'),
                            tooltip: 'Edit reason',
                            onPressed: _start,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: Palette.muted,
                            ),
                          ),
                        ),
                      ),
                    if (!_internal && !_editing) _removeButton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One line standing for Links and Backlinks: the counts, a chevron to
/// unfold them, and Add link.
class _LinksToggle extends StatelessWidget {
  const _LinksToggle({
    required this.outgoing,
    required this.incoming,
    required this.expanded,
    required this.onTap,
    this.action,
  });

  final int outgoing;
  final int incoming;
  final bool expanded;
  final VoidCallback onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: Row(
      children: [
        Flexible(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.medium),
            child: InkWell(
              key: const Key('links-toggle'),
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      expanded ? Icons.expand_more : Icons.chevron_right,
                      size: 18,
                      color: Palette.faint,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Links $outgoing  ·  Backlinks $incoming',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.groupLabel.copyWith(
                          fontSize: TextSize.ui,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Beside the counts, not pushed to the far edge.
        if (action != null) ...[const SizedBox(width: 16), action!],
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.count);

  final String text;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Text(
          text,
          style: TextStyles.groupLabel.copyWith(fontSize: TextSize.ui),
        ),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Text('$count', style: TextStyles.meta),
        ],
      ],
    ),
  );
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyles.body);
}

/// Shown where a note would be when none is open: a short column of
/// actions in the style of Obsidian's empty tab, each with its shortcut.
/// Inbox processing comes first when there is something waiting.
class EmptyPane extends StatelessWidget {
  const EmptyPane({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final inbox = state.vault.inbox();
    final actions = <Widget>[
      if (inbox.isNotEmpty)
        _StartAction(
          key: const Key('start-inbox'),
          icon: Icons.inbox_outlined,
          label: 'Process inbox',
          chip: inbox.length == 1 ? '1 waiting' : '${inbox.length} waiting',
          primary: true,
          onPressed: () => state
            ..select(Section.inbox)
            ..open(inbox.first.id),
        ),
      _StartAction(
        key: const Key('start-capture'),
        icon: Icons.bolt,
        label: 'Quick capture',
        chip: Hotkeys.label(HotkeyAction.quickCapture),
        onPressed: state.openQuickCapture,
      ),
      _StartAction(
        key: const Key('start-source'),
        icon: Icons.menu_book_outlined,
        label: 'Add reference note',
        chip: Hotkeys.label(HotkeyAction.addReference),
        onPressed: () => showAddSourceDialog(context, state),
      ),
      _StartAction(
        key: const Key('start-search'),
        icon: Icons.search,
        label: 'Search notes',
        chip: Hotkeys.label(HotkeyAction.search),
        onPressed: () => state.select(Section.search),
      ),
      _StartAction(
        key: const Key('start-graph'),
        icon: Icons.hub_outlined,
        label: 'Open graph',
        chip: Hotkeys.label(HotkeyAction.graph),
        onPressed: () => state.select(Section.graph),
      ),
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        // One width for every pill (the widest one's), labels on the left
        // and chips lined up on the right: a clean block, not a staircase.
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final a in actions)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: a),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pill: icon, label and an optional chip (a shortcut or a count).
/// [primary] (Process inbox) gets a soft accent fill and border so the eye
/// lands on the main task first.
class _StartAction extends StatelessWidget {
  const _StartAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.chip,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final String? chip;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(
      side: BorderSide(
        color: primary ? Palette.accent.withValues(alpha: 0.7) : Palette.line,
      ),
    );
    return Material(
      color: primary
          ? Palette.accent.withValues(alpha: 0.12)
          : Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        hoverColor: Palette.hover,
        customBorder: shape,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 9, chip == null ? 18 : 8, 9),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: primary ? Palette.accent : Palette.muted,
              ),
              const SizedBox(width: 10),
              // Takes the spare width, so chips line up on the right; gives
              // way first in a narrow pane.
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.ui,
                    fontWeight: primary ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (chip != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: primary
                        ? Palette.accent.withValues(alpha: 0.18)
                        : Palette.raised,
                    borderRadius: BorderRadius.circular(Radii.large),
                  ),
                  child: Text(
                    chip!,
                    maxLines: 1,
                    style: TextStyle(
                      color: primary ? Palette.text : Palette.muted,
                      fontSize: TextSize.meta,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The PDF behind a reference note: attach, open in the system viewer,
/// replace or remove. In-app viewing comes later (pdfrx).
class SourcePdf extends StatelessWidget {
  const SourcePdf({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  Widget build(BuildContext context) {
    final path = note.pdfPath;
    final files = state.files;
    final full = path == null ? null : state.resolvePath(path);
    final missing = full != null && !files.exists(full);
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
    );

    if (path == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const Key('attach-pdf'),
          onPressed: () => state.pickAndAttachPdf(note.id),
          icon: const Icon(Icons.attach_file, size: 18),
          label: const Text('Attach PDF'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Palette.text,
            side: BorderSide(color: Palette.line),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      // Narrow note pane (beside the graph): the buttons go on a line of
      // their own under the file name instead of squeezing it.
      child: LayoutBuilder(
        builder: (context, c) {
          final info = <Widget>[
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 20,
              color: missing ? Palette.faint : Palette.accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName(path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    missing ? 'File not found. It was moved or deleted.' : path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: missing
                        ? TextStyle(
                            color: Palette.danger,
                            fontSize: TextSize.meta,
                          )
                        : TextStyles.meta,
                  ),
                ],
              ),
            ),
          ];
          final buttons = <Widget>[
            if (!missing)
              TextButton(
                key: const Key('read-pdf'),
                onPressed: () => state.openPdf(full!, title: note.title),
                child: const Text('Read'),
              ),
            if (!missing && files.canOpenExternally)
              Tooltip(
                message: 'Open in your PDF app',
                child: TextButton(
                  key: const Key('open-pdf'),
                  onPressed: () => files.open(full!),
                  style: buttonStyle,
                  child: const Text('PDF app'),
                ),
              ),
            TextButton(
              onPressed: () => state.pickAndAttachPdf(note.id),
              style: buttonStyle,
              child: Text(missing ? 'Find it' : 'Replace'),
            ),
            TextButton(
              onPressed: () => state.vault.detachPdf(note.id),
              style: buttonStyle,
              child: const Text('Remove'),
            ),
          ];
          if (c.maxWidth < 460) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: info),
                Wrap(children: buttons),
              ],
            );
          }
          return Row(children: [...info, ...buttons]);
        },
      ),
    );
  }
}

/// Moving a note into a folder: "No folder", every folder (indented by
/// depth), or a new one. Shown in the note's "..." menu.
abstract final class FolderMenu {
  /// The menu's entries, for any menu: every folder, then New folder.
  /// [outer] must outlive the menu (the New folder dialog opens from it).
  static List<Widget> items(BuildContext outer, AppState state, Note note) {
    final vault = state.vault;
    Widget item(String? folder) {
      final depth = folder == null ? 0 : folder.split('/').length - 1;
      final current = note.folder == folder;
      return MenuItemButton(
        key: Key('move-to-${folder ?? 'none'}'),
        onPressed: () => vault.moveToFolder(note.id, folder),
        leadingIcon: Padding(
          padding: EdgeInsets.only(left: 14.0 * depth),
          child: Icon(
            folder == null ? Icons.folder_off_outlined : Icons.folder_outlined,
            size: 16,
            color: current ? Palette.accent : Palette.muted,
          ),
        ),
        trailingIcon: current
            ? Icon(Icons.check, size: 16, color: Palette.accent)
            : null,
        child: Text(folder == null ? 'No folder' : folderName(folder)),
      );
    }

    return [
      item(null),
      for (final f in vault.folders) item(f),
      const Divider(height: 8),
      MenuItemButton(
        key: const Key('move-to-new'),
        leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 16),
        onPressed: () => askFolderName(
          outer,
          title: 'New folder',
          action: 'Create and move',
          // createFolder refuses an empty name, so the dialog says so.
          apply: (name) =>
              vault.moveToFolder(note.id, vault.createFolder(name)),
        ),
        child: const Text('New folder...'),
      ),
    ];
  }
}

/// The note's "..." menu: what is used now and then, out of the header.
/// Local graph, Move to folder, Colour and Favourites.
class _NoteMenu extends StatefulWidget {
  const _NoteMenu({
    required this.state,
    required this.note,
    required this.busy,
  });

  final AppState state;
  final Note note;

  /// Editing or promoting: no local graph.
  final bool busy;

  @override
  State<_NoteMenu> createState() => _NoteMenuState();
}

class _NoteMenuState extends State<_NoteMenu> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final note = widget.note;
    final busy = widget.busy;
    final outer = context;
    final vault = state.vault;
    final fav = state.isFavourite(note.id);
    final color = note.color;
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => IconButton(
        key: const Key('note-more'),
        tooltip: 'Graph, folder, colour, favourite',
        icon: const Icon(Icons.more_horiz, size: 20),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
        if (!busy && !state.showGraph)
          MenuItemButton(
            key: const Key('toggle-graph'),
            leadingIcon: const Icon(Icons.hub_outlined, size: 18),
            onPressed: state.toggleGraph,
            child: const Text('Local graph'),
          ),
        SubmenuButton(
          key: const Key('note-folder'),
          leadingIcon: Icon(
            note.folder == null ? Icons.drive_file_move_outline : Icons.folder,
            size: 18,
            color: note.folder == null ? null : Palette.accent,
          ),
          menuChildren: FolderMenu.items(outer, state, note),
          child: const Text('Move to folder'),
        ),
        SubmenuButton(
          key: const Key('note-colour'),
          leadingIcon: Icon(
            color == null ? Icons.palette_outlined : Icons.palette,
            size: 18,
            color: color == null ? null : fromRgb(color),
          ),
          menuChildren: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: ColorSwatches(
                current: color,
                onPick: (c) => vault.setNoteColor(note.id, c),
                dialogContext: outer,
                // Close the whole menu, not just the submenu.
                onClose: _menu.close,
              ),
            ),
          ],
          child: Text(switch (Swatches.nameOf(color)) {
            final name? => 'Colour: $name',
            null => color == null ? 'Colour' : 'Colour: custom',
          }),
        ),
        MenuItemButton(
          key: const Key('note-favourite'),
          leadingIcon: Icon(
            fav ? Icons.star : Icons.star_border,
            size: 18,
            color: fav ? Palette.accent : null,
          ),
          onPressed: () => state.toggleFavourite(note.id),
          child: Text(fav ? 'Remove from favourites' : 'Add to favourites'),
        ),
      ],
    );
  }
}

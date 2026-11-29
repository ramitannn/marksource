import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/pages/add_source_dialog.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/folder_dialogs.dart';
import 'package:zettel_app/ui/note/keyword_editor.dart';
import 'package:zettel_app/ui/note/graph.dart';
import 'package:zettel_app/ui/note/note_dialogs.dart';
import 'package:zettel_app/ui/note/promote_view.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/note/note_editor.dart';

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
    final fav = state.isFavourite(note.id);
    final c = note.citation;
    final editing = state.editingNoteId == note.id;
    final promoting = state.promotingNoteId == note.id;
    final busy = editing || promoting;
    final canLink =
        note.type == NoteType.permanent || note.type == NoteType.literature;
    final smallButton = TextButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: 12.5),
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
      if (!busy && AppState.canPromote(note))
        IconButton(
          key: const Key('promote-note'),
          tooltip: 'Promote to permanent note',
          icon: const Icon(Icons.upgrade, size: 20),
          onPressed: () => state.startPromote(note.id),
        ),
      if (!busy && Vault.isEditable(note))
        IconButton(
          key: const Key('edit-note'),
          tooltip: 'Edit (Ctrl+E)',
          icon: const Icon(Icons.edit_outlined, size: 20),
          onPressed: state.startEdit,
        ),
      if (state.showGraph && !busy) ...[
        SegmentedButton<int>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12),
            selectedBackgroundColor: Palette.selected,
            selectedForegroundColor: Palette.text,
            foregroundColor: Palette.muted,
            side: BorderSide(color: Palette.border),
          ),
          segments: const [
            ButtonSegment(value: 1, label: Text('1 link')),
            ButtonSegment(value: 2, label: Text('2 links')),
          ],
          selected: {state.graphDepth},
          onSelectionChanged: (s) => state.setGraphDepth(s.first),
        ),
        const SizedBox(width: 8),
      ],
      if (!busy)
        IconButton(
          key: const Key('toggle-graph'),
          tooltip: state.showGraph ? 'Show note' : 'Show local graph',
          icon: Icon(
            state.showGraph ? Icons.notes : Icons.hub_outlined,
            size: 20,
            color: state.showGraph ? Palette.accent : Palette.muted,
          ),
          onPressed: state.toggleGraph,
        ),
      FolderMenu(state: state, note: note),
      ColorMenu(
        current: note.color,
        onPick: (c) => vault.setNoteColor(note.id, c),
        trigger: (toggle) => IconButton(
          key: const Key('note-colour'),
          tooltip: switch (Swatches.nameOf(note.color)) {
            final name? => 'Colour: $name',
            null => 'Set colour',
          },
          icon: Icon(
            note.color == null ? Icons.palette_outlined : Icons.palette,
            size: 20,
            color: note.color == null ? Palette.muted : fromRgb(note.color!),
          ),
          onPressed: toggle,
        ),
      ),
      IconButton(
        tooltip: fav ? 'Remove from favourites' : 'Add to favourites',
        icon: Icon(
          fav ? Icons.star : Icons.star_border,
          size: 20,
          color: fav ? Palette.accent : Palette.muted,
        ),
        onPressed: () => state.toggleFavourite(note.id),
      ),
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
              // About 70 characters per line at the reading size.
              constraints: const BoxConstraints(maxWidth: 640),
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
                      style: TextStyles.body.copyWith(fontSize: 14),
                    ),
                  // Title, keywords, then content.
                  if (c != null) const SizedBox(height: 14),
                  KeywordEditor(state: state, note: note),
                  const SizedBox(height: 6),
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
                    action: canLink
                        ? TextButton.icon(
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
                          )
                        : null,
                  ),
                  if (expanded) ...[
                    _SectionTitle('Links', outgoing.length),
                    if (outgoing.isEmpty)
                      // Fleeting notes and sources get links another way; say how.
                      switch (note.type) {
                        NoteType.fleeting => _HintWithAction(
                          text:
                              'Fleeting notes get their links when you promote '
                              'them to a permanent note.',
                          label: 'Promote',
                          icon: Icons.upgrade,
                          buttonKey: const Key('links-hint-promote'),
                          onPressed: busy
                              ? null
                              : () => state.startPromote(note.id),
                        ),
                        NoteType.reference => const _Muted(
                          'Sources get links from the literature notes you write '
                          'about them. Use "Write literature note" above.',
                        ),
                        _ => const _Muted(
                          'No links yet. Use "Add link" to connect this note, '
                          'with a reason.',
                        ),
                      },
                    for (final l in outgoing)
                      _LinkItem(
                        state: state,
                        target: vault.byId(l.toId),
                        reason: l.reason,
                      ),
                    _SectionTitle('Backlinks', incoming.length),
                    if (incoming.isEmpty)
                      const _Muted('Nothing links here yet.'),
                    for (final l in incoming)
                      _LinkItem(
                        state: state,
                        target: vault.byId(l.fromId),
                        reason: l.reason,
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
class _LinkItem extends StatelessWidget {
  const _LinkItem({
    required this.state,
    required this.target,
    required this.reason,
  });

  final AppState state;
  final Note? target;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final t = target;
    if (t == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: Palette.hover,
          onTap: () => state.open(t.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 2,
                    decoration: BoxDecoration(
                      color: Palette.accent.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(reason, style: TextStyles.reason),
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
                ],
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
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: const Key('links-toggle'),
              borderRadius: BorderRadius.circular(6),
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
                        style: TextStyles.groupLabel.copyWith(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (action != null) ...[const Spacer(), action!],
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
        Text(text, style: TextStyles.groupLabel.copyWith(fontSize: 13)),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Text('$count', style: TextStyles.meta),
        ],
      ],
    ),
  );
}

class _HintWithAction extends StatelessWidget {
  const _HintWithAction({
    required this.text,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.buttonKey,
  });

  final String text;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: TextStyles.body),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: buttonKey,
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: Palette.text,
          side: BorderSide(color: Palette.border),
          visualDensity: VisualDensity.compact,
        ),
      ),
    ],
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
          onPressed: () => state
            ..select(Section.inbox)
            ..open(inbox.first.id),
        ),
      _StartAction(
        key: const Key('start-capture'),
        icon: Icons.bolt,
        label: 'Quick capture',
        chip: 'Ctrl + N',
        onPressed: state.openQuickCapture,
      ),
      _StartAction(
        key: const Key('start-source'),
        icon: Icons.menu_book_outlined,
        label: 'Add source',
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => AddSourceDialog(state: state),
        ),
      ),
      _StartAction(
        key: const Key('start-search'),
        icon: Icons.search,
        label: 'Search notes',
        chip: 'Ctrl + K',
        onPressed: () => state.select(Section.search),
      ),
      _StartAction(
        key: const Key('start-graph'),
        icon: Icons.hub_outlined,
        label: 'Open graph',
        chip: 'Ctrl + G',
        onPressed: () => state.select(Section.graph),
      ),
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in actions)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: a),
          ],
        ),
      ),
    );
  }
}

/// A pill: icon, label and an optional chip (a shortcut or a count).
class _StartAction extends StatelessWidget {
  const _StartAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.chip,
  });

  final IconData icon;
  final String label;
  final String? chip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(side: BorderSide(color: Palette.border));
    return Material(
      color: Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        hoverColor: Palette.hover,
        customBorder: shape,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 9, chip == null ? 18 : 8, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Palette.muted),
              const SizedBox(width: 10),
              // Gives way first in a narrow pane.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Palette.text, fontSize: 13.5),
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
                    color: Palette.raised,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    chip!,
                    maxLines: 1,
                    style: TextStyle(color: Palette.muted, fontSize: 12),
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
            side: BorderSide(color: Palette.border),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Palette.border),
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
                        ? TextStyle(color: Palette.danger, fontSize: 12)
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

/// Moves the note into a folder: "No folder", every folder (indented by
/// depth), or a new one.
class FolderMenu extends StatelessWidget {
  const FolderMenu({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    final outer = context;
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

    return MenuAnchor(
      builder: (context, controller, _) => IconButton(
        key: const Key('note-folder'),
        tooltip: note.folder == null
            ? 'Move to a folder'
            : 'In ${note.folder}. Move to another folder',
        icon: Icon(
          note.folder == null ? Icons.drive_file_move_outline : Icons.folder,
          size: 20,
          color: note.folder == null ? Palette.muted : Palette.accent,
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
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
      ],
    );
  }
}

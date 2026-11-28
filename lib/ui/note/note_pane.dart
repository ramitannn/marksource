import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';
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
    final outgoing = vault.outgoing(note.id);
    final incoming = vault.links.where((l) => l.toId == note.id).toList();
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

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(40, 14, 24, 0),
      child: Row(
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
              ].join(', '),
              style: TextStyles.body,
            ),
          ),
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
                side: const BorderSide(color: Palette.border),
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
                color: note.color == null
                    ? Palette.muted
                    : fromRgb(note.color!),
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
        ],
      ),
    );

    final reading = ListView(
      padding: const EdgeInsets.fromLTRB(40, 0, 24, 48),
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
                  Text(note.title, style: TextStyles.noteTitle),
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
                  MarkdownView(note.body, resolvePath: state.resolvePath),
                _SectionTitle(
                  'Links',
                  outgoing.length,
                  action: canLink
                      ? TextButton.icon(
                          key: const Key('add-link'),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) =>
                                AddLinksDialog(state: state, note: note),
                          ),
                          style: smallButton,
                          icon: const Icon(Icons.add_link, size: 16),
                          label: const Text('Add link'),
                        )
                      : null,
                ),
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
                if (incoming.isEmpty) const _Muted('Nothing links here yet.'),
                for (final l in incoming)
                  _LinkItem(
                    state: state,
                    target: vault.byId(l.fromId),
                    reason: l.reason,
                  ),
              ],
            ),
          ),
        ),
      ],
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.count, {this.action});

  final String text;
  final int count;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: action == null ? 36 : 28, bottom: 10),
    child: Row(
      children: [
        Text(text, style: TextStyles.groupLabel.copyWith(fontSize: 13)),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Text('$count', style: TextStyles.meta),
        ],
        if (action != null) ...[const Spacer(), action!],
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
          side: const BorderSide(color: Palette.border),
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

class EmptyPane extends StatelessWidget {
  const EmptyPane({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.sticky_note_2_outlined, size: 32, color: Palette.faint),
        SizedBox(height: 12),
        Text('Select a note to read it here.', style: TextStyles.body),
      ],
    ),
  );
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
            side: const BorderSide(color: Palette.border),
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
      child: Row(
        children: [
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
                Text(fileName(path), overflow: TextOverflow.ellipsis),
                Text(
                  missing ? 'File not found. It was moved or deleted.' : path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: missing
                      ? const TextStyle(color: Color(0xFFE08A7A), fontSize: 12)
                      : TextStyles.meta,
                ),
              ],
            ),
          ),
          if (!missing && files.canOpenExternally)
            TextButton(
              key: const Key('open-pdf'),
              onPressed: () => files.open(full!),
              child: const Text('Open'),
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
        ],
      ),
    );
  }
}

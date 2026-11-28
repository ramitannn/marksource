import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

class ListPage extends StatelessWidget {
  const ListPage({
    super.key,
    required this.state,
    required this.title,
    required this.subtitle,
    required this.notes,
    required this.empty,
    this.onDiscard,
    this.showPromote = false,
    this.action,
  });

  final AppState state;
  final String title;
  final String subtitle;
  final List<Note> notes;
  final String empty;
  final void Function(String id)? onDiscard;

  /// Inbox rows get a Promote button.
  final bool showPromote;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: title,
          count: notes.length,
          subtitle: subtitle,
          action: action,
        ),
        Expanded(
          child: notes.isEmpty
              ? EmptyMessage(empty)
              : NoteList(
                  state: state,
                  notes: notes,
                  onDiscard: onDiscard,
                  showPromote: showPromote,
                ),
        ),
      ],
    );
  }
}

class NoteList extends StatelessWidget {
  const NoteList({
    super.key,
    required this.state,
    required this.notes,
    this.onDiscard,
    this.showPromote = false,
  });

  final AppState state;
  final List<Note> notes;
  final void Function(String id)? onDiscard;
  final bool showPromote;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: notes.length,
      itemBuilder: (context, i) {
        final n = notes[i];
        return _NoteRow(
          note: n,
          color: state.vault.displayColor(n),
          selected: state.openNoteId == n.id,
          onTap: () => state.open(n.id),
          onPromote: showPromote ? () => state.startPromote(n.id) : null,
          onDiscard: onDiscard == null
              ? null
              : () {
                  if (state.openNoteId == n.id) state.closeNote();
                  onDiscard!(n.id);
                },
        );
      },
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.selected,
    required this.onTap,
    this.onDiscard,
    this.onPromote,
    this.color,
  });

  final Note note;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDiscard;
  final VoidCallback? onPromote;

  String get _preview {
    final c = note.citation;
    if (c != null) return c.year == null ? c.author : '${c.author}, ${c.year}';
    return note.title.isNotEmpty ? note.body : '';
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected ? Palette.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: Palette.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    note.type.icon,
                    size: 16,
                    color: color ?? (selected ? Palette.accent : Palette.faint),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Palette.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (preview.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.body,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 6),
                      child: Text(
                        shortDate(note.created),
                        style: TextStyles.meta,
                      ),
                    ),
                    if (note.pdfPath != null)
                      const Padding(
                        padding: EdgeInsets.only(top: 6, right: 6),
                        child: Tooltip(
                          message: 'Has PDF',
                          child: Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 14,
                            color: Palette.faint,
                          ),
                        ),
                      ),
                    if (onPromote != null)
                      IconButton(
                        tooltip: "Promote",
                        onPressed: onPromote,
                        icon: const Icon(Icons.upgrade, size: 16),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                      ),
                    if (onDiscard != null)
                      IconButton(
                        tooltip: 'Discard',
                        onPressed: onDiscard,
                        icon: const Icon(Icons.delete_outline, size: 16),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

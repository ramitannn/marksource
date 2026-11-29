import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/note_menu.dart';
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

/// A list of notes. Click opens; Ctrl+click and Shift+click select (Ctrl+A
/// all, Esc clears); right-click opens the note menu for the selection;
/// Delete asks to delete it.
class NoteList extends StatefulWidget {
  const NoteList({
    super.key,
    required this.state,
    required this.notes,
    this.onDiscard,
    this.showPromote = false,
    this.leading = const [],
  });

  final AppState state;
  final List<Note> notes;
  final void Function(String id)? onDiscard;
  final bool showPromote;

  /// Rows shown before the notes (the Folders page puts subfolders here).
  final List<Widget> leading;

  @override
  State<NoteList> createState() => _NoteListState();
}

class _NoteListState extends State<NoteList> {
  final _focus = FocusNode(debugLabel: 'note list');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  List<String> get _order => [for (final n in widget.notes) n.id];

  void _tap(String id) {
    _focus.requestFocus();
    final keys = HardwareKeyboard.instance;
    widget.state.clickNote(
      id,
      _order,
      toggle: keys.isControlPressed || keys.isMetaPressed,
      range: keys.isShiftPressed,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final state = widget.state;
    final keys = HardwareKeyboard.instance;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.keyA &&
        (keys.isControlPressed || keys.isMetaPressed)) {
      state.selectAll(_order);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && state.selectedIds.isNotEmpty) {
      state.clearSelection();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete) {
      final ids = state.selectedIds.isNotEmpty
          ? state.selectedIds.toList()
          : [?state.openNoteId];
      final shown = _order.toSet();
      final target = ids.where(shown.contains).toList();
      if (target.isEmpty) return KeyEventResult.ignored;
      confirmDeleteNotes(context, state, target);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final leading = widget.leading;
    final notes = widget.notes;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: leading.length + notes.length,
        itemBuilder: (context, index) {
          if (index < leading.length) return leading[index];
          final i = index - leading.length;
          final n = notes[i];
          return _NoteRow(
            key: Key('note-row-${n.id}'),
            note: n,
            color: state.vault.displayColor(n),
            selected: state.isSelected(n.id),
            onTap: () => _tap(n.id),
            onMenu: (at) {
              _focus.requestFocus();
              showNoteMenu(context, state, n.id, at);
            },
            onPromote: widget.showPromote
                ? () => state.startPromote(n.id)
                : null,
            onDiscard: widget.onDiscard == null
                ? null
                : () {
                    if (state.openNoteId == n.id) state.closeNote();
                    widget.onDiscard!(n.id);
                  },
          );
        },
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    super.key,
    required this.note,
    required this.selected,
    required this.onTap,
    required this.onMenu,
    this.onDiscard,
    this.onPromote,
    this.color,
  });

  final Note note;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  final VoidCallback? onDiscard;
  final VoidCallback? onPromote;

  String get _preview {
    final c = note.citation;
    if (c != null) return c.year == null ? c.author : '${c.author}, ${c.year}';
    return note.title.isNotEmpty ? plainPreview(note.body) : '';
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
          onSecondaryTapUp: (d) => onMenu(d.globalPosition),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            // Narrow pane: date and actions move under the text, so the
            // text keeps the full width instead of breaking mid-word.
            child: LayoutBuilder(
              builder: (context, c) {
                final text = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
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
                );
                final meta = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (note.pdfPath != null)
                      Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Tooltip(
                          message: 'Has PDF',
                          child: Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 14,
                            color: Palette.faint,
                          ),
                        ),
                      ),
                    Text(shortDate(note.created), style: TextStyles.meta),
                    if (onPromote != null) ...[
                      const SizedBox(width: 4),
                      _RowAction(
                        tooltip: 'Promote',
                        icon: Icons.upgrade,
                        onPressed: onPromote!,
                      ),
                    ],
                    if (onDiscard != null)
                      _RowAction(
                        tooltip: 'Discard',
                        icon: Icons.delete_outline,
                        onPressed: onDiscard!,
                      ),
                  ],
                );
                final icon = Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    note.type.icon,
                    size: 16,
                    color: color ?? (selected ? Palette.accent : Palette.faint),
                  ),
                );
                if (c.maxWidth < 300) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            text,
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: meta,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(child: text),
                    const SizedBox(width: 8),
                    meta,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 16),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 26, height: 22),
  );
}

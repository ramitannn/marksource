import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/look/colors.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:marksource/ui/widgets/folder_dialogs.dart';
import 'package:marksource/ui/widgets/note_menu.dart';
import 'package:marksource/ui/widgets/page_parts.dart';
import 'package:material_ui/material_ui.dart';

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
    this.inbox = false,
    this.folders,
    this.top,
  });

  /// Shown between the header and the list (the Inbox's note drafts).
  final Widget? top;

  /// Shows the notes as a folder tree, folded state kept per this section
  /// (Sources, Literature), with a New folder button.
  final Section? folders;

  /// The inbox: the count as a pill, and each row shows how long it has
  /// waited instead of its date (amber after [staleInboxDays]).
  final bool inbox;

  final AppState state;
  final String title;
  final String subtitle;
  final List<Note> notes;
  final String empty;
  final void Function(String id)? onDiscard;

  /// Inbox rows get a Promote button.
  final bool showPromote;
  final Widget? action;

  /// A folder with no notes at all: a folder tree shows it (just made),
  /// so the list is not empty.
  bool get _hasEmptyFolder {
    final vault = state.vault;
    return vault.folders.any(
      (f) => !vault.notes.any(
        (n) =>
            n.folder != null && (n.folder == f || n.folder!.startsWith('$f/')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: title,
          count: notes.length,
          countAccent: inbox,
          subtitle: subtitle,
          action: action,
          titleTrailing: folders == null
              ? null
              : IconButton(
                  key: const Key('list-new-folder'),
                  tooltip: 'New folder',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => askFolderName(
                    context,
                    title: 'New folder',
                    action: 'Create',
                    apply: state.vault.createFolder,
                  ),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 19),
                ),
        ),
        ?top,
        Expanded(
          child: notes.isEmpty && (folders == null || !_hasEmptyFolder)
              ? EmptyMessage(empty)
              : NoteList(
                  state: state,
                  notes: notes,
                  onDiscard: onDiscard,
                  showPromote: showPromote,
                  showAge: inbox,
                  folderTree: folders,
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
    this.showAge = false,
    this.folderTree,
  });

  /// Non-null: group [notes] in a folder tree (see [ListPage.folders]).
  final Section? folderTree;

  final AppState state;
  final List<Note> notes;
  final void Function(String id)? onDiscard;
  final bool showPromote;

  /// Rows show how long each note has waited, not its date.
  final bool showAge;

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

  /// Notes in the order shown (folded folders left out), for Shift+click
  /// ranges and Ctrl+A.
  List<String> get _order => [
    for (final item in _items())
      if (item case _NoteItem(:final note)) note.id,
  ];

  /// While a row is dragged: shows the "out of folders" drop zone.
  bool _dragging = false;

  /// What the list shows, top to bottom: plain notes, or in a folder tree
  /// the folders first (each followed by its contents unless folded), then
  /// the notes in no folder, like a file explorer. A folder is shown when
  /// it holds notes of this list or is empty altogether (a new folder);
  /// folders holding only other kinds of notes stay out of the way.
  List<_Item> _items() {
    final section = widget.folderTree;
    if (section == null) return [for (final n in widget.notes) _NoteItem(n, 0)];
    if (section != Section.folders) {
      return _tree(section, widget.notes, scope: '', depth: 0, empties: true);
    }
    // The Folders page: one section per kind of note, each with its own
    // folder tree and the notes of that kind in no folder. Empty folders
    // come once, at the end, instead of under every kind.
    final out = <_Item>[];
    for (final type in _typeOrder) {
      final notes = widget.notes.where((n) => n.type == type).toList();
      if (notes.isEmpty) continue;
      final key = '@${type.name}';
      final folded = widget.state.isListFolderCollapsed(section, key);
      out.add(_TypeItem(type, notes.length, folded, key));
      if (folded) continue;
      out.addAll(
        _tree(section, notes, scope: '$key|', depth: 1, empties: false),
      );
    }
    out.addAll(_tree(section, const [], scope: '', depth: 0, empties: true));
    return out;
  }

  static const _typeOrder = [
    NoteType.fleeting,
    NoteType.reference,
    NoteType.literature,
    NoteType.permanent,
  ];

  /// [notes] as a folder tree from [depth]: folders holding some of them
  /// (and, with [empties], folders with no notes at all), each followed by
  /// its subfolders and notes unless folded, then [notes] in no folder.
  /// [scope] keeps folding separate where one folder shows more than once.
  List<_Item> _tree(
    Section section,
    List<Note> notes, {
    required String scope,
    required int depth,
    required bool empties,
  }) {
    final vault = widget.state.vault;
    final byFolder = <String?, List<Note>>{};
    for (final n in notes) {
      (byFolder[n.folder] ??= []).add(n);
    }
    bool inside(String? f, String parent) =>
        f != null && (f == parent || f.startsWith('$parent/'));
    int countIn(String folder) =>
        notes.where((n) => inside(n.folder, folder)).length;
    final now = DateTime.now();
    int staleIn(String folder) => !widget.showAge
        ? 0
        : notes
              .where(
                (n) =>
                    inside(n.folder, folder) &&
                    now.difference(n.created).inDays >= staleInboxDays,
              )
              .length;
    bool emptyFolder(String folder) =>
        !vault.notes.any((n) => inside(n.folder, folder));

    final out = <_Item>[];
    void walk(String? parent, int d) {
      for (final f in vault.subfolders(parent)) {
        final count = countIn(f);
        if (count == 0 && !(empties && emptyFolder(f))) continue;
        final key = '$scope$f';
        final folded = widget.state.isListFolderCollapsed(section, key);
        out.add(_FolderItem(f, d, count, folded, staleIn(f), key));
        if (folded) continue;
        walk(f, d + 1);
        for (final n in byFolder[f] ?? const <Note>[]) {
          out.add(_NoteItem(n, d + 1));
        }
      }
    }

    walk(null, depth);
    for (final n in byFolder[null] ?? const <Note>[]) {
      out.add(_NoteItem(n, depth));
    }
    return out;
  }

  /// The ids a drag from [id] carries: the selection when the row is in it.
  List<String> _dragIds(String id) {
    final selected = widget.state.selectedIds;
    return selected.contains(id) ? selected.toList() : [id];
  }

  /// Says where the type icon's colour comes from, so a blue bolt next to
  /// a grey one reads as the user's colour coding, not a status.
  String _colorHint(Note n) {
    final vault = widget.state.vault;
    if (n.color != null) return '${n.type.noun}, in its own colour';
    for (final k in n.keywords) {
      if (vault.keywordColor(k) != null) {
        return '${n.type.noun}, coloured by keyword #$k';
      }
    }
    return n.type.noun;
  }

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
    final items = _items();
    final tree = widget.folderTree;
    final unfile = tree != null && _dragging;
    final list = ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: leading.length + items.length,
      itemBuilder: (context, index) {
        if (index < leading.length) return leading[index];
        final item = items[index - leading.length];
        if (item is _TypeItem) {
          return _TypeRow(
            key: Key('list-type-${item.type.name}'),
            item: item,
            onTap: () => state.toggleListFolder(tree!, item.foldKey),
          );
        }
        if (item is _FolderItem) {
          return _FolderRow(
            key: Key('list-folder-${item.foldKey}'),
            item: item,
            onTap: () => state.toggleListFolder(tree!, item.foldKey),
            onMenu: (at) => showFolderMenu(context, state, item.path, at),
            onDrop: (ids) => state.moveNotesToFolder(ids, item.path),
          );
        }
        final (n, depth) = switch (item) {
          _NoteItem(:final note, :final depth) => (note, depth),
          _ => throw StateError('unreachable'),
        };
        final row = _NoteRow(
          key: Key('note-row-${n.id}'),
          indent: depth * 14.0,
          compact: tree == Section.folders,
          note: n,
          color: state.vault.displayColor(n),
          colorHint: _colorHint(n),
          selected: state.isSelected(n.id),
          open: state.openNoteId == n.id,
          showAge: widget.showAge,
          onTap: () => _tap(n.id),
          onMenu: (at) {
            _focus.requestFocus();
            showNoteMenu(context, state, n.id, at);
          },
          onPromote: widget.showPromote ? () => state.startPromote(n.id) : null,
          onDiscard: widget.onDiscard == null
              ? null
              : () {
                  if (state.openNoteId == n.id) state.closeNote();
                  widget.onDiscard!(n.id);
                },
        );
        if (tree == null) return row;
        // Drag a row (or the selection it is part of) onto a folder.
        final ids = _dragIds(n.id);
        // Keyed so it keeps its state (and reports the drag's end) if
        // rows above it change mid-drag.
        return Draggable<List<String>>(
          key: ValueKey('drag-${n.id}'),
          data: ids,
          onDragStarted: () => setState(() => _dragging = true),
          onDragEnd: (_) => setState(() => _dragging = false),
          feedback: _DragChip(
            label: ids.length == 1 ? n.label : '${ids.length} notes',
            icon: n.type.icon,
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: row),
          child: row,
        );
      },
    );
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      // The drop zone floats over the list, so nothing moves under the
      // pointer when a drag starts.
      child: Stack(
        children: [
          list,
          if (unfile)
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: _FolderDrop(
                key: const Key('list-unfile'),
                onDrop: (ids) => state.moveNotesToFolder(ids, null),
              ),
            ),
        ],
      ),
    );
  }
}

sealed class _Item {}

class _NoteItem extends _Item {
  _NoteItem(this.note, this.depth);
  final Note note;
  final int depth;
}

class _FolderItem extends _Item {
  _FolderItem(
    this.path,
    this.depth,
    this.count,
    this.folded,
    this.stale,
    this.foldKey,
  );
  final String path;

  /// What folding remembers: the path, prefixed with its section on the
  /// Folders page (`@fleeting|Calculus`).
  final String foldKey;
  final int depth;
  final int count;
  final bool folded;

  /// Inbox: notes in here have waited past [staleInboxDays], so a folded
  /// folder cannot hide them.
  final int stale;

  String get name => path.split('/').last;
}

/// One kind of note on the Folders page (Fleeting notes, Sources...).
class _TypeItem extends _Item {
  _TypeItem(this.type, this.count, this.folded, this.foldKey);
  final NoteType type;
  final int count;
  final bool folded;
  final String foldKey;

  String get label => switch (type) {
    NoteType.fleeting => 'Fleeting notes',
    NoteType.reference => 'Reference notes',
    NoteType.literature => 'Literature notes',
    NoteType.permanent => 'Permanent notes',
  };
}

/// The heading of one kind of note on the Folders page; click folds it.
class _TypeRow extends StatelessWidget {
  const _TypeRow({super.key, required this.item, required this.onTap});

  final _TypeItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.medium),
        hoverColor: Palette.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 7, 12, 7),
          child: Row(
            children: [
              Icon(
                item.folded ? Icons.chevron_right : Icons.expand_more,
                size: 18,
                color: Palette.faint,
              ),
              const SizedBox(width: 4),
              // Quiet, so headings do not compete with the notes.
              Expanded(
                child: Text(
                  '${item.label.toUpperCase()}  ·  ${item.count}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.meta.copyWith(letterSpacing: 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A folder in a list's tree: click folds it, right-click opens the folder
/// menu, and notes dropped on it move into it.
class _FolderRow extends StatelessWidget {
  const _FolderRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onMenu,
    required this.onDrop,
  });

  final _FolderItem item;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  final ValueChanged<List<String>> onDrop;

  @override
  Widget build(BuildContext context) {
    return DragTarget<List<String>>(
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (context, hovering, _) {
        final over = hovering.isNotEmpty;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          child: Material(
            color: over
                ? Palette.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.medium),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: onTap,
              onSecondaryTapUp: (d) => onMenu(d.globalPosition),
              child: Padding(
                padding: EdgeInsets.fromLTRB(6 + item.depth * 14.0, 6, 4, 6),
                child: Row(
                  children: [
                    Icon(
                      item.folded ? Icons.chevron_right : Icons.expand_more,
                      size: 18,
                      color: Palette.faint,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      item.folded
                          ? Icons.folder_outlined
                          : Icons.folder_open_outlined,
                      size: 17,
                      color: over ? Palette.accent : Palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Palette.text,
                          fontSize: TextSize.ui,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (item.stale > 0)
                      Tooltip(
                        message:
                            '${item.stale} waiting over $staleInboxDays days',
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Container(
                            key: Key('list-folder-stale-${item.path}'),
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: Palette.warning,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text('${item.count}', maxLines: 1, style: TextStyles.meta),
                    Builder(
                      builder: (context) => IconButton(
                        key: Key('folder-more-${item.path}'),
                        tooltip: 'Folder actions',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 24,
                        ),
                        onPressed: () {
                          final box = context.findRenderObject() as RenderBox;
                          onMenu(
                            box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                          );
                        },
                        icon: Icon(
                          Icons.more_horiz,
                          size: 17,
                          color: Palette.faint,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shown at the top of a folder tree while dragging: drop here to take the
/// notes out of every folder.
class _FolderDrop extends StatelessWidget {
  const _FolderDrop({super.key, required this.onDrop});

  final ValueChanged<List<String>> onDrop;

  @override
  Widget build(BuildContext context) => DragTarget<List<String>>(
    onAcceptWithDetails: (d) => onDrop(d.data),
    builder: (context, hovering, _) => Container(
      margin: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: hovering.isNotEmpty
            ? Color.alphaBlend(
                Palette.accent.withValues(alpha: 0.14),
                Palette.raised,
              )
            : Palette.raised,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(
          color: hovering.isNotEmpty ? Palette.accent : Palette.line,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.drive_file_move_outline, size: 16, color: Palette.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Drop here to take out of folders',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyles.meta,
            ),
          ),
        ],
      ),
    ),
  );
}

/// What follows the pointer while dragging notes.
class _DragChip extends StatelessWidget {
  const _DragChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.raised,
    elevation: 4,
    borderRadius: BorderRadius.circular(Radii.medium),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Palette.accent),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One note in a list. Promote and Discard stay out of sight until the
/// pointer is over the row (or it is open or selected), then take the
/// date's place: the row stays calm and a stray click cannot discard.
class _NoteRow extends StatefulWidget {
  const _NoteRow({
    super.key,
    required this.note,
    required this.selected,
    required this.onTap,
    required this.onMenu,
    this.onDiscard,
    this.onPromote,
    this.color,
    this.colorHint,
    this.open = false,
    this.showAge = false,
    this.indent = 0,
    this.compact = false,
  });

  /// Left inset inside a folder tree.
  final double indent;

  /// One line (the Folders page): label and date, no preview or type icon;
  /// the preview moves to a tooltip and a dot shows the note's own colour.
  final bool compact;

  /// The note shown in the pane: an accent bar on the row's left edge.
  final bool open;
  final bool showAge;
  final Note note;
  final Color? color;
  final String? colorHint;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  final VoidCallback? onDiscard;
  final VoidCallback? onPromote;

  @override
  State<_NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends State<_NoteRow> {
  bool _hover = false;

  Note get note => widget.note;

  String get _preview {
    final c = note.citation;
    if (c != null) return c.year == null ? c.author : '${c.author}, ${c.year}';
    // Untitled (fleeting) notes: the first line is the label, the rest
    // shows under it.
    return note.title.isNotEmpty ? plainPreview(note.body) : note.afterLabel;
  }

  /// Date, or in the inbox how long the note has waited.
  Widget _when() {
    if (!widget.showAge) {
      return Text(shortDate(note.created), maxLines: 1, style: TextStyles.meta);
    }
    final days = DateTime.now().difference(note.created).inDays;
    final stale = days >= staleInboxDays;
    return Tooltip(
      message: stale
          ? 'Captured ${longDate(note.created)}, waiting $days days: '
                'promote it or discard it'
          : 'Captured ${longDate(note.created)}',
      waitDuration: const Duration(milliseconds: 400),
      child: Row(
        key: Key('note-age-${note.id}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (stale) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: Palette.warning,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            waitedFor(note.created),
            maxLines: 1,
            style: TextStyles.meta.copyWith(
              color: stale ? Palette.warning : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactRow(String preview, Color? color) {
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: color == null
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: Text(
              note.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
            ),
          ),
          const SizedBox(width: 8),
          _when(),
        ],
      ),
    );
    if (preview.isEmpty) return row;
    return Tooltip(
      message: preview,
      waitDuration: const Duration(milliseconds: 600),
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final selected = widget.selected;
    final onPromote = widget.onPromote;
    final onDiscard = widget.onDiscard;
    final color = widget.color;
    final hasActions = onPromote != null || onDiscard != null;
    final reveal = hasActions && (_hover || selected);

    Widget fade({required bool visible, required Widget child}) =>
        IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 120),
            child: child,
          ),
        );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + widget.indent, 2, 8, 2),
        child: Material(
          color: selected ? Palette.selected : Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.medium),
          clipBehavior: Clip.antiAlias,
          child: Container(
            // The open note: a slim accent bar on the left edge.
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: widget.open ? Palette.accent : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: widget.onTap,
              onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
              child: widget.compact
                  ? _compactRow(preview, color)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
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
                                  fontSize: TextSize.large,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (preview.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  preview,
                                  maxLines: note.title.isEmpty ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyles.body.copyWith(
                                    color: Palette.muted,
                                  ),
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
                              // Date and actions share one slot, sized to the wider,
                              // so revealing the actions never reflows the text.
                              Stack(
                                alignment: Alignment.centerRight,
                                children: [
                                  fade(visible: !reveal, child: _when()),
                                  if (hasActions)
                                    fade(
                                      visible: reveal,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (onPromote != null)
                                            _RowAction(
                                              tooltip: 'Promote',
                                              icon: Icons.upgrade,
                                              onPressed: onPromote,
                                              color: Palette.accent,
                                            ),
                                          if (onDiscard != null)
                                            _RowAction(
                                              tooltip: 'Discard',
                                              icon: Icons.delete_outline,
                                              onPressed: onDiscard,
                                              hoverColor: Palette.danger,
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          );
                          final icon = Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Tooltip(
                              message: widget.colorHint ?? note.type.noun,
                              waitDuration: const Duration(milliseconds: 500),
                              child: Icon(
                                note.type.icon,
                                size: 16,
                                color:
                                    color ??
                                    (selected ? Palette.accent : Palette.faint),
                              ),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
        ),
      ),
    );
  }
}

class _RowAction extends StatefulWidget {
  const _RowAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
    this.hoverColor,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  /// Icon colour; [hoverColor] while the pointer is on it (Discard turns
  /// red only when aimed at).
  final Color? color;
  final Color? hoverColor;

  @override
  State<_RowAction> createState() => _RowActionState();
}

class _RowActionState extends State<_RowAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: IconButton(
      tooltip: widget.tooltip,
      onPressed: widget.onPressed,
      icon: Icon(
        widget.icon,
        size: 17,
        color: _hover && widget.hoverColor != null
            ? widget.hoverColor
            : widget.color ?? Palette.muted,
      ),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 24),
    ),
  );
}

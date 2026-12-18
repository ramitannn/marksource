import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/draft_export.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/shared/page_parts.dart';
import 'package:material_ui/material_ui.dart';

/// The reassemble step: drafts made of permanent notes in order. The list
/// of drafts, or the open one (`AppState.openOutlineId`).
class DraftsPage extends StatelessWidget {
  const DraftsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final open = state.openOutlineId == null
        ? null
        : state.vault.outlineById(state.openOutlineId!);
    if (open != null) return _OutlineView(state: state, outline: open);
    return _DraftList(state: state);
  }
}

List<Note> _permanent(Vault vault) =>
    vault.notes.where((n) => n.type == NoteType.permanent).toList();

/// Asks for a permanent note (search by title), leaving out [except].
Future<String?> pickPermanentNote(
  BuildContext context,
  Vault vault, {
  Set<String> except = const {},
  String title = 'Start from a permanent note',
}) => showDialog<String>(
  context: context,
  builder: (context) => _PickNoteDialog(
    notes: [
      for (final n in _permanent(vault))
        if (!except.contains(n.id)) n,
    ],
    title: title,
  ),
);

class _PickNoteDialog extends StatefulWidget {
  const _PickNoteDialog({required this.notes, required this.title});

  final List<Note> notes;
  final String title;

  @override
  State<_PickNoteDialog> createState() => _PickNoteDialogState();
}

class _PickNoteDialogState extends State<_PickNoteDialog> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final shown = [
      for (final n in widget.notes)
        if (q.isEmpty || n.label.toLowerCase().contains(q)) n,
    ];
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text(widget.title, style: TextStyles.pageTitle),
      content: SizedBox(
        width: 460,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('draft-pick-search'),
              controller: _query,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search permanent notes',
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        widget.notes.isEmpty
                            ? 'No permanent notes to add. Promote notes '
                                  'from the Inbox first.'
                            : 'No permanent note matches.',
                        style: TextStyles.body,
                      ),
                    )
                  : ListView(
                      children: [
                        for (final n in shown)
                          ListTile(
                            key: Key('draft-pick-${n.id}'),
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.medium),
                            ),
                            title: Text(
                              n.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Palette.text,
                                fontSize: TextSize.ui,
                              ),
                            ),
                            onTap: () => Navigator.pop(context, n.id),
                          ),
                      ],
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
      ],
    );
  }
}

class _DraftList extends StatelessWidget {
  const _DraftList({required this.state});

  final AppState state;

  Future<void> _new(BuildContext context) async {
    final id = await pickPermanentNote(context, state.vault);
    if (id == null) return;
    state.openOutline(state.vault.newOutline(id).id);
  }

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    final outlines = vault.outlines.reversed.toList();
    final hasPermanent = vault.notes.any((n) => n.type == NoteType.permanent);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Drafts',
          count: outlines.length,
          subtitle:
              'Reassemble permanent notes into writing: start from one, add '
              'what it links to, put them in order, then export.',
          action: hasPermanent
              ? FilledButton(
                  key: const Key('draft-new'),
                  onPressed: () => _new(context),
                  child: const Text('New draft', maxLines: 1),
                )
              : null,
        ),
        if (!hasPermanent)
          const EmptyMessage(
            'Drafts are built from permanent notes. Promote notes from the '
            'Inbox first.',
          )
        else if (outlines.isEmpty)
          const EmptyMessage('No drafts yet. Start one from a permanent note.')
        else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
              children: [
                for (final o in outlines)
                  _DraftRow(
                    key: Key('draft-row-${o.id}'),
                    outline: o,
                    onOpen: () => state.openOutline(o.id),
                    onDelete: () async {
                      if (await _confirmDelete(context, o)) {
                        vault.deleteOutline(o.id);
                      }
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<bool> _confirmDelete(BuildContext context, Outline o) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Delete "${o.title}"?', style: TextStyles.pageTitle),
      content: Text(
        'Only the outline goes. Its notes stay, and files already exported '
        'to $writingRoot/ are kept.',
        style: TextStyles.body,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('draft-delete-ok'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete draft'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    super.key,
    required this.outline,
    required this.onOpen,
    required this.onDelete,
  });

  final Outline outline;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final n = outline.parts.length;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.medium),
        hoverColor: Palette.hover,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  outline.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${n == 1 ? '1 note' : '$n notes'}  ·  '
                '${shortDate(outline.created)}',
                maxLines: 1,
                style: TextStyles.meta,
              ),
              IconButton(
                key: Key('draft-delete-${outline.id}'),
                tooltip: 'Delete draft',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(Icons.close, size: 16, color: Palette.faint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One draft: its notes in order (drag to reorder, a bridge line before
/// each), and beside it the permanent notes linked to them, to add.
class _OutlineView extends StatefulWidget {
  const _OutlineView({required this.state, required this.outline});

  final AppState state;
  final Outline outline;

  @override
  State<_OutlineView> createState() => _OutlineViewState();
}

class _OutlineViewState extends State<_OutlineView> {
  late final _title = TextEditingController(text: widget.outline.title);
  final _titleFocus = FocusNode();

  Vault get vault => widget.state.vault;
  Outline get o => widget.outline;

  @override
  void initState() {
    super.initState();
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus) _saveTitle();
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _saveTitle() {
    if (_title.text.trim().isEmpty) {
      _title.text = o.title;
      return;
    }
    vault.renameOutline(o.id, _title.text);
  }

  /// Permanent notes linked to any note in the draft and not in it yet,
  /// nearest first, each with the reason of a link that ties it in.
  List<(Note, String)> _linked() {
    final inDraft = {for (final p in o.parts) p.noteId};
    final out = <(Note, String)>[];
    final seen = <String>{};
    for (final l in vault.links) {
      final String other;
      if (inDraft.contains(l.fromId)) {
        other = l.toId;
      } else if (inDraft.contains(l.toId)) {
        other = l.fromId;
      } else {
        continue;
      }
      if (inDraft.contains(other) || !seen.add(other)) continue;
      final n = vault.byId(other);
      if (n != null && n.type == NoteType.permanent) out.add((n, l.reason));
    }
    return out;
  }

  Future<void> _addAny() async {
    final id = await pickPermanentNote(
      context,
      vault,
      except: {for (final p in o.parts) p.noteId},
      title: 'Add a permanent note',
    );
    if (id != null) vault.addToOutline(o.id, id);
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: buildDraftMarkdown(vault, o)));
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('Draft copied as Markdown')));
  }

  void _export() {
    final path = widget.state.exportOutline(o.id);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          path == null
              ? 'No slipbox folder to export to: use Copy instead'
              : 'Exported to $path',
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 200, maxWidth: 560),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('draft-back'),
                tooltip: 'All drafts',
                onPressed: () {
                  _saveTitle();
                  widget.state.openOutline(null);
                },
                icon: Icon(Icons.arrow_back, size: 18, color: Palette.muted),
              ),
              Flexible(
                child: TextField(
                  key: const Key('draft-title'),
                  controller: _title,
                  focusNode: _titleFocus,
                  style: TextStyles.pageTitle,
                  maxLines: 1,
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    hintText: 'Title',
                  ),
                  onSubmitted: (_) => _saveTitle(),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton(
              key: const Key('draft-copy'),
              onPressed: o.parts.isEmpty ? null : _copy,
              child: const Text('Copy Markdown', maxLines: 1),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('draft-export'),
              onPressed: o.parts.isEmpty ? null : _export,
              child: Text('Export to $writingRoot/', maxLines: 1),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _outline() {
    if (o.parts.isEmpty) {
      return const EmptyMessage(
        'Empty. Add notes from the list of linked notes, or any permanent '
        'note.',
      );
    }
    return ReorderableListView.builder(
      key: const Key('draft-outline'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      itemCount: o.parts.length,
      onReorderItem: (from, to) => vault.moveInOutline(o.id, from, to),
      itemBuilder: (context, i) {
        final p = o.parts[i];
        final n = vault.byId(p.noteId);
        return _PartTile(
          key: Key('draft-part-${p.noteId}'),
          index: i,
          note: n,
          bridge: p.bridge,
          onBridge: (text) => vault.setBridge(o.id, i, text),
          onRemove: () => vault.removeFromOutline(o.id, i),
        );
      },
    );
  }

  Widget _candidates() {
    final linked = _linked();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: Text(
            'LINKED NOTES  ·  ${linked.length}',
            maxLines: 1,
            style: TextStyles.meta.copyWith(letterSpacing: 0.6),
          ),
        ),
        if (linked.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              'No other permanent notes link to these.',
              style: TextStyles.body,
            ),
          ),
        for (final (n, reason) in linked)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.medium),
            child: InkWell(
              key: Key('draft-add-${n.id}'),
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: () => vault.addToOutline(o.id, n.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(Icons.add, size: 16, color: Palette.accent),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            n.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Palette.text,
                              fontSize: TextSize.ui,
                            ),
                          ),
                          if (reason.isNotEmpty &&
                              !Vault.isInternalReason(reason))
                            Text(
                              reason,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.meta,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('draft-add-any'),
              onPressed: _addAny,
              icon: const Icon(Icons.search, size: 16),
              label: const Text('Add any permanent note', maxLines: 1),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              // Wide: linked notes in a side column; narrow: under the
              // outline.
              if (c.maxWidth >= 760) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: ListView(children: [_outline()])),
                    Container(
                      width: 300,
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: Palette.line)),
                      ),
                      child: ListView(children: [_candidates()]),
                    ),
                  ],
                );
              }
              return ListView(
                children: [
                  _outline(),
                  Divider(height: 24, color: Palette.line),
                  _candidates(),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One note in the outline: the bridge line before it, then its number,
/// title and opening text, a drag handle and remove.
class _PartTile extends StatefulWidget {
  const _PartTile({
    super.key,
    required this.index,
    required this.note,
    required this.bridge,
    required this.onBridge,
    required this.onRemove,
  });

  final int index;
  final Note? note;
  final String bridge;
  final ValueChanged<String> onBridge;
  final VoidCallback onRemove;

  @override
  State<_PartTile> createState() => _PartTileState();
}

class _PartTileState extends State<_PartTile> {
  late final _bridge = TextEditingController(text: widget.bridge);

  @override
  void dispose() {
    _bridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.note;
    final id = n?.id ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 0, 40, 2),
            child: TextField(
              key: Key('draft-bridge-$id'),
              controller: _bridge,
              minLines: 1,
              maxLines: 4,
              style: TextStyles.body.copyWith(fontStyle: FontStyle.italic),
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                hintText: widget.index == 0
                    ? 'Opening line (optional)'
                    : 'Bridge from the note above (optional)',
              ),
              onChanged: widget.onBridge,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, left: 8),
                  child: Text(
                    '${widget.index + 1}',
                    maxLines: 1,
                    style: TextStyles.meta.copyWith(fontSize: TextSize.ui),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n?.label ?? '(note gone)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Palette.text,
                        fontSize: TextSize.large,
                      ),
                    ),
                    if (n != null && n.body.trim().isNotEmpty)
                      Text(
                        plainPreview(n.body),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.body.copyWith(color: Palette.muted),
                      ),
                  ],
                ),
              ),
              ReorderableDragStartListener(
                index: widget.index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 18,
                      color: Palette.faint,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('draft-remove-$id'),
                tooltip: 'Take out of the draft',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onRemove,
                icon: Icon(Icons.close, size: 16, color: Palette.faint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

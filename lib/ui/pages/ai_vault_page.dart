import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart' show VaultRuleError;
import 'package:marksource/ui/ai/ai_look.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:marksource/ui/widgets/folder_dialogs.dart';
import 'package:marksource/ui/widgets/page_parts.dart';
import 'package:material_ui/material_ui.dart';

/// Above this the index costs more than it should on every use.
const indexTokenBudget = 2000;

/// The AI vault: entries kept for Claude, with the suggestions Claude left
/// in the inbox on top and the cost of the index in the header.
class AiVaultPage extends StatefulWidget {
  const AiVaultPage({super.key, required this.state});

  final AppState state;

  @override
  State<AiVaultPage> createState() => _AiVaultPageState();
}

class _AiVaultPageState extends State<AiVaultPage> {
  late final _search = TextEditingController(text: widget.state.aiQuery);

  /// While an entry is dragged: shows the "out of folders" drop zone.
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    // Pick up suggestions written while the app was elsewhere.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.state.refreshProposals();
    });
  }

  @override
  void didUpdateWidget(AiVaultPage old) {
    super.didUpdateWidget(old);
    // A tag chip or graph node set the filter: show it in the box.
    final q = widget.state.aiQuery;
    if (_search.text != q) {
      _search.value = TextEditingValue(
        text: q,
        selection: TextSelection.collapsed(offset: q.length),
      );
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final ai = state.ai;
    final tokens = state.aiIndexTokens;
    final over = tokens > indexTokenBudget;
    final results = state.aiQuery.trim().isEmpty
        ? (ai.entries.toList()..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          ))
        : ai.search(state.aiQuery);
    final now = DateTime.now();

    final rows = <Widget>[];
    if (state.proposals.isNotEmpty) {
      rows
        ..add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text(
              state.proposals.length == 1
                  ? '1 suggestion from Claude'
                  : '${state.proposals.length} suggestions from Claude',
              style: TextStyles.groupLabel,
            ),
          ),
        )
        ..addAll([
          for (final p in state.proposals) _ProposalRow(state: state, p: p),
        ])
        ..add(const Divider(height: 18, indent: 20, endIndent: 20));
    }
    Widget entryRow(AiEntry e, {int depth = 0, bool drag = false}) {
      final row = Padding(
        padding: EdgeInsets.only(left: 18.0 * depth),
        child: _EntryRow(
          key: Key('ai-entry-${e.id}'),
          entry: e,
          color: aiEntryColor(ai, e),
          stale: e.isStale(now),
          selected: state.openAiEntryId == e.id,
          onTap: () => state.openAiEntry(e.id),
        ),
      );
      if (!drag) return row;
      // Drag an entry onto a folder, as in the note lists.
      // Keyed: rows above it may change mid-drag, and an unkeyed one would
      // lose its state and never report the drag's end.
      return Draggable<_AiDrag>(
        key: ValueKey('ai-drag-${e.id}'),
        data: _AiDrag(e.id),
        onDragStarted: () => setState(() => _dragging = true),
        onDragEnd: (_) => setState(() => _dragging = false),
        feedback: _DragChip(label: e.title, icon: aiKindIcon(e.kind)),
        childWhenDragging: Opacity(opacity: 0.4, child: row),
        child: row,
      );
    }

    if (state.aiQuery.trim().isNotEmpty) {
      // Searching: a flat list of matches, best first.
      rows.addAll([for (final e in results) entryRow(e)]);
    } else {
      // A tree like the note lists: folders (empty ones too), each followed
      // by its subfolders and entries unless folded, then entries in none.
      final byFolder = <String?, List<AiEntry>>{};
      for (final e in results) {
        (byFolder[e.folder] ??= []).add(e);
      }
      final all = ai.folders;
      void walk(String? parent, int depth) {
        for (final f in all.where((f) => _parentOf(f) == parent)) {
          final folded = state.isListFolderCollapsed(Section.ai, f);
          rows.add(
            _FolderHeader(
              key: Key('ai-folder-$f'),
              state: state,
              folder: f,
              depth: depth,
              count: ai.countIn(f),
              folded: folded,
              onTap: () => state.toggleListFolder(Section.ai, f),
            ),
          );
          if (folded) continue;
          walk(f, depth + 1);
          rows.addAll([
            for (final e in byFolder[f] ?? const <AiEntry>[])
              entryRow(e, depth: depth + 1, drag: true),
          ]);
        }
      }

      walk(null, 0);
      final loose = byFolder[null] ?? const <AiEntry>[];
      if (loose.isNotEmpty && all.isNotEmpty) {
        rows.add(
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text('No folder', style: TextStyles.groupLabel),
          ),
        );
      }
      rows.addAll([for (final e in loose) entryRow(e, drag: true)]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'AI slipbox',
          count: ai.entries.length,
          subtitle: over
              ? 'Index about $tokens tokens per use, over the $indexTokenBudget '
                    'budget: shorten hooks or remove old entries.'
              : 'Knowledge kept for Claude. Index about $tokens tokens per use.',
          stackAction: false,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('ai-graph-toggle'),
                tooltip: state.aiGraph
                    ? 'Close graph'
                    : 'Graph of entries and tags',
                icon: Icon(
                  Icons.hub_outlined,
                  size: 20,
                  color: state.aiGraph ? Palette.accent : Palette.muted,
                ),
                onPressed: state.toggleAiGraph,
              ),
              IconButton(
                key: const Key('ai-new-folder'),
                tooltip: 'New folder',
                icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                onPressed: () => askFolderName(
                  context,
                  title: 'New folder',
                  action: 'Create',
                  apply: (name) => _wrapAi(() => state.ai.createFolder(name)),
                ),
              ),
              IconButton(
                key: const Key('ai-new'),
                tooltip: 'New entry',
                icon: const Icon(Icons.add, size: 20),
                onPressed: () => state.openAiEntry(''),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ai-search'),
                  controller: _search,
                  onChanged: state.setAiQuery,
                  style: const TextStyle(fontSize: TextSize.ui),
                  decoration: InputDecoration(
                    hintText: 'Search entries',
                    prefixIcon: Icon(
                      Icons.search,
                      size: 16,
                      color: Palette.faint,
                    ),
                    prefixIconConstraints: BoxConstraints(minWidth: 32),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 8,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('ai-refresh'),
                tooltip: "Check Claude's suggestions",
                onPressed: state.refreshProposals,
                icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
              ),
            ],
          ),
        ),
        if (state.aiQuery.trim().startsWith('#'))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                key: const Key('ai-tag-filter'),
                avatar: const Icon(Icons.tag, size: 14),
                label: Text(state.aiQuery.trim().substring(1)),
                onDeleted: () => state.setAiQuery(''),
                deleteButtonTooltipMessage: 'Clear filter',
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? EmptyMessage(
                  state.aiQuery.trim().isNotEmpty
                      ? 'No entry matches.'
                      : 'No entries yet. Add what Claude should know: facts '
                            'you look up, rules for how it should work, your '
                            'projects. Attach images, PDFs or videos with a '
                            'short summary.',
                )
              : Stack(
                  children: [
                    ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: rows,
                    ),
                    // Floats over the list so nothing moves under the
                    // pointer when a drag starts.
                    if (_dragging && ai.folders.isNotEmpty)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 8,
                        child: _UnfileDrop(
                          key: const Key('ai-unfile'),
                          onDrop: (id) => ai.moveToFolder(id, null),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    super.key,
    required this.entry,
    required this.color,
    required this.stale,
    required this.selected,
    required this.onTap,
  });

  final AiEntry entry;
  final Color color;
  final bool stale;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badges = [
      for (final a in entry.attachments)
        switch (a.type) {
          AttachmentType.image => Icons.image_outlined,
          AttachmentType.pdf => Icons.picture_as_pdf_outlined,
          AttachmentType.video => Icons.movie_outlined,
        },
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected ? Palette.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.medium),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.medium),
          hoverColor: Palette.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(aiKindIcon(entry.kind), size: 16, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Palette.text,
                          fontSize: TextSize.large,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.hook,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.body,
                      ),
                      if (badges.isNotEmpty || stale) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final b in badges)
                              Icon(b, size: 14, color: Palette.faint),
                            if (stale)
                              Text(
                                'stale',
                                style: TextStyle(
                                  color: Palette.warning,
                                  fontSize: TextSize.tiny,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProposalRow extends StatelessWidget {
  const _ProposalRow({required this.state, required this.p});

  final AppState state;
  final AiProposal p;

  void _accept(BuildContext context) {
    try {
      state.acceptProposal(p);
    } on AiVaultError catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    child: Container(
      key: Key('ai-proposal-${p.fileName}'),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: Palette.paper,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 15, color: Palette.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${p.kind.label}: ${p.hook}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.body,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              children: [
                TextButton(
                  key: Key('ai-discard-${p.fileName}'),
                  onPressed: () => state.discardProposal(p),
                  style: TextButton.styleFrom(foregroundColor: Palette.muted),
                  child: const Text('Discard'),
                ),
                TextButton(
                  key: Key('ai-accept-${p.fileName}'),
                  onPressed: () => _accept(context),
                  child: const Text('Accept'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Runs an AI vault folder change, turning its error into the message the
/// folder dialog shows.
void _wrapAi(void Function() change) {
  try {
    change();
  } on AiVaultError catch (e) {
    throw VaultRuleError(e.message);
  }
}

/// What an AI entry row carries while dragged (its own type, so note lists
/// never take it).
class _AiDrag {
  const _AiDrag(this.id);
  final String id;
}

String? _parentOf(String folder) {
  final i = folder.lastIndexOf('/');
  return i < 0 ? null : folder.substring(0, i);
}

/// A folder in the AI vault tree: click folds it, entries dropped on it move
/// in, right-click or "..." for New subfolder, rename and delete.
class _FolderHeader extends StatelessWidget {
  const _FolderHeader({
    super.key,
    required this.state,
    required this.folder,
    required this.depth,
    required this.count,
    required this.folded,
    required this.onTap,
  });

  final AppState state;
  final String folder;
  final int depth;
  final int count;
  final bool folded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ai = state.ai;
    return MenuAnchor(
      builder: (context, controller, _) => DragTarget<_AiDrag>(
        onAcceptWithDetails: (d) => ai.moveToFolder(d.data.id, folder),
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
                onSecondaryTapUp: (d) =>
                    controller.open(position: d.localPosition),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(6 + 18.0 * depth, 4, 4, 4),
                  child: Row(
                    children: [
                      Icon(
                        folded ? Icons.chevron_right : Icons.expand_more,
                        size: 18,
                        color: Palette.faint,
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        folded
                            ? Icons.folder_outlined
                            : Icons.folder_open_outlined,
                        size: 17,
                        color: over ? Palette.accent : Palette.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          folderName(folder),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Palette.text,
                            fontSize: TextSize.ui,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text('$count', maxLines: 1, style: TextStyles.meta),
                      IconButton(
                        key: Key('ai-folder-more-$folder'),
                        tooltip: 'Folder actions',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.more_horiz,
                          size: 17,
                          color: Palette.faint,
                        ),
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
      menuChildren: [
        MenuItemButton(
          key: Key('ai-folder-new-$folder'),
          leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 16),
          onPressed: () => askFolderName(
            context,
            title: 'New subfolder in ${folderName(folder)}',
            action: 'Create',
            apply: (name) => _wrapAi(() => ai.createFolder('$folder/$name')),
          ),
          child: const Text('New subfolder'),
        ),
        MenuItemButton(
          key: Key('ai-folder-rename-$folder'),
          leadingIcon: const Icon(Icons.edit_outlined, size: 16),
          onPressed: () => askFolderName(
            context,
            title: 'Rename folder',
            action: 'Rename',
            initial: folder,
            apply: (name) => _wrapAi(() => ai.renameFolder(folder, name)),
          ),
          child: const Text('Rename or move'),
        ),
        MenuItemButton(
          key: Key('ai-folder-delete-$folder'),
          leadingIcon: const Icon(Icons.delete_outline, size: 16),
          onPressed: () => _wrapAi(() => ai.deleteFolder(folder)),
          child: const Text('Delete folder (entries move up)'),
        ),
      ],
    );
  }
}

/// Shown at the top of the tree while dragging: drop to take an entry out
/// of its folder.
class _UnfileDrop extends StatelessWidget {
  const _UnfileDrop({super.key, required this.onDrop});

  final ValueChanged<String> onDrop;

  @override
  Widget build(BuildContext context) => DragTarget<_AiDrag>(
    onAcceptWithDetails: (d) => onDrop(d.data.id),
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

/// What follows the pointer while dragging an entry.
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

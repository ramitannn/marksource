import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/ai_export.dart';
import 'package:zettel_app/core/ai_vault.dart';
import 'package:zettel_app/core/vault.dart' show VaultRuleError;
import 'package:zettel_app/ui/ai_look.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/folder_dialogs.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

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
    final tokens = estimateTokens(buildAiExport(ai).files['$aiRoot/INDEX.md']!);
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
    Widget entryRow(AiEntry e, {double indent = 0}) => Padding(
      padding: EdgeInsets.only(left: indent),
      child: _EntryRow(
        key: Key('ai-entry-${e.id}'),
        entry: e,
        color: aiEntryColor(ai, e),
        stale: e.isStale(now),
        selected: state.openAiEntryId == e.id,
        onTap: () => state.openAiEntry(e.id),
      ),
    );

    if (state.aiQuery.trim().isNotEmpty) {
      // Searching: a flat list of matches, best first.
      rows.addAll([for (final e in results) entryRow(e)]);
    } else {
      // By folder (empty folders too), entries without one last.
      for (final folder in ai.folders) {
        final inside = results.where((e) => e.folder == folder).toList();
        final depth = folder.split('/').length - 1;
        rows.add(
          _FolderHeader(
            key: Key('ai-folder-$folder'),
            state: state,
            folder: folder,
            depth: depth,
            count: ai.countIn(folder),
          ),
        );
        rows.addAll([
          for (final e in inside) entryRow(e, indent: 12.0 * (depth + 1)),
        ]);
      }
      final loose = results.where((e) => e.folder == null).toList();
      if (loose.isNotEmpty) {
        if (ai.folders.isNotEmpty) {
          rows.add(
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text('No folder', style: TextStyles.groupLabel),
            ),
          );
        }
        rows.addAll([for (final e in loose) entryRow(e)]);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'AI vault',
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
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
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
              : ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: rows,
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
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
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
                        style: const TextStyle(
                          color: Palette.text,
                          fontSize: 14,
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
                              const Text(
                                'stale',
                                style: TextStyle(
                                  color: Color(0xFFE5C07B),
                                  fontSize: 11.5,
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
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 15, color: Palette.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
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

/// A folder in the AI vault list: name, entry count, and rename or delete.
class _FolderHeader extends StatelessWidget {
  const _FolderHeader({
    super.key,
    required this.state,
    required this.folder,
    required this.depth,
    required this.count,
  });

  final AppState state;
  final String folder;
  final int depth;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ai = state.ai;
    return Padding(
      padding: EdgeInsets.fromLTRB(16 + 12.0 * depth, 10, 8, 2),
      child: Row(
        children: [
          const Icon(Icons.folder_outlined, size: 16, color: Palette.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              folderName(folder),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Palette.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text('$count', style: TextStyles.meta),
          MenuAnchor(
            builder: (context, controller, _) => IconButton(
              tooltip: 'Folder actions',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.more_horiz, size: 18),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
            menuChildren: [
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
          ),
        ],
      ),
    );
  }
}

import 'package:marksource/app_state.dart';
import 'package:marksource/ui/ai_slipbox/ai_look.dart';
import 'package:marksource/ui/graph/graph.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

const _tagPrefix = 'tag:';

/// The AI vault as a force graph: entries linked to each other (related
/// entries) and to small tag nodes for the tags they carry. Entries take
/// their tag or kind colour.
class AiForceGraph extends StatelessWidget {
  const AiForceGraph({
    super.key,
    required this.state,
    required this.onOpenEntry,
    required this.onTag,
    this.paintKey = const Key('ai-graph'),
  });

  final AppState state;
  final void Function(String id) onOpenEntry;
  final void Function(String tag) onTag;
  final Key paintKey;

  @override
  Widget build(BuildContext context) {
    final ai = state.ai;
    final items = <GraphItem>[
      for (final e in ai.entries)
        GraphItem(
          id: e.id,
          label: e.title,
          color: aiEntryColor(ai, e),
          detail: [
            '${e.kind.label}: ${e.hook}',
            if (e.folder != null) 'in ${e.folder}',
          ].join(', '),
        ),
      for (final MapEntry(key: t, value: n) in ai.tagCounts.entries)
        GraphItem(
          id: '$_tagPrefix$t',
          label: '#$t',
          color: aiTagColor(ai, t) ?? Palette.faint,
          small: true,
          detail: n == 1 ? '#$t: 1 entry' : '#$t: $n entries',
        ),
    ];
    final links = <GraphLink>[
      for (final e in ai.entries) ...[
        for (final t in e.tags) (e.id, '$_tagPrefix$t'),
        for (final l in e.links) (e.id, l.to),
      ],
    ];
    return ClipRect(
      child: ForceGraph(
        paintKey: paintKey,
        items: items,
        links: links,
        interactive: true,
        selectedId: state.openAiEntryId,
        onOpen: (id) => id.startsWith(_tagPrefix)
            ? onTag(id.substring(_tagPrefix.length))
            : onOpenEntry(id),
        emptyText: 'No AI slipbox entries yet. Add one in the AI slipbox.',
        hint:
            'Entries meet through links and shared tags. Click an entry to '
            'open it, a tag to filter.',
      ),
    );
  }
}

/// Colour key for the kinds, shown above the AI graph.
class AiKindLegend extends StatelessWidget {
  const AiKindLegend({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 4,
    children: [
      for (final MapEntry(key: kind, value: rgb) in aiKindColors.entries)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF000000 | rgb),
              ),
            ),
            const SizedBox(width: 5),
            Text(kind.label, style: TextStyles.meta),
          ],
        ),
    ],
  );
}

/// The AI vault's right pane in graph mode.
class AiGraphPane extends StatelessWidget {
  const AiGraphPane({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
          child: Row(
            children: [
              const AiBadge(size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AI slipbox graph',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.pageTitle,
                ),
              ),
              IconButton(
                key: const Key('ai-graph-close'),
                tooltip: 'Close graph',
                onPressed: state.toggleAiGraph,
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: AiKindLegend(),
        ),
        Divider(height: 1, color: Palette.line),
        Expanded(
          child: AiForceGraph(
            state: state,
            onOpenEntry: state.openAiEntry,
            onTag: state.filterAiTag,
          ),
        ),
      ],
    );
  }
}

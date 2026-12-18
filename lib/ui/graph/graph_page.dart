import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/graph/ai_graph.dart';
import 'package:marksource/ui/graph/graph.dart';
import 'package:marksource/ui/theme/colors.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/shared/page_parts.dart';
import 'package:material_ui/material_ui.dart';

/// Whole-vault graph with type filters and a keyword colour panel.
/// Graphs get unreadable at scale (see CLAUDE.md, market gaps), so this is
/// for seeing clusters and gaps, not for retrieval: fleeting notes start
/// hidden and labels appear only when zoomed in.
class GraphPage extends StatelessWidget {
  const GraphPage({super.key, required this.state});

  final AppState state;

  static const _types = [
    (NoteType.permanent, 'Permanent'),
    (NoteType.literature, 'Literature'),
    (NoteType.reference, 'Reference'),
    (NoteType.fleeting, 'Fleeting'),
  ];

  @override
  Widget build(BuildContext context) {
    final notes = state.graphNotes();
    final ids = {for (final n in notes) n.id};
    final linkCount = state.vault.links
        .where((l) => ids.contains(l.fromId) && ids.contains(l.toId))
        .length;

    final filters = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (type, label) in _types)
            FilterChip(
              key: Key('graph-type-${type.name}'),
              label: Text(label),
              selected: state.graphTypes.contains(type),
              onSelected: (_) => state.toggleGraphType(type),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              selectedColor: Palette.selected,
            ),
          FilterChip(
            key: const Key('graph-unlinked'),
            label: const Text('Unlinked'),
            tooltip: 'Show notes with no links',
            selected: state.graphShowUnlinked,
            onSelected: (_) => state.toggleGraphUnlinked(),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selectedColor: Palette.selected,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final showPanel = constraints.maxWidth >= 640;
        final ai = state.graphShowsAi;
        final which = SegmentedButton<bool>(
          key: const Key('graph-which'),
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
            selectedBackgroundColor: Palette.selected,
            selectedForegroundColor: Palette.text,
            foregroundColor: Palette.muted,
            side: BorderSide(color: Palette.line),
          ),
          segments: const [
            ButtonSegment(value: false, label: Text('Notes')),
            ButtonSegment(value: true, label: Text('AI slipbox')),
          ],
          selected: {ai},
          onSelectionChanged: (v) => state.setGraphShowsAi(v.first),
        );
        if (ai) {
          final entries = state.ai.entries;
          final links = entries.fold(0, (n, e) => n + e.links.length);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: 'Graph',
                subtitle:
                    '${entries.length} AI slipbox entries, $links links, '
                    '${state.ai.tagCounts.length} tags.',
                action: which,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: AiKindLegend(),
              ),
              Divider(height: 1, color: Palette.line),
              Expanded(
                child: AiForceGraph(
                  paintKey: const Key('global-ai-graph'),
                  state: state,
                  onOpenEntry: (id) => state
                    ..select(Section.ai)
                    ..openAiEntry(id),
                  onTag: (t) => state
                    ..select(Section.ai)
                    ..filterAiTag(t),
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Graph',
              subtitle:
                  '${notes.length} notes, $linkCount links. '
                  'Scroll to zoom, drag the background to pan.',
              action: which,
            ),
            filters,
            Divider(height: 1, color: Palette.line),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRect(
                      child: NoteGraph(
                        paintKey: const Key('global-graph'),
                        state: state,
                        ids: [for (final n in notes) n.id],
                        selectedId: state.openNoteId,
                        interactive: true,
                        emptyText: state.vault.notes.isEmpty
                            ? 'No notes yet. Capture something with '
                                  '${Hotkeys.label(HotkeyAction.quickCapture)}.'
                            : 'Nothing matches these filters.',
                        hint: 'Click a note to open it. Drag to rearrange.',
                      ),
                    ),
                  ),
                  if (showPanel) ...[
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: Palette.line,
                    ),
                    SizedBox(width: 220, child: KeywordColours(state: state)),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Every keyword with its note count and colour. Colouring a keyword
/// colours every note that carries it, unless the note has its own colour.
class KeywordColours extends StatelessWidget {
  const KeywordColours({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    // One pass over the notes for every count, not one per keyword.
    final counts = <String, int>{};
    for (final n in vault.notes) {
      for (final k in n.keywords) {
        counts[k] = (counts[k] ?? 0) + 1;
      }
    }
    final keywords = counts.keys.toList()..sort();
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Text('Keyword colours', style: TextStyles.groupLabel),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Text(
            keywords.isEmpty
                ? 'Add keywords to notes, then colour them here.'
                : 'A note\'s own colour wins over its keywords.',
            style: TextStyles.meta,
          ),
        ),
        for (final k in keywords)
          ColorMenu(
            current: vault.keywordColor(k),
            onPick: (c) => vault.setKeywordColor(k, c),
            trigger: (toggle) => InkWell(
              key: Key('keyword-colour-$k'),
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: toggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                child: Row(
                  children: [
                    ColorDot(
                      color: switch (vault.keywordColor(k)) {
                        final c? => fromRgb(c),
                        null => null,
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        k,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Palette.text,
                          fontSize: TextSize.ui,
                        ),
                      ),
                    ),
                    Text('${counts[k]}', style: TextStyles.meta),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

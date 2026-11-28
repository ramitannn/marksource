import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/note/note_pane.dart';
import 'package:zettel_app/ui/pages/add_source_dialog.dart';
import 'package:zettel_app/ui/pages/capture_page.dart';
import 'package:zettel_app/ui/pages/graph_page.dart';
import 'package:zettel_app/ui/pages/list_page.dart';
import 'package:zettel_app/ui/pages/placeholder_page.dart';
import 'package:zettel_app/ui/pages/search_page.dart';
import 'package:zettel_app/ui/pages/settings_page.dart';
import 'package:zettel_app/ui/sidebar.dart';
import 'package:zettel_app/ui/title_bar.dart';
import 'package:zettel_app/ui/widgets/resize_handle.dart';

/// Desktop layout: sidebar | section page | reading pane.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.state});

  final AppState state;

  static const _listSections = {
    Section.inbox,
    Section.sources,
    Section.notes,
    Section.search,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final note = state.openNote;
        // The graph takes the wide middle; an open note sits to its right.
        final graphMode = state.section == Section.graph;
        final showPane =
            !graphMode &&
            (note != null || _listSections.contains(state.section));
        // Title bar toggle: hide the list beside an open note.
        final showList = !(note != null && !state.listVisible);
        final notePane = ColoredBox(
          color: Palette.paper,
          child: note != null
              ? NotePane(key: ValueKey(note.id), state: state, note: note)
              : const EmptyPane(),
        );
        // GlobalObjectKey keeps page state (a half-typed capture, a search
        // query) when the layout switches between full width and list width.
        final page = KeyedSubtree(
          key: GlobalObjectKey(state.section),
          child: _page(),
        );

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
                state.select(Section.capture),
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
                state.select(Section.search),
            const SingleActivator(LogicalKeyboardKey.keyG, control: true): () =>
                state.select(Section.graph),
            const SingleActivator(
              LogicalKeyboardKey.comma,
              control: true,
            ): () =>
                state.select(Section.settings),
            const SingleActivator(LogicalKeyboardKey.backslash, control: true):
                state.toggleSidebar,
            const SingleActivator(LogicalKeyboardKey.keyE, control: true):
                state.startEdit,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              body: Column(
                children: [
                  if (state.customTitleBar) TitleBar(state: state),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final sideW = state.sidebarExpanded
                            ? state.sidebarWidth
                            : Sidebar.collapsedWidth;
                        // Keep at least this much for the note pane.
                        const notePaneMin = 380.0;
                        final maxList = math.max(
                          AppState.listWidthMin,
                          constraints.maxWidth - sideW - notePaneMin,
                        );
                        final listW = math.min(state.listWidth, maxList);
                        // Beside the graph: keep at least this much for the graph.
                        const graphMin = 360.0;
                        final maxGraphPane = math.max(
                          AppState.graphPaneWidthMin,
                          constraints.maxWidth - sideW - graphMin,
                        );
                        final graphPaneW = math.min(
                          state.graphPaneWidth,
                          maxGraphPane,
                        );
                        final graphPaneOpen = graphMode && note != null;
                        const divider = VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: Palette.border,
                        );

                        final row = Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Sidebar(state: state),
                            if (graphMode) ...[
                              Expanded(child: page),
                              if (graphPaneOpen) ...[
                                divider,
                                SizedBox(width: graphPaneW, child: notePane),
                              ],
                            ] else if (showPane) ...[
                              if (showList) ...[
                                SizedBox(width: listW, child: page),
                                divider,
                              ],
                              Expanded(child: notePane),
                            ] else
                              Expanded(child: page),
                          ],
                        );

                        // Handles sit over the seams so they take no layout space.
                        return Stack(
                          children: [
                            Positioned.fill(child: row),
                            // Present when collapsed too: drag the icon strip
                            // wider to open it.
                            Positioned(
                              left: sideW - 4,
                              top: 0,
                              bottom: 0,
                              width: 8,
                              child: ResizeHandle(
                                key: const Key('resize-sidebar'),
                                onDrag: state.resizeSidebar,
                                onStart: () =>
                                    state.startSidebarDrag(currentWidth: sideW),
                                onEnd: () => state.setResizing(false),
                                onReset: state.resetSidebarWidth,
                              ),
                            ),
                            if (showPane && showList)
                              Positioned(
                                left: sideW + listW - 4,
                                top: 0,
                                bottom: 0,
                                width: 8,
                                child: ResizeHandle(
                                  key: const Key('resize-list'),
                                  onDrag: (dx) =>
                                      state.resizeList(dx, max: maxList),
                                  onStart: () => state.setResizing(true),
                                  onEnd: () => state.setResizing(false),
                                  onReset: state.resetListWidth,
                                ),
                              ),
                            if (graphPaneOpen)
                              Positioned(
                                left: constraints.maxWidth - graphPaneW - 4,
                                top: 0,
                                bottom: 0,
                                width: 8,
                                child: ResizeHandle(
                                  key: const Key('resize-graph-pane'),
                                  onDrag: (dx) => state.resizeGraphPane(
                                    dx,
                                    max: maxGraphPane,
                                  ),
                                  onStart: () => state.setResizing(true),
                                  onEnd: () => state.setResizing(false),
                                  onReset: state.resetGraphPaneWidth,
                                ),
                              ),
                            if (state.saveError != null)
                              Positioned(
                                left: sideW + 16,
                                right: 16,
                                bottom: 16,
                                child: _SaveErrorBanner(
                                  message: state.saveError!,
                                ),
                              ),
                            if (state.pendingDiscard != null) ...[
                              const ModalBarrier(
                                dismissible: false,
                                color: Color(0x99000000),
                              ),
                              Center(child: _DiscardPrompt(state: state)),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _page() {
    final vault = state.vault;
    return switch (state.section) {
      Section.capture => CapturePage(state: state),
      Section.inbox => ListPage(
        state: state,
        title: 'Inbox',
        subtitle: 'Oldest first. Promote each note or discard it.',
        notes: vault.inbox(),
        empty: 'Inbox is empty. Press Ctrl+N to capture a thought.',
        onDiscard: vault.discard,
        showPromote: true,
      ),
      Section.sources => ListPage(
        state: state,
        title: 'Sources',
        subtitle: 'One reference per book, article or talk.',
        notes: vault.notes.where((n) => n.type == NoteType.reference).toList(),
        empty: 'No sources yet. Add one, with its PDF if you have it.',
        action: AddSourceButton(state: state),
      ),
      Section.notes => ListPage(
        state: state,
        title: 'Notes',
        subtitle: 'Permanent and literature notes.',
        notes: vault.notes
            .where(
              (n) =>
                  n.type == NoteType.permanent || n.type == NoteType.literature,
            )
            .toList(),
        empty: 'No notes yet. Promote something from the inbox.',
      ),
      Section.graph => GraphPage(state: state),
      Section.settings => SettingsPage(state: state),
      Section.drafts => const PlaceholderPage(
        title: 'Drafts',
        subtitle: 'Pick a starting note, gather what it links to, and arrange it into a draft.',
        text: 'Not built yet.',
      ),
      Section.search => SearchPage(state: state),
    };
  }
}

/// Shown when leaving an edit or promotion would throw away typed text.
class _DiscardPrompt extends StatelessWidget {
  const _DiscardPrompt({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): state.keepEditing,
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          key: const Key('discard-prompt'),
          backgroundColor: Palette.paper,
          title: const Text(
            'Discard your changes?',
            style: TextStyles.pageTitle,
          ),
          content: const Text(
            'You have unsaved text. Leaving now throws it away.',
            style: TextStyles.body,
          ),
          actions: [
            TextButton(
              key: const Key('discard-confirm'),
              onPressed: state.confirmDiscard,
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('Discard'),
            ),
            FilledButton(
              key: const Key('discard-keep'),
              onPressed: state.keepEditing,
              child: const Text('Keep editing'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveErrorBanner extends StatelessWidget {
  const _SaveErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF4A2A26),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 18, color: Color(0xFFE08A7A)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$message Your latest changes are not saved yet.',
                style: const TextStyle(color: Palette.text, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

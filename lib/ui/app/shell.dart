import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/ai/ai_entry_pane.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/app/quick_capture.dart';
import 'package:marksource/ui/app/ribbon.dart';
import 'package:marksource/ui/app/sidebar.dart';
import 'package:marksource/ui/app/title_bar.dart';
import 'package:marksource/ui/graph/ai_graph.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:marksource/ui/note/note_pane.dart';
import 'package:marksource/ui/note/pdf_reader.dart';
import 'package:marksource/ui/pages/add_source_dialog.dart';
import 'package:marksource/ui/pages/ai_vault_page.dart';
import 'package:marksource/ui/pages/capture_page.dart';
import 'package:marksource/ui/pages/folders_page.dart';
import 'package:marksource/ui/pages/graph_page.dart';
import 'package:marksource/ui/pages/list_page.dart';
import 'package:marksource/ui/pages/placeholder_page.dart';
import 'package:marksource/ui/pages/search_page.dart';
import 'package:marksource/ui/pages/settings_page.dart';
import 'package:marksource/ui/widgets/note_drafts.dart';
import 'package:marksource/ui/widgets/resize_handle.dart';
import 'package:material_ui/material_ui.dart';

/// Desktop layout: sidebar | section page | reading pane.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.state});

  final AppState state;

  static const _listSections = {
    Section.inbox,
    Section.sources,
    Section.literature,
    Section.notes,
    Section.folders,
    Section.ai,
    Section.search,
  };

  /// Pages that need room: never squeezed to list width.
  static const _widePages = {Section.graph, Section.capture, Section.drafts};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final note = state.openNote;
        // Full pages (graph, capture, drafts) keep the wide middle and an
        // open note sits in a resizable pane to their right. Squeezing them
        // into the list column broke their toolbars.
        final graphMode = _widePages.contains(state.section);
        final showPane =
            !graphMode &&
            (note != null || _listSections.contains(state.section));
        // Title bar toggle: hide the list beside an open note.
        final showList = !(note != null && !state.listVisible);
        // The AI vault has its own right pane: the entry being edited.
        final aiId = state.openAiEntryId;
        final notePane = ColoredBox(
          color: Palette.paper,
          child: state.section == Section.ai
              ? (state.aiGraph
                    ? AiGraphPane(state: state)
                    : aiId == null
                    ? AiEmptyPane(state: state)
                    : AiEntryPane(
                        key: ValueKey('ai-$aiId'),
                        state: state,
                        entry: aiId.isEmpty ? null : state.ai.byId(aiId),
                      ))
              : note != null
              ? NotePane(key: ValueKey(note.id), state: state, note: note)
              : EmptyPane(state: state),
        );
        // GlobalObjectKey keeps page state (a half-typed capture, a search
        // query) when the layout switches between full width and list width.
        final page = KeyedSubtree(
          key: GlobalObjectKey(state.section),
          child: _page(),
        );

        // App-wide shortcuts live in AppShortcuts (main.dart), above the
        // navigator, so they work wherever focus has ended up.
        return Focus(
          autofocus: true,
          child: Scaffold(
            body: Column(
              children: [
                if (state.customTitleBar) TitleBar(state: state),
                Expanded(
                  // The vertical toolbar, when shown, sits outside the
                  // layout below, so its pane offsets are unchanged.
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.showRibbon) Ribbon(state: state),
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
                            final divider = VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: Palette.line,
                            );

                            final row = Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Sidebar(state: state),
                                if (graphMode) ...[
                                  Expanded(child: page),
                                  if (graphPaneOpen) ...[
                                    divider,
                                    SizedBox(
                                      width: graphPaneW,
                                      child: notePane,
                                    ),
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
                                    onStart: () => state.startSidebarDrag(
                                      currentWidth: sideW,
                                    ),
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
                                // The PDF reader covers everything right of the
                                // sidebar, so the sidebar still navigates.
                                if (state.openPdfPath != null)
                                  Positioned(
                                    left: sideW,
                                    top: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: PdfReader(
                                      key: ValueKey(state.openPdfPath),
                                      state: state,
                                      path: state.openPdfPath!,
                                    ),
                                  ),
                                if (state.saveError != null ||
                                    state.exportWarning != null ||
                                    state.notice != null)
                                  Positioned(
                                    left: sideW + 16,
                                    right: 16,
                                    bottom: 16,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (state.saveError != null)
                                          _SaveErrorBanner(
                                            message: state.saveError!,
                                          ),
                                        if (state.exportWarning != null)
                                          _NoticeBanner(
                                            key: const Key('export-warning'),
                                            message: state.exportWarning!,
                                          ),
                                        if (state.notice != null)
                                          _NoticeBanner(
                                            key: const Key('notice'),
                                            message: state.notice!,
                                            onClose: state.dismissNotice,
                                          ),
                                      ],
                                    ),
                                  ),
                                if (state.settingsOpen) ...[
                                  ModalBarrier(
                                    color: Palette.scrim,
                                    onDismiss: state.closeSettings,
                                  ),
                                  Center(child: SettingsWindow(state: state)),
                                ],
                                if (state.quickCaptureOpen) ...[
                                  ModalBarrier(
                                    color: const Color(0x66000000),
                                    onDismiss: state.closeQuickCapture,
                                  ),
                                  Align(
                                    alignment: const Alignment(0, -0.6),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: QuickCapture(state: state),
                                    ),
                                  ),
                                ],
                                if (state.pendingDiscard != null) ...[
                                  ModalBarrier(
                                    dismissible: false,
                                    color: Palette.scrim,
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
              ],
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
        inbox: true,
        notes: vault.inbox(),
        empty:
            'Inbox is empty. Press ${Hotkeys.label(HotkeyAction.quickCapture)} to '
            'capture a thought.',
        onDiscard: vault.discard,
        showPromote: true,
        folders: Section.inbox,
        top: NoteDrafts(state: state),
      ),
      Section.sources => ListPage(
        state: state,
        title: 'Reference notes',
        subtitle: 'One reference per book, article or talk.',
        notes: vault.notes.where((n) => n.type == NoteType.reference).toList(),
        empty: 'No reference notes yet. Add one, with its PDF if you have it.',
        action: AddSourceButton(state: state),
        folders: Section.sources,
      ),
      Section.literature => ListPage(
        state: state,
        title: 'Literature notes',
        subtitle:
            'Your own words on a reference. Promote the ideas worth keeping.',
        notes: vault.notes.where((n) => n.type == NoteType.literature).toList(),
        empty: 'No literature notes yet. Open a reference note and write one.',
        showPromote: true,
        folders: Section.literature,
      ),
      Section.notes => ListPage(
        state: state,
        title: 'Permanent notes',
        subtitle: 'One idea each, linked to others with a reason.',
        notes: vault.notes.where((n) => n.type == NoteType.permanent).toList(),
        empty: 'No permanent notes yet. Promote something from the inbox.',
        folders: Section.notes,
      ),
      Section.folders => FoldersPage(state: state),
      Section.ai => AiVaultPage(state: state),
      Section.graph => GraphPage(state: state),
      // Settings opens as a window over the app, never as a page.
      Section.settings => const SizedBox.shrink(),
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
          title: Text('Discard your changes?', style: TextStyles.pageTitle),
          content: Text(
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
      color: Palette.dangerSurface,
      borderRadius: BorderRadius.circular(Radii.medium),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 18, color: Palette.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$message Your latest changes are not saved yet.',
                style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Something worth knowing that is not a failed save: the Markdown copy is
/// behind, or the chosen vault folder was missing at startup.
class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({super.key, required this.message, this.onClose});

  final String message;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Palette.raised,
        borderRadius: BorderRadius.circular(Radii.medium),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.medium),
            border: Border.all(color: Palette.line),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: Palette.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
                ),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 16),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

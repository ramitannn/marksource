import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/pages/add_source_dialog.dart';

/// App-wide keyboard shortcuts. Placed above the navigator (through
/// `MaterialApp.builder`) on purpose: when a text field gives up focus,
/// Flutter hands focus to the page's scope, which sits above the shell, so
/// shortcuts registered on the shell stopped working until something was
/// clicked. From here every key press passes through, whatever has focus.
///
/// Skipped while a dialog is open or a discard prompt is showing.
class AppShortcuts extends StatelessWidget {
  const AppShortcuts({
    super.key,
    required this.state,
    required this.navigator,
    required this.child,
  });

  final AppState state;
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  static const list = [
    ('Ctrl+N', 'Quick capture, from any screen'),
    ('Ctrl+Shift+N', 'Add reference note'),
    ('Ctrl+K', 'Search (#word for keywords)'),
    ('Ctrl+G', 'Graph'),
    ('Ctrl+,', 'Settings'),
    ('Ctrl+\\', 'Fold or open the sidebar'),
    ('Ctrl+E', 'Edit the open note'),
    ('Ctrl+= / Ctrl+-', 'Zoom in or out'),
    ('Ctrl+0', 'Reset zoom'),
    ('Esc', 'Close the PDF reader or quick capture'),
  ];

  VoidCallback _guard(VoidCallback action) => () {
    final dialogOpen = navigator.currentState?.canPop() ?? false;
    if (dialogOpen || state.pendingDiscard != null || state.settingsOpen) {
      return;
    }
    action();
  };

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _guard(
          state.openQuickCapture,
        ),
        const SingleActivator(
          LogicalKeyboardKey.keyN,
          control: true,
          shift: true,
        ): _guard(() {
          final context = navigator.currentContext;
          if (context != null) showAddSourceDialog(context, state);
        }),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _guard(
          () => state.select(Section.search),
        ),
        const SingleActivator(LogicalKeyboardKey.keyG, control: true): _guard(
          () => state.select(Section.graph),
        ),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): _guard(
          () => state.select(Section.settings),
        ),
        const SingleActivator(LogicalKeyboardKey.backslash, control: true):
            _guard(state.toggleSidebar),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): _guard(
          state.startEdit,
        ),
        // Zoom works anywhere, Settings included, to see the effect.
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            state.stepZoom(1),
        const SingleActivator(
          LogicalKeyboardKey.equal,
          control: true,
          shift: true,
        ): () =>
            state.stepZoom(1),
        const SingleActivator(
          LogicalKeyboardKey.numpadAdd,
          control: true,
        ): () =>
            state.stepZoom(1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            state.stepZoom(-1),
        const SingleActivator(
          LogicalKeyboardKey.numpadSubtract,
          control: true,
        ): () =>
            state.stepZoom(-1),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
            state.setZoom(1.0),
      },
      child: child,
    );
  }
}

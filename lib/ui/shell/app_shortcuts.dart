import 'package:marksource/app_state.dart';
import 'package:marksource/ui/settings/guide.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/references/add_source_dialog.dart';
import 'package:material_ui/material_ui.dart';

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
      bindings: Hotkeys.bindings({
        HotkeyAction.quickCapture: _guard(state.openQuickCapture),
        HotkeyAction.addReference: _guard(() {
          final context = navigator.currentContext;
          if (context != null) showAddSourceDialog(context, state);
        }),
        HotkeyAction.search: _guard(() => state.select(Section.search)),
        HotkeyAction.graph: _guard(() => state.select(Section.graph)),
        HotkeyAction.settings: _guard(() => state.select(Section.settings)),
        HotkeyAction.toggleSidebar: _guard(state.toggleSidebar),
        HotkeyAction.editNote: _guard(state.startEdit),
        HotkeyAction.inbox: _guard(() => state.select(Section.inbox)),
        HotkeyAction.guide: _guard(() {
          final context = navigator.currentContext;
          if (context != null) showGuide(context, state);
        }),
        // Zoom works anywhere, Settings included, to see the effect.
        HotkeyAction.zoomIn: () => state.stepZoom(1),
        HotkeyAction.zoomOut: () => state.stepZoom(-1),
        HotkeyAction.zoomReset: () => state.setZoom(1.0),
      }),
      child: child,
    );
  }
}

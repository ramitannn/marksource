import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show DragToMoveArea, MaximizeButtonArea, WindowCaptionButton, WindowManager;
import 'package:window_manager/window_manager.dart' as wm;

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/hotkeys.dart';

/// The app's own title bar, used when the native one is hidden (Windows).
/// Centred title like an editor's ("● note - vault - Zettel", the dot for
/// unsaved text), layout toggles and window buttons on the right. Drag the
/// bar to move the window; double-click to maximise.
class TitleBar extends StatefulWidget {
  const TitleBar({super.key, required this.state});

  final AppState state;

  static const height = 34.0;

  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> {
  bool _maximized = false;
  wm.ListenerId? _listener;

  /// Native calls fail in widget tests (no native library); ignore there.
  static T? _native<T>(T Function() body) {
    try {
      return body();
    } catch (_) {
      return null;
    }
  }

  static wm.Window? get _window =>
      _native<wm.Window?>(() => WindowManager.instance.getCurrent());

  @override
  void initState() {
    super.initState();
    _maximized = _native<bool?>(() => _window?.isMaximized) ?? false;
    _listener = _native(
      () => WindowManager.instance.addListener((event) {
        if (event is wm.WindowMaximizedEvent ||
            event is wm.WindowRestoredEvent) {
          final m = _native<bool?>(() => _window?.isMaximized) ?? false;
          if (m != _maximized && mounted) setState(() => _maximized = m);
        }
      }),
    );
  }

  @override
  void dispose() {
    final id = _listener;
    if (id != null) _native(() => WindowManager.instance.removeListener(id));
    super.dispose();
  }

  String _title() {
    final state = widget.state;
    final note = state.openNote;
    return [
      if (note != null) note.label,
      state.vaultName,
      'Zettel',
    ].join(' - ');
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final noteOpen = state.openNote != null;
    final unsaved = state.hasUnsavedText;

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unsaved) ...[
          Icon(
            Icons.circle,
            key: Key('title-unsaved'),
            size: 8,
            color: Palette.accent,
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            _title(),
            key: const Key('title-text'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.meta.copyWith(
              color: Palette.muted,
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    );

    return Container(
      height: TitleBar.height,
      decoration: BoxDecoration(
        color: Palette.rail,
        border: Border(bottom: BorderSide(color: Palette.border)),
      ),
      child: Stack(
        children: [
          // The whole bar moves the window; buttons sit on top of it.
          Positioned.fill(
            child: DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 260),
                child: Center(child: title),
              ),
            ),
          ),
          Row(
            children: [
              const SizedBox(width: 12),
              const IgnorePointer(child: _AppMark()),
              const Spacer(),
              _Toggle(
                key: const Key('quick-capture-bar'),
                tooltip:
                    'Quick capture${Hotkeys.hint(HotkeyAction.quickCapture)}',
                icon: Icons.bolt,
                active: state.quickCaptureOpen,
                onPressed: state.openQuickCapture,
              ),
              const SizedBox(width: 6),
              _Toggle(
                key: const Key('toggle-sidebar-bar'),
                tooltip:
                    'Toggle sidebar${Hotkeys.hint(HotkeyAction.toggleSidebar)}',
                icon: Icons.view_sidebar_outlined,
                flip: true,
                active: state.sidebarExpanded,
                onPressed: state.toggleSidebar,
              ),
              _Toggle(
                key: const Key('toggle-list-bar'),
                tooltip: noteOpen
                    ? 'Toggle list pane'
                    : 'List pane (open a note to hide it)',
                icon: Icons.view_list_outlined,
                active: state.listVisible || !noteOpen,
                onPressed: noteOpen ? state.toggleList : null,
              ),
              _Toggle(
                key: const Key('toggle-graph-bar'),
                tooltip: 'Toggle graph${Hotkeys.hint(HotkeyAction.graph)}',
                icon: Icons.hub_outlined,
                active: state.section == Section.graph,
                onPressed: state.toggleGraphSection,
              ),
              _Toggle(
                key: const Key('settings-bar'),
                tooltip: 'Settings${Hotkeys.hint(HotkeyAction.settings)}',
                icon: Icons.settings_outlined,
                active: state.settingsOpen,
                onPressed: () => state.select(Section.settings),
              ),
              const SizedBox(width: 10),
              WindowCaptionButton.minimize(
                brightness: Palette.brightness,
                onPressed: () => _native(() => _window?.minimize()),
              ),
              // Windows 11 opens its snap layouts on this button.
              MaximizeButtonArea(
                child: _maximized
                    ? WindowCaptionButton.unmaximize(
                        brightness: Palette.brightness,
                        onPressed: () => _native(() => _window?.unmaximize()),
                      )
                    : WindowCaptionButton.maximize(
                        brightness: Palette.brightness,
                        onPressed: () => _native(() => _window?.maximize()),
                      ),
              ),
              WindowCaptionButton.close(
                brightness: Palette.brightness,
                // Asks first when there is unsaved text, like leaving a
                // note does. (Alt+F4 and the taskbar bypass this.)
                onPressed: () =>
                    state.runGuarded(() => _native(() => _window?.close())),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      'Z',
      style: TextStyle(
        color: Palette.accent,
        fontWeight: FontWeight.w700,
        fontSize: 11,
      ),
    ),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onPressed,
    this.flip = false,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback? onPressed;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    Widget glyph = Icon(
      icon,
      size: 16,
      color: onPressed == null
          ? Palette.border
          : active
          ? Palette.accent
          : Palette.faint,
    );
    if (flip) glyph = Transform.flip(flipX: true, child: glyph);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        hoverColor: Palette.hover,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(width: 30, height: TitleBar.height, child: glyph),
      ),
    );
  }
}

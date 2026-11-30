import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/guide.dart';
import 'package:zettel_app/ui/pages/add_source_dialog.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/hotkeys.dart';

/// The vertical toolbar (Settings > Display > Show vertical toolbar): a
/// narrow strip of actions on the left edge, like Obsidian's ribbon. Actions
/// only; navigation stays in the sidebar.
class Ribbon extends StatelessWidget {
  const Ribbon({super.key, required this.state});

  final AppState state;

  static const width = 44.0;

  @override
  Widget build(BuildContext context) {
    Widget action(String key, IconData icon, String tip, VoidCallback onTap) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: IconButton(
            key: Key('ribbon-$key'),
            tooltip: tip,
            onPressed: onTap,
            icon: Icon(icon, size: 19),
          ),
        );
    return Container(
      key: const Key('ribbon'),
      width: width,
      decoration: BoxDecoration(
        color: Palette.rail,
        border: Border(right: BorderSide(color: Palette.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          action(
            'capture',
            Icons.bolt,
            'Quick capture${Hotkeys.hint(HotkeyAction.quickCapture)}',
            state.openQuickCapture,
          ),
          action(
            'source',
            Icons.library_add_outlined,
            'Add reference note${Hotkeys.hint(HotkeyAction.addReference)}',
            () => showAddSourceDialog(context, state),
          ),
          action(
            'search',
            Icons.search,
            'Search${Hotkeys.hint(HotkeyAction.search)}',
            () => state.select(Section.search),
          ),
          action(
            'graph',
            Icons.hub_outlined,
            'Graph${Hotkeys.hint(HotkeyAction.graph)}',
            () => state.select(Section.graph),
          ),
          const Spacer(),
          action(
            'guide',
            Icons.help_outline,
            'Guide${Hotkeys.hint(HotkeyAction.guide)}',
            () => showGuide(context),
          ),
          action(
            'settings',
            Icons.settings_outlined,
            'Settings${Hotkeys.hint(HotkeyAction.settings)}',
            () => state.select(Section.settings),
          ),
        ],
      ),
    );
  }
}

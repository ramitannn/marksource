import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/app/slipbox_switcher.dart';
import 'package:marksource/ui/look/ai_mark.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.state});

  final AppState state;

  static const collapsedWidth = 56.0;

  static const _nav = [
    (Section.capture, Icons.edit_note, 'Capture'),
    (Section.inbox, Icons.inbox_outlined, 'Inbox'),
    (Section.drafts, Icons.article_outlined, 'Drafts'),
    (Section.sources, Icons.menu_book_outlined, 'Reference'),
    (Section.literature, Icons.format_quote_outlined, 'Literature'),
    (Section.notes, Icons.sticky_note_2_outlined, 'Permanent'),
    (Section.folders, Icons.folder_outlined, 'Folders'),
    (Section.ai, aiSlipboxIcon, 'AI slipbox'),
    (Section.graph, Icons.hub_outlined, 'Graph'),
  ];

  @override
  Widget build(BuildContext context) {
    final expanded = state.sidebarExpanded;
    final width = expanded ? state.sidebarWidth : collapsedWidth;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final inboxCount = state.vault.inbox().length;

    return AnimatedContainer(
      // No animation while dragging the seam, or the sidebar lags the cursor.
      duration: reduceMotion || state.resizing
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      width: width,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Palette.rail,
        border: Border(right: BorderSide(color: Palette.line)),
      ),
      // Lay content out at its final width and clip during the animation, so
      // nothing reflows mid-transition.
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: width - 1,
        maxWidth: width - 1,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (!state.customTitleBar) _MenuButton(state: state),
                  if (expanded) SlipboxHeader(state: state),
                  _SearchBox(state: state, compact: !expanded),
                  const SizedBox(height: 10),
                  // Text only when open: the words are the navigation.
                  // Folded, the icons stand in for them.
                  for (final (section, icon, label) in _nav) ...[
                    // A gap parts the work in hand (Capture, Inbox, Drafts)
                    // from the library.
                    if (section == Section.sources) const SizedBox(height: 14),
                    _NavItem(
                      key: Key('nav-${section.name}'),
                      icon: expanded ? null : icon,
                      label: label,
                      compact: !expanded,
                      selected: state.section == section,
                      badge: section == Section.inbox ? inboxCount : 0,
                      onTap: () => state.select(section),
                    ),
                  ],
                  if (expanded) ...[
                    if (state.favourites.isNotEmpty) ...[
                      const _GroupLabel('Favourites'),
                      for (final n in state.favourites) _noteItem(n),
                    ],
                    const _GroupLabel('Recent'),
                    if (state.recent.isEmpty)
                      const _Hint('Notes you open show up here.'),
                    for (final n in state.recent) _noteItem(n),
                  ],
                ],
              ),
            ),
            _Footer(state: state, expanded: expanded),
          ],
        ),
      ),
    );
  }

  Widget _noteItem(Note n) => _NavItem(
    label: n.label,
    selected: state.openNoteId == n.id,
    onTap: () => state.open(n.id),
  );
}

/// Shown only without the custom title bar, which has its own toggle.
class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton(
        tooltip: state.sidebarExpanded
            ? 'Collapse sidebar${Hotkeys.hint(HotkeyAction.toggleSidebar)}'
            : 'Expand sidebar${Hotkeys.hint(HotkeyAction.toggleSidebar)}',
        icon: const Icon(Icons.menu, size: 20),
        onPressed: state.toggleSidebar,
      ),
    ),
  );
}

/// The way into search: a box that looks like a field and opens the Search
/// page, its shortcut on the right. Folded, just the magnifier.
class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.state, required this.compact});

  final AppState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final searching = state.section == Section.search;
    final tooltip = 'Search${Hotkeys.hint(HotkeyAction.search)}';
    if (compact) {
      return IconButton(
        key: const Key('nav-search'),
        tooltip: tooltip,
        icon: Icon(
          Icons.search,
          size: 20,
          color: searching ? Palette.accent : Palette.muted,
        ),
        onPressed: () => state.select(Section.search),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Material(
        color: Palette.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: BorderSide(color: searching ? Palette.accent : Palette.line),
        ),
        child: InkWell(
          key: const Key('nav-search'),
          borderRadius: BorderRadius.circular(Radii.large),
          hoverColor: Palette.hover,
          onTap: () => state.select(Section.search),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Search',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: TextSize.ui,
                        color: Palette.muted,
                      ),
                    ),
                  ),
                  Text(
                    Hotkeys.label(HotkeyAction.search),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: TextSize.meta,
                      color: Palette.faint,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How many notes, whether they are saved, and Settings. The vertical
/// toolbar has its own gear right beside this, so the gear goes while it
/// shows.
class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.expanded});

  final AppState state;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final gear = state.showRibbon
        ? null
        : IconButton(
            key: const Key('nav-settings'),
            tooltip: 'Settings',
            icon: Icon(
              Icons.settings_outlined,
              size: 18,
              color: state.settingsOpen ? Palette.accent : Palette.muted,
            ),
            onPressed: () => state.select(Section.settings),
          );
    if (!expanded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: gear ?? const SizedBox.shrink(),
      );
    }
    // The note count lives in the slipbox header above.
    final saved = state.saveError == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              saved ? 'Saved' : 'Not saved',
              maxLines: 1,
              style: saved
                  ? TextStyles.meta
                  : TextStyles.meta.copyWith(color: Palette.danger),
            ),
          ),
          if (gear != null) ...[const SizedBox(width: 4), gear],
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.compact = false,
    this.badge = 0,
  });

  /// Only in the folded strip, where there is no room for the label.
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final bool compact;
  final int badge;

  @override
  Widget build(BuildContext context) {
    Widget glyph = sectionGlyph(
      icon ?? Icons.circle,
      size: 18,
      color: selected ? Palette.accent : Palette.muted,
    );
    if (compact && badge > 0) {
      glyph = Badge.count(
        count: badge,
        backgroundColor: Palette.accent,
        textColor: Palette.onAccent,
        child: glyph,
      );
    }

    final content = compact
        ? Center(child: glyph)
        : Row(
            children: [
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.ui,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              if (badge > 0) _CountPill(badge),
              const SizedBox(width: 12),
            ],
          );

    final item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Material(
        color: selected ? Palette.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.medium),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.medium),
          hoverColor: Palette.hover,
          onTap: onTap,
          child: SizedBox(height: 34, child: content),
        ),
      ),
    );
    return compact ? Tooltip(message: label, child: item) : item;
  }
}

/// The inbox count: a plain number in the accent colour, so the queue stays
/// in sight without a badge's weight.
class _CountPill extends StatelessWidget {
  const _CountPill(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Text(
    '$count',
    maxLines: 1,
    style: TextStyle(
      color: Palette.accent,
      fontSize: TextSize.meta,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 22, 12, 6),
    child: Text(label, style: TextStyles.groupLabel),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
    child: Text(text, style: TextStyles.meta),
  );
}

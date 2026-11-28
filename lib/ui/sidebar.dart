import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.state});

  final AppState state;

  static const collapsedWidth = 56.0;

  static const _nav = [
    (Section.capture, Icons.edit_note, 'Capture'),
    (Section.inbox, Icons.inbox_outlined, 'Inbox'),
    (Section.sources, Icons.menu_book_outlined, 'Sources'),
    (Section.literature, Icons.format_quote_outlined, 'Literature'),
    (Section.notes, Icons.sticky_note_2_outlined, 'Permanent'),
    (Section.folders, Icons.folder_outlined, 'Folders'),
    (Section.ai, Icons.auto_awesome, 'AI vault'),
    (Section.graph, Icons.hub_outlined, 'Graph'),
    (Section.drafts, Icons.article_outlined, 'Drafts'),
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
      decoration: const BoxDecoration(
        color: Palette.rail,
        border: Border(right: BorderSide(color: Palette.border)),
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
                  _TopBar(state: state, expanded: expanded),
                  if (expanded)
                    _VaultHeader(
                      name: state.vaultName,
                      noteCount: state.vault.notes.length,
                    ),
                  const SizedBox(height: 4),
                  for (final (section, icon, label) in _nav)
                    _NavItem(
                      key: Key('nav-${section.name}'),
                      icon: icon,
                      label: label,
                      compact: !expanded,
                      selected: state.section == section,
                      badge: section == Section.inbox ? inboxCount : 0,
                      onTap: () => state.select(section),
                    ),
                  if (expanded) ...[
                    const _GroupLabel('Favourites'),
                    if (state.favourites.isEmpty)
                      const _Hint('Star a note to keep it here.'),
                    for (final n in state.favourites) _noteItem(n),
                    const _GroupLabel('Recent'),
                    if (state.recent.isEmpty)
                      const _Hint('Notes you open show up here.'),
                    for (final n in state.recent) _noteItem(n),
                  ],
                ],
              ),
            ),
            // Pinned to the bottom, where desktop apps keep settings.
            _NavItem(
              key: const Key('nav-settings'),
              icon: Icons.settings_outlined,
              label: 'Settings',
              compact: !expanded,
              selected: state.settingsOpen,
              onTap: () => state.select(Section.settings),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _noteItem(Note n) => _NavItem(
    icon: n.type.icon,
    iconColor: state.vault.displayColor(n),
    label: n.label,
    selected: state.openNoteId == n.id,
    onTap: () => state.open(n.id),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.state, required this.expanded});

  final AppState state;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final searching = state.section == Section.search;
    final buttons = [
      if (!state.customTitleBar)
        IconButton(
          tooltip: expanded
              ? 'Collapse sidebar (Ctrl+\\)'
              : 'Expand sidebar (Ctrl+\\)',
          icon: const Icon(Icons.menu, size: 20),
          onPressed: state.toggleSidebar,
        ),
      IconButton(
        tooltip: 'Search (Ctrl+K)',
        icon: Icon(
          Icons.search,
          size: 20,
          color: searching ? Palette.accent : Palette.muted,
        ),
        onPressed: () => state.select(Section.search),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: expanded
          ? Row(children: buttons)
          : Column(children: [...buttons, const SizedBox(height: 8)]),
    );
  }
}

class _VaultHeader extends StatelessWidget {
  const _VaultHeader({required this.name, required this.noteCount});

  final String name;
  final int noteCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Palette.raised,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              name.characters.first.toUpperCase(),
              style: const TextStyle(
                color: Palette.accent,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Palette.text,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  noteCount == 1 ? '1 note' : '$noteCount notes',
                  style: TextStyles.meta,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.compact = false,
    this.badge = 0,
    this.iconColor,
  });

  final IconData icon;

  /// Note colour, if any; otherwise accent when selected, muted when not.
  final Color? iconColor;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final bool compact;
  final int badge;

  @override
  Widget build(BuildContext context) {
    Widget glyph = Icon(
      icon,
      size: 18,
      color: iconColor ?? (selected ? Palette.accent : Palette.muted),
    );
    if (compact && badge > 0) {
      glyph = Badge.count(
        count: badge,
        backgroundColor: Palette.accent,
        textColor: Palette.rail,
        child: glyph,
      );
    }

    final content = compact
        ? Center(child: glyph)
        : Row(
            children: [
              const SizedBox(width: 10),
              glyph,
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Palette.text : Palette.muted,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (badge > 0) _CountPill(badge),
              const SizedBox(width: 10),
            ],
          );

    final item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected ? Palette.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: Palette.hover,
          onTap: onTap,
          child: SizedBox(height: 34, child: content),
        ),
      ),
    );
    return compact ? Tooltip(message: label, child: item) : item;
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: Palette.raised,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Palette.accent,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 12, 6),
    child: Text(label, style: TextStyles.groupLabel),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
    child: Text(text, style: TextStyles.meta),
  );
}

import 'dart:io' show Directory, File;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/ai_export.dart';
import 'package:zettel_app/core/ai_vault.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/claude_skill.dart';
import 'package:zettel_app/platform/store.dart';
import 'package:zettel_app/ui/app_shortcuts.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/pages/ai_vault_page.dart';
import 'package:zettel_app/ui/slipbox_switcher.dart';
import 'package:zettel_app/ui/theme.dart';

enum _Category {
  general('General', Icons.tune),
  appearance('Appearance', Icons.palette_outlined),
  keywords('Keywords', Icons.tag),
  files('Files and slipbox', Icons.folder_outlined),
  ai('AI vault', Icons.auto_awesome),
  hotkeys('Hotkeys', Icons.keyboard_outlined),
  about('About', Icons.info_outline);

  const _Category(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// One setting: title and description on the left, its control on the
/// right. Search matches title and description.
class _Item {
  const _Item(this.category, this.title, this.description, this.control);

  final _Category category;
  final String title;
  final String description;
  final Widget control;

  bool matches(String q) =>
      Vault.foldForSearch('$title $description').contains(q);
}

/// Settings in the style of Obsidian: categories and a search box on the
/// left, the chosen category as a card of rows on the right. Every change
/// applies and saves at once.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _Category _category = _Category.general;
  final _search = TextEditingController();

  static const _editorShortcuts = [
    ('Ctrl+Enter', 'Save the capture'),
    ('Ctrl+/', 'Live or Source, on the Capture page'),
    ('/', 'Insert menu on Capture: figure, PDF, link, formula, symbols'),
    ('Ctrl+S', 'Save the edit'),
    ('Esc', 'Cancel the edit, or finish a live paragraph'),
    ('Ctrl+B / Ctrl+I', 'Bold or italic while writing'),
  ];

  static const _startLabels = {
    Section.capture: 'Capture',
    Section.inbox: 'Inbox',
    Section.notes: 'Permanent',
    Section.graph: 'Graph',
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ButtonStyle get _segment => SegmentedButton.styleFrom(
    visualDensity: VisualDensity.compact,
    textStyle: const TextStyle(fontSize: 12.5),
    selectedBackgroundColor: Palette.selected,
    selectedForegroundColor: Palette.text,
    foregroundColor: Palette.muted,
    side: BorderSide(color: Palette.border),
  );

  ButtonStyle get _button => OutlinedButton.styleFrom(
    foregroundColor: Palette.text,
    side: BorderSide(color: Palette.border),
    visualDensity: VisualDensity.compact,
  );

  /// Picks a folder, then either switches to the vault already there or
  /// moves (copies) the current vault into it, after saying which.
  /// AI vault: where Claude reads it, what the index costs, and the
  /// one-click (confirmed) Claude Code skill.
  List<_Item> _aiItems() {
    final state = widget.state;
    final store = state.store;
    final tokens = estimateTokens(
      buildAiExport(state.ai).files['$aiRoot/INDEX.md']!,
    );
    final skillFile = claudeSkillFile();
    return [
      _Item(
        _Category.ai,
        'AI folder',
        store == null
            ? 'In memory only (not saved).'
            : '${store.aiDir.path}\nINDEX.md (read first), entries/, and '
                  "inbox/ for Claude's suggestions. Rewritten after every "
                  'change.',
        store != null && state.files.canOpenExternally
            ? OutlinedButton.icon(
                key: const Key('setting-open-ai'),
                onPressed: () => state.files.open(store.aiDir.path),
                style: _button,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('Open'),
              )
            : const SizedBox.shrink(),
      ),
      _Item(
        _Category.ai,
        'Index size',
        '${state.ai.entries.length} entries, about $tokens tokens each time '
            'Claude uses the vault (budget $indexTokenBudget). Entries are '
            'opened only when they fit the question. Entries not checked for '
            '${AiEntry.staleAfter.inDays} days are marked stale.',
        const SizedBox.shrink(),
      ),
      if (store != null)
        _Item(
          _Category.ai,
          'Connect Claude Code',
          'Installs a skill so you can type /zettel-vault followed by a '
              'question in Claude Code. Until you use it, Claude loads only '
              'its one-line description.'
              '${skillFile == null ? '' : '\nInstalls to ${skillFile.path}'}',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (skillFile != null)
                OutlinedButton.icon(
                  key: const Key('setting-install-skill'),
                  onPressed: () => _installSkill(skillFile),
                  style: _button,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Install skill'),
                ),
              OutlinedButton.icon(
                key: const Key('setting-copy-skill'),
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: buildClaudeSkill(store.aiDir.path)),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Skill text copied.')),
                  );
                },
                style: _button,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy text'),
              ),
            ],
          ),
        ),
    ];
  }

  Future<void> _installSkill(File file) async {
    final store = widget.state.store;
    if (store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.paper,
        title: Text(
          'Install the Claude Code skill?',
          style: TextStyles.pageTitle,
        ),
        content: SizedBox(
          width: 460,
          child: Text(
            'This writes ${file.path}. Claude Code then offers /zettel-vault, '
            'which reads ${store.aiDir.path}. Nothing else in your Claude '
            'settings changes. Restart Claude Code to pick it up.',
            style: TextStyles.body,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: Palette.muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('install-skill-ok'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Install'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final error = installClaudeSkill(file, buildClaudeSkill(store.aiDir.path));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              'Installed. In Claude Code: /zettel-vault and your question.',
        ),
      ),
    );
  }

  Future<void> _changeVaultFolder() async {
    final state = widget.state;
    final open = state.openVaultAt;
    if (open == null) return;
    final path = await state.files.pickFolder();
    if (path == null || !mounted) return;
    final hasVault = VaultStore(Directory(path)).vaultFile.existsSync();
    final current = state.store?.dir.path ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.paper,
        title: Text(
          hasVault ? 'Open the slipbox there?' : 'Move your slipbox there?',
          style: TextStyles.pageTitle,
        ),
        content: SizedBox(
          width: 460,
          child: Text(
            hasVault
                ? '$path already holds a slipbox. The app switches to it. '
                      'Your current slipbox stays in $current.'
                : 'Your slipbox is copied to $path and opened there. The copy '
                      'in $current is kept as it is, as a backup.',
            style: TextStyles.body,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: Palette.muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('vault-move-ok'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(hasVault ? 'Open it' : 'Move slipbox'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await open(path, copy: !hasVault);
    if (error != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Palette.paper,
          title: Text('Slipbox not moved', style: TextStyles.pageTitle),
          content: Text(error, style: TextStyles.body),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  List<_Item> _items() {
    final state = widget.state;
    final vault = state.vault;
    final store = state.store;

    final keywordCounts = <String, int>{};
    for (final n in vault.notes) {
      for (final k in n.keywords) {
        keywordCounts[k] = (keywordCounts[k] ?? 0) + 1;
      }
    }

    return [
      _Item(
        _Category.general,
        'Open on launch',
        'The screen the app starts on. Capture keeps new thoughts one '
            'keystroke away.',
        SegmentedButton<Section>(
          key: const Key('setting-start'),
          showSelectedIcon: false,
          style: _segment,
          segments: [
            for (final s in AppState.startSections)
              ButtonSegment(value: s, label: Text(_startLabels[s]!)),
          ],
          selected: {state.startSection},
          onSelectionChanged: (s) => state.setStartSection(s.first),
        ),
      ),
      _Item(
        _Category.appearance,
        'Colour theme',
        'Four dark themes and a light one. Note, keyword and tag colours '
            'stay as you set them.',
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in AppTheme.all)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _ThemeTile(
                  theme: t,
                  selected: AppTheme.byId(state.themeId) == t,
                  onTap: () => state.setTheme(t.id),
                ),
              ),
          ],
        ),
      ),
      _Item(
        _Category.appearance,
        'Accent colour',
        'Used for selection, focus, primary buttons and link reasons. '
            'Theme default follows the theme.',
        ColorMenu(
          current: state.accent,
          noneLabel: 'Theme default',
          onPick: state.setAccent,
          trigger: (toggle) => OutlinedButton.icon(
            key: const Key('setting-accent'),
            onPressed: toggle,
            style: _button,
            icon: ColorDot(color: Palette.accent, size: 12),
            label: Text(
              state.accent == null ? 'Theme default' : 'Custom',
              maxLines: 1,
            ),
          ),
        ),
      ),
      _Item(
        _Category.appearance,
        'Text size',
        'For reading, editing and promoting notes. The interface keeps its '
            'size.',
        SegmentedButton<double>(
          key: const Key('setting-text-size'),
          showSelectedIcon: false,
          style: _segment,
          segments: [
            for (final (v, name) in AppState.readingScales)
              ButtonSegment(value: v, label: Text(name)),
          ],
          selected: {state.readingScale},
          onSelectionChanged: (s) => state.setReadingScale(s.first),
        ),
      ),
      _Item(
        _Category.appearance,
        'Reset layout',
        'Pane sizes, the folded sidebar, the hidden list and graph filters '
            'are remembered between runs. This puts them back.',
        OutlinedButton.icon(
          key: const Key('setting-reset-layout'),
          onPressed: state.resetLayout,
          style: _button,
          icon: const Icon(Icons.restart_alt, size: 18),
          label: const Text('Reset'),
        ),
      ),
      if (keywordCounts.isEmpty)
        const _Item(
          _Category.keywords,
          'No keywords yet',
          'Add keywords to notes, then colour them here. A note takes the '
              'colour of its first coloured keyword unless it has its own.',
          SizedBox.shrink(),
        ),
      for (final k in keywordCounts.keys.toList()..sort())
        _Item(
          _Category.keywords,
          k,
          keywordCounts[k] == 1 ? '1 note' : '${keywordCounts[k]} notes',
          ColorMenu(
            current: vault.keywordColor(k),
            onPick: (c) => vault.setKeywordColor(k, c),
            trigger: (toggle) => OutlinedButton.icon(
              key: Key('setting-keyword-$k'),
              onPressed: toggle,
              style: _button,
              icon: ColorDot(
                color: switch (vault.keywordColor(k)) {
                  final c? => fromRgb(c),
                  null => null,
                },
                size: 12,
              ),
              label: const Text('Colour'),
            ),
          ),
        ),
      _Item(
        _Category.files,
        'Slipbox folder',
        store == null
            ? 'In memory only (not saved).'
            : '${store.dir.path}\nChange folder moves your slipbox to an empty '
                  'folder (the old copy stays as a backup), or switches to a '
                  'folder that already holds a slipbox.',
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (state.openVaultAt != null)
              OutlinedButton.icon(
                key: const Key('setting-change-vault'),
                onPressed: _changeVaultFolder,
                style: _button,
                icon: const Icon(Icons.drive_folder_upload_outlined, size: 18),
                label: const Text('Change folder...'),
              ),
            if (store != null && state.files.canOpenExternally)
              OutlinedButton.icon(
                key: const Key('setting-open-folder'),
                onPressed: () => state.files.open(store.dir.path),
                style: _button,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('Open folder'),
              ),
          ],
        ),
      ),
      if (state.slipboxes case final hub?)
        _Item(
          _Category.files,
          'Slipboxes',
          '${hub.paths.length == 1 ? 'One slipbox' : '${hub.paths.length} slipboxes'}'
              ', each a folder with its own notes, folders, graph and '
              'settings. Switch between them at the top of the sidebar.',
          OutlinedButton.icon(
            key: const Key('setting-new-slipbox'),
            onPressed: () => showNewSlipboxDialog(context, state),
            style: _button,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('New slipbox...'),
          ),
        ),
      if (store != null)
        _Item(
          _Category.files,
          'Markdown copy',
          '${store.notesDir.path}\nEvery note as a .md file, in your folders, '
              'updated after every change. One-way: edits made to these files '
              'are not read back into the app.'
              '${state.exportWarning == null ? '' : '\n${state.exportWarning}'}',
          state.files.canOpenExternally
              ? OutlinedButton.icon(
                  key: const Key('setting-open-notes'),
                  onPressed: () => state.files.open(store.notesDir.path),
                  style: _button,
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('Open'),
                )
              : const SizedBox.shrink(),
        ),
      _Item(
        _Category.files,
        'Contents',
        _counts(vault),
        const SizedBox.shrink(),
      ),
      const _Item(
        _Category.files,
        'Files on disk',
        'vault.json holds every note in an open, documented format and is '
            'the master copy. vault.json.bak is the version before the last '
            'save. files/ holds imported PDFs and images. Notes/ is the '
            'Markdown copy. settings.json holds these settings.',
        SizedBox.shrink(),
      ),
      ..._aiItems(),
      for (final (keys, what) in [...AppShortcuts.list, ..._editorShortcuts])
        _Item(_Category.hotkeys, what, '', _Keycap(keys)),
      const _Item(
        _Category.about,
        'Zettel',
        'A Zettelkasten app that keeps the method: capture fast, process the '
            'inbox, write literature notes in your own words, promote ideas '
            'to permanent notes linked with reasons.',
        SizedBox.shrink(),
      ),
      const _Item(
        _Category.about,
        'Data format',
        'Slipbox format version ${Vault.formatVersion}. Plain JSON, readable '
            'without this app.',
        SizedBox.shrink(),
      ),
    ];
  }

  static String _counts(Vault v) {
    var permanent = 0, literature = 0, sources = 0, fleeting = 0;
    for (final n in v.notes) {
      switch (n.type) {
        case NoteType.permanent:
          permanent++;
        case NoteType.literature:
          literature++;
        case NoteType.reference:
          sources++;
        case NoteType.fleeting:
          fleeting++;
      }
    }
    return '$permanent permanent, $literature literature, $sources reference, '
        '$fleeting fleeting; ${v.links.length} links.';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items();
    final q = Vault.foldForSearch(_search.text.trim());

    Widget nav(double width) => Container(
      width: width,
      color: Palette.rail,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(10, 16, 10, 16),
        children: [
          TextField(
            key: const Key('settings-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search settings...',
              prefixIcon: Icon(Icons.search, size: 16, color: Palette.faint),
              prefixIconConstraints: BoxConstraints(minWidth: 32),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10, 18, 10, 6),
            child: Text('Options', style: TextStyles.groupLabel),
          ),
          for (final c in _Category.values)
            _CategoryTile(
              key: Key('settings-cat-${c.name}'),
              category: c,
              selected: q.isEmpty && c == _category,
              onTap: () => setState(() {
                _category = c;
                _search.clear();
              }),
            ),
        ],
      ),
    );

    final List<Widget> content;
    if (q.isEmpty) {
      content = [
        Text(_category.label, style: TextStyles.pageTitle),
        const SizedBox(height: 16),
        _Card(items: items.where((i) => i.category == _category).toList()),
      ];
    } else {
      final hits = items.where((i) => i.matches(q)).toList();
      content = [
        Text(
          'Results for "${_search.text.trim()}"',
          style: TextStyles.pageTitle,
        ),
        const SizedBox(height: 16),
        if (hits.isEmpty) Text('No settings match.', style: TextStyles.body),
        for (final c in _Category.values)
          if (hits.any((i) => i.category == c)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Text(c.label, style: TextStyles.groupLabel),
            ),
            _Card(items: hits.where((i) => i.category == c).toList()),
            const SizedBox(height: 12),
          ],
      ];
    }

    return LayoutBuilder(
      builder: (context, c) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          nav(c.maxWidth < 760 ? 180 : 230),
          VerticalDivider(width: 1, thickness: 1, color: Palette.border),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final _Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Material(
      color: selected ? Palette.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        hoverColor: Palette.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(
                category.icon,
                size: 17,
                color: selected ? Palette.accent : Palette.muted,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Palette.text : Palette.muted,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A rounded group of setting rows with dividers between them.
class _Card extends StatelessWidget {
  const _Card({required this.items});

  final List<_Item> items;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Palette.paper,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Palette.border),
    ),
    child: Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Divider(height: 1, color: Palette.border),
          _Row(item: items[i]),
        ],
      ],
    ),
  );
}

/// Title and description left, control right; stacks when narrow.
class _Row extends StatelessWidget {
  const _Row({required this.item});

  final _Item item;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          style: TextStyle(
            color: Palette.text,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (item.description.isNotEmpty) ...[
          const SizedBox(height: 3),
          SelectableText(item.description, style: TextStyles.body),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 520
            ? Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 20),
                  item.control,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text,
                  const SizedBox(height: 10),
                  // Too wide for the row (a segmented button in a narrow
                  // window): scroll it sideways rather than squash it.
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: item.control,
                  ),
                ],
              ),
      ),
    );
  }
}

class _Keycap extends StatelessWidget {
  const _Keycap(this.keys);

  final String keys;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: Palette.border),
    ),
    child: Text(keys, style: TextStyle(color: Palette.text, fontSize: 12)),
  );
}

/// Settings as a window over the app, in the style of Obsidian: its own
/// title bar and close button, the app dimmed behind it. Esc, the close
/// button or a click outside closes it. (A separate operating-system
/// window would need Flutter's multi-window support, still experimental.)
class SettingsWindow extends StatefulWidget {
  const SettingsWindow({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsWindow> createState() => _SettingsWindowState();
}

class _SettingsWindowState extends State<SettingsWindow> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // autofocus yields when something else (an open note) holds focus, and
    // then Esc would not reach the window.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return LayoutBuilder(
      builder: (context, c) {
        final width = (c.maxWidth - 48).clamp(320.0, 1040.0);
        final height = (c.maxHeight - 48).clamp(320.0, 760.0);
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape):
                state.closeSettings,
          },
          child: Focus(
            focusNode: _focus,
            child: Material(
              key: const Key('settings-window'),
              color: Palette.surface,
              elevation: 24,
              shadowColor: Colors.black,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 38,
                      color: Palette.rail,
                      child: Stack(
                        children: [
                          Center(
                            child: Text(
                              'Settings - ${state.vaultName} - Zettel',
                              style: TextStyle(
                                color: Palette.muted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: IconButton(
                              key: const Key('settings-close'),
                              tooltip: 'Close (Esc)',
                              onPressed: state.closeSettings,
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: Palette.border),
                    Expanded(child: SettingsPage(state: state)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A theme as a small preview: sidebar strip, page, a line of text and the
/// accent, with its name under it.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final AppTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Tooltip(
      message: t.name,
      child: InkWell(
        key: Key('setting-theme-${t.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 38,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected ? Palette.accent : Palette.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Row(
                  children: [
                    Container(width: 12, color: t.rail),
                    Expanded(
                      child: Container(
                        color: t.paper,
                        padding: const EdgeInsets.fromLTRB(6, 7, 6, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(height: 3, width: 26, color: t.text),
                            const SizedBox(height: 4),
                            Container(height: 3, width: 18, color: t.muted),
                            const SizedBox(height: 5),
                            Container(height: 5, width: 12, color: t.accent),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.name,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                color: selected ? Palette.text : Palette.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

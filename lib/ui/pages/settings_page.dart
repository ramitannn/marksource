import 'dart:io' show Directory, File, Platform;

import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/claude_skill.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/app/guide.dart';
import 'package:marksource/ui/app/tour.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/app/slipbox_switcher.dart';
import 'package:marksource/ui/look/brand.dart';
import 'package:marksource/ui/look/colors.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:marksource/ui/pages/licences_dialog.dart';
import 'package:marksource/ui/pages/ai_vault_page.dart';
import 'package:marksource/version.dart';
import 'package:material_ui/material_ui.dart';

enum _Category {
  general('General', Icons.tune),
  display('Display', Icons.desktop_windows_outlined),
  keywords('Keywords', Icons.tag),
  files('Slipbox', Icons.folder_outlined),
  ai('AI slipbox', Icons.auto_awesome),
  hotkeys('Hotkeys', Icons.keyboard_outlined),
  about('About', Icons.info_outline);

  const _Category(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// A dropdown for one setting: the current choice on a button, the choices
/// in a menu. With [fontOf], each choice is shown in its own font. Keys:
/// `<id>` on the button, `<id>-<value>` on each choice.
class _ChoiceMenu<T> extends StatelessWidget {
  const _ChoiceMenu({
    required this.id,
    required this.value,
    required this.choices,
    required this.onPick,
    this.fontOf,
  });

  final String id;
  final T value;
  final List<(T, String)> choices;
  final ValueChanged<T> onPick;
  final String Function(T value)? fontOf;

  TextStyle? _style(T v) {
    final f = fontOf?.call(v);
    return f == null || f.isEmpty ? null : TextStyle(fontFamily: f);
  }

  @override
  Widget build(BuildContext context) {
    final current =
        choices.where((c) => c.$1 == value).firstOrNull ?? (value, '$value');
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => OutlinedButton(
        key: Key(id),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        style: OutlinedButton.styleFrom(
          foregroundColor: Palette.text,
          side: BorderSide(color: Palette.line),
          padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Text(
                current.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(current.$1),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, size: 20, color: Palette.muted),
          ],
        ),
      ),
      menuChildren: [
        for (final (v, label) in choices)
          MenuItemButton(
            key: Key('$id-$v'),
            onPressed: () => onPick(v),
            trailingIcon: v == value
                ? Icon(Icons.check, size: 16, color: Palette.text)
                : null,
            child: Text(label, style: _style(v)),
          ),
      ],
    );
  }
}

/// A stepped slider with its value as a percentage beside it. [onChanged]
/// applies while dragging; [onChangeEnd] only on release (the thumb and the
/// label still follow the drag). Keys: `<id>` on the slider, `<id>-value`.
class _SliderSetting extends StatefulWidget {
  const _SliderSetting({
    required this.id,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    this.onChanged,
    this.onChangeEnd,
  });

  final String id;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<_SliderSetting> createState() => _SliderSettingState();
}

class _SliderSettingState extends State<_SliderSetting> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final v = (_dragging ?? widget.value).clamp(widget.min, widget.max);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 200,
          child: Slider(
            key: Key(widget.id),
            value: v,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            onChanged: (x) {
              setState(() => _dragging = x);
              widget.onChanged?.call(x);
            },
            onChangeEnd: (x) {
              setState(() => _dragging = null);
              widget.onChangeEnd?.call(x);
            },
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            '${(v * 100).round()}%',
            key: Key('${widget.id}-value'),
            maxLines: 1,
            textAlign: TextAlign.right,
            style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
          ),
        ),
      ],
    );
  }
}

/// Every keyword in the open slipbox: a search box, then one row per
/// keyword (note count, colour) that unfolds to the notes using it. A note
/// opens on click (Settings closes); "Search" runs `#keyword` in Search.
class _KeywordsPanel extends StatefulWidget {
  const _KeywordsPanel({required this.state});

  final AppState state;

  @override
  State<_KeywordsPanel> createState() => _KeywordsPanelState();
}

class _KeywordsPanelState extends State<_KeywordsPanel> {
  final _query = TextEditingController();
  final _open = <String>{};

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _openNote(String id) {
    widget.state
      ..closeSettings()
      ..open(id);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final vault = state.vault;
    final byKeyword = <String, List<Note>>{};
    for (final n in vault.notes) {
      for (final k in n.keywords) {
        (byKeyword[k] ??= []).add(n);
      }
    }
    final q = Vault.foldForSearch(_query.text.trim().replaceFirst('#', ''));
    final keywords =
        byKeyword.keys
            .where((k) => q.isEmpty || Vault.foldForSearch(k).contains(q))
            .toList()
          ..sort();
    final noteCount = {for (final l in byKeyword.values) ...l}.length;

    Widget noteRow(Note n) {
      final colour = vault.displayColor(n) ?? Palette.faint;
      return InkWell(
        key: Key('keyword-note-${n.id}'),
        onTap: () => _openNote(n.id),
        borderRadius: BorderRadius.circular(Radii.medium),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 6, 8, 6),
          child: Row(
            children: [
              Icon(n.type.icon, size: 15, color: colour),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  n.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Palette.text, fontSize: TextSize.ui),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                [n.type.noun, if (n.folder != null) n.folder!].join(' - '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.meta,
              ),
            ],
          ),
        ),
      );
    }

    Widget keywordRow(String k) {
      final notes = byKeyword[k]!
        ..sort(
          (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
        );
      final unfolded =
          _open.contains(k) || (q.isNotEmpty && keywords.length == 1);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: Key('keyword-row-$k'),
                  borderRadius: BorderRadius.circular(Radii.medium),
                  onTap: () => setState(
                    () => _open.contains(k) ? _open.remove(k) : _open.add(k),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          unfolded ? Icons.expand_more : Icons.chevron_right,
                          size: 18,
                          color: Palette.muted,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            k,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Palette.text,
                              fontSize: TextSize.large,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          notes.length == 1
                              ? '1 note'
                              : '${notes.length} notes',
                          maxLines: 1,
                          style: TextStyles.meta,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('keyword-search-$k'),
                tooltip: 'Show in Search (#$k)',
                onPressed: () => state
                  ..closeSettings()
                  ..searchFor('#$k'),
                icon: const Icon(Icons.search, size: 18),
              ),
              ColorMenu(
                current: vault.keywordColor(k),
                onPick: (c) => vault.setKeywordColor(k, c),
                trigger: (toggle) => IconButton(
                  key: Key('setting-keyword-$k'),
                  tooltip: 'Colour',
                  onPressed: toggle,
                  icon: ColorDot(
                    color: switch (vault.keywordColor(k)) {
                      final c? => fromRgb(c),
                      null => null,
                    },
                    size: 12,
                  ),
                ),
              ),
            ],
          ),
          if (unfolded) ...[for (final n in notes) noteRow(n)],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('keyword-search'),
          controller: _query,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: TextSize.ui),
          decoration: InputDecoration(
            hintText: 'Search keywords...',
            prefixIcon: Icon(Icons.search, size: 16, color: Palette.faint),
            prefixIconConstraints: const BoxConstraints(minWidth: 32),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 9,
              horizontal: 8,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          byKeyword.isEmpty
              ? 'No keywords yet. Add them to notes (or type #word in the '
                    'text); a note takes the colour of its first coloured '
                    'keyword unless it has its own.'
              : '${byKeyword.length} keywords on $noteCount notes'
                    '${q.isEmpty ? '' : ', ${keywords.length} matching'}.',
          key: const Key('keyword-summary'),
          style: TextStyles.meta,
        ),
        const SizedBox(height: 6),
        if (byKeyword.isNotEmpty && keywords.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No keyword matches.', style: TextStyles.body),
          ),
        for (var i = 0; i < keywords.length; i++) ...[
          if (i > 0) Divider(height: 1, color: Palette.line),
          keywordRow(keywords[i]),
        ],
      ],
    );
  }
}

/// A small read-only value on the right of a row (language, version).
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(Radii.medium),
      border: Border.all(color: Palette.line),
    ),
    child: Text(text, maxLines: 1, style: TextStyles.meta),
  );
}

/// One setting: title and description on the left, its control on the
/// right. Search matches title and description.
class _Item {
  const _Item(
    this.category,
    this.title,
    this.description,
    this.control, {
    this.group,
    this.wide = false,
  });

  final _Category category;
  final String title;
  final String description;
  final Widget control;

  /// A heading inside the category (Display: Theme, Fonts, Interface);
  /// items with the same group share a card.
  final String? group;

  /// The control goes under the text at full width (the theme tiles).
  final bool wide;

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
    textStyle: const TextStyle(fontSize: TextSize.meta),
    selectedBackgroundColor: Palette.selected,
    selectedForegroundColor: Palette.text,
    foregroundColor: Palette.muted,
    side: BorderSide(color: Palette.line),
  );

  ButtonStyle get _button => OutlinedButton.styleFrom(
    foregroundColor: Palette.text,
    side: BorderSide(color: Palette.line),
    visualDensity: VisualDensity.compact,
  );

  /// Picks a folder, then either switches to the vault already there or
  /// moves (copies) the current vault into it, after saying which.
  /// AI vault: where Claude reads it, what the index costs, and the
  /// one-click (confirmed) Claude Code skill.
  List<_Item> _aiItems() {
    final state = widget.state;
    final store = state.store;
    final tokens = state.aiIndexTokens;
    final skillFiles = claudeSkillFiles();
    final entries = state.ai.entries.length;
    return [
      if (store != null) _claudeCodeItem(store, skillFiles),
      _Item(
        _Category.ai,
        'AI folder',
        '${store == null ? 'In memory only (not saved).' : store.aiDir.path}\n'
            '${entries == 1 ? '1 entry' : '$entries entries'}; the index Claude '
            'reads first is about $tokens tokens (budget $indexTokenBudget).',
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
      // One row per command: what it does, and one to try (copyable).
      for (final h in skillHelp)
        _Item(
          _Category.ai,
          '/${h.name}',
          '${h.does}\nTry: ${h.example}',
          IconButton(
            key: Key('skill-copy-${h.name}'),
            tooltip: 'Copy the example',
            icon: Icon(Icons.copy_outlined, size: 18, color: Palette.muted),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: h.example));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Copied: ${h.example}')));
            },
          ),
          group: '${h.area} commands',
        ),
    ];
  }

  /// Claude Code: whether /$skillName exists and points at this slipbox,
  /// with the one action that fixes it. Claude Code reads skills when a
  /// session starts, so a change needs a restart there.
  _Item _claudeCodeItem(VaultStore store, Map<String, File>? files) {
    final expected = buildClaudeSkills(store.dir.path, store.aiDir.path);
    final status = files == null
        ? SkillStatus.foreign
        : skillsStatus(files, expected, legacy: legacySkillFile());
    // The one file in the way when the status is foreign.
    final blocked = files?.values.where(
      (f) => skillStatus(f, '') == SkillStatus.foreign,
    );
    final (text, action) = switch (status) {
      SkillStatus.missing => (
        'Not connected. Install adds the ${skillNames.length} commands '
            'below to Claude Code; restart Claude Code after.',
        'Install',
      ),
      SkillStatus.current => (
        'Connected to this slipbox: the ${skillNames.length} commands '
            'below work in Claude Code (restart it if it does not offer them '
            'yet).',
        'Reinstall',
      ),
      SkillStatus.stale => (
        'Connected to another slipbox, an older version, or missing some '
            'commands. Update installs the ${skillNames.length} below for '
            'this slipbox; restart Claude Code after.',
        'Update',
      ),
      SkillStatus.foreign => (
        files == null
            ? 'No home folder found, so the skills cannot be installed. Copy '
                  'their text instead.'
            : '${blocked?.firstOrNull?.path ?? 'A skill file'} exists and was '
                  'not made by $appName, so it is left alone. Update installs '
                  'the others; copy the text to set that one up yourself.',
        files == null ? null : 'Update',
      ),
    };
    return _Item(
      _Category.ai,
      'Claude Code',
      text,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == SkillStatus.current)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(
                Icons.check_circle,
                key: const Key('skill-connected'),
                size: 18,
                color: Palette.accent,
              ),
            ),
          if (action != null && files != null)
            OutlinedButton(
              key: const Key('setting-install-skill'),
              onPressed: () => _installSkill(files),
              style: _button,
              child: Text(action),
            ),
          IconButton(
            key: const Key('setting-copy-skill'),
            tooltip: 'Copy the skill text',
            onPressed: () {
              Clipboard.setData(
                ClipboardData(
                  text: [
                    for (final MapEntry(:key, :value) in expected.entries)
                      '# ~/.claude/skills/$key/SKILL.md\n\n$value',
                  ].join('\n\n'),
                ),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Skill text copied.')),
              );
            },
            icon: const Icon(Icons.copy, size: 18),
          ),
        ],
      ),
    );
  }

  /// Copies the open slipbox to a dated folder in Documents/_marksourcebackups.
  void _backUp() {
    final state = widget.state;
    final store = state.store;
    if (store == null) return;
    final to = backupFolder(store.name, DateTime.now());
    state.flushSaves();
    final error = VaultStore.copyVault(store.dir, to);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Backed up to ${to.path}'),
        action: error == null && state.files.canOpenExternally
            ? SnackBarAction(
                label: 'Open',
                onPressed: () => state.files.open(to.path),
              )
            : null,
      ),
    );
  }

  Future<void> _installSkill(Map<String, File> files) async {
    final store = widget.state.store;
    if (store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.paper,
        title: Text(
          'Install the Claude Code skills?',
          style: TextStyles.pageTitle,
        ),
        content: SizedBox(
          width: 460,
          child: Text(
            'This writes ${skillNames.length} skills to '
            '${files[skillName]?.parent.parent.path ?? 'your Claude skills folder'} '
            '($_skillList), pointing them at ${store.dir.path}. '
            'They change your notes only through the Capture folder: new '
            'fleeting notes, links you approved, folders, keywords and '
            'colours, and the text of fleeting notes. Literature and '
            'permanent notes are never rewritten. AI slipbox additions are '
            'suggestions you accept in the app. '
            'Nothing else in your Claude settings changes. Restart Claude '
            'Code afterwards: it reads skills only when a session starts.',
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
    final error = installClaudeSkills(
      files,
      buildClaudeSkills(store.dir.path, store.aiDir.path),
      legacy: legacySkillFile(),
    );
    setState(() {}); // the status line follows
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              'Installed. Restart Claude Code, then try /marksource-fetch '
                  'and a topic.',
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
        _Category.general,
        'Guide',
        'How the method works and how to use the app, from capture to '
            'permanent notes, in short steps.',
        OutlinedButton.icon(
          key: const Key('setting-guide'),
          onPressed: () => showGuide(context, widget.state),
          icon: const Icon(Icons.help_outline, size: 16),
          label: const Text('Open guide'),
        ),
      ),
      _Item(
        _Category.general,
        'Tour',
        'Shows you around the app: each stop points at the real button and '
            'says what it does and what to click.',
        OutlinedButton.icon(
          key: const Key('setting-tour'),
          onPressed: () => startTour(Overlay.of(context), widget.state),
          icon: const Icon(Icons.ads_click, size: 16),
          label: const Text('Show me around'),
        ),
      ),
      _Item(
        _Category.general,
        'Graphics processor',
        'Which GPU Windows gives the app. Power saving prefers the built-in '
            'one (less battery and heat); Performance prefers a dedicated '
            'card. Applies the next time $appName starts.',
        SegmentedButton<String>(
          key: const Key('setting-gpu'),
          showSelectedIcon: false,
          style: _segment,
          segments: const [
            ButtonSegment(value: 'auto', label: Text('Automatic')),
            ButtonSegment(value: 'low', label: Text('Power saving')),
            ButtonSegment(value: 'high', label: Text('Performance')),
          ],
          selected: {state.gpuPreference},
          onSelectionChanged: (s) => state.setGpuPreference(s.first),
        ),
      ),
      _Item(
        _Category.general,
        'Language',
        'The interface is in English. Other languages need the interface '
            'text moved into translation files first; not available yet.',
        _Badge('English'),
      ),
      _Item(
        _Category.general,
        'Account',
        'Sign in to keep slipboxes in step across devices. Not available '
            'yet: sync is still being designed. Everything stays on this '
            'computer.',
        OutlinedButton(
          key: const Key('setting-account'),
          onPressed: null,
          child: const Text('Sign in'),
        ),
      ),
      const _Item(
        _Category.general,
        'Version',
        '$appName $appVersion, slipbox format ${Vault.formatVersion}.',
        _Badge(appVersion),
      ),
      _Item(
        _Category.display,
        'Colour theme',
        'Eight dark themes and three light ones, the same in every slipbox. '
            'Note, keyword and tag colours stay as you set them.',
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final t in AppTheme.all)
              _ThemeTile(
                theme: t,
                selected: AppTheme.byId(state.themeId) == t,
                onTap: () => pickTheme(state, t),
              ),
          ],
        ),
        group: 'Theme',
        wide: true,
      ),
      _Item(
        _Category.display,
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
        group: 'Theme',
      ),
      _Item(
        _Category.display,
        'Interface font',
        'Menus, lists, buttons and settings.',
        _ChoiceMenu<String>(
          id: 'setting-font-interface',
          value: state.interfaceFont,
          choices: Fonts.interfaceChoices,
          fontOf: (f) => f,
          onPick: (f) => state.setFonts(interface: f),
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Text font',
        'What you read and write: notes, the editors and link reasons. A '
            'serif reads well at length.',
        _ChoiceMenu<String>(
          id: 'setting-font-text',
          value: state.textFont,
          choices: Fonts.textChoices,
          fontOf: (f) => f,
          onPick: (f) => state.setFonts(text: f),
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Code font',
        'Code, LaTeX while you type it, and the AI slipbox index line.',
        _ChoiceMenu<String>(
          id: 'setting-font-code',
          value: state.codeFont,
          choices: Fonts.codeChoices,
          fontOf: (f) => f,
          onPick: (f) => state.setFonts(code: f),
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Text size',
        'For reading, editing and promoting notes. The interface keeps its '
            'size; Zoom changes everything.',
        _SliderSetting(
          id: 'setting-text-size',
          value: state.readingScale,
          min: AppState.readingScaleMin,
          max: AppState.readingScaleMax,
          divisions: AppState.readingScaleSteps,
          // Note text only, so it can follow the thumb.
          onChanged: state.setReadingScale,
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Text width',
        'How far note text runs across the reading view. Readable keeps '
            'lines to about 70 characters; Full width uses the whole pane.',
        _ChoiceMenu<String>(
          id: 'setting-text-width',
          value: state.textWidth,
          choices: AppState.textWidths,
          onPick: state.setTextWidth,
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Zoom',
        'Makes the whole interface larger or smaller. '
            '${Hotkeys.label(HotkeyAction.zoomIn)} and '
            '${Hotkeys.label(HotkeyAction.zoomOut)} step through it, '
            '${Hotkeys.label(HotkeyAction.zoomReset)} resets.',
        _SliderSetting(
          id: 'setting-zoom',
          value: state.zoom,
          min: AppState.zoomLevels.first,
          max: AppState.zoomLevels.last,
          divisions: AppState.zoomLevels.length - 1,
          // On release: zooming while dragging would rescale the slider
          // under the pointer.
          onChangeEnd: state.setZoom,
        ),
        group: 'Interface',
      ),
      _Item(
        _Category.display,
        'Show vertical toolbar',
        'A strip of actions on the left edge: quick capture, add reference '
            'note, search, graph, guide and settings.',
        Switch(
          key: const Key('setting-ribbon'),
          value: state.showRibbon,
          onChanged: state.setShowRibbon,
        ),
        group: 'Interface',
      ),
      _Item(
        _Category.display,
        'Show line numbers',
        'Numbers beside each line while you write a note, in Live and '
            'Source, matching the lines of the Markdown file.',
        Switch(
          key: const Key('setting-line-numbers'),
          value: state.lineNumbers,
          onChanged: state.setLineNumbers,
        ),
        group: 'Interface',
      ),
      _Item(
        _Category.display,
        'Box around formulas',
        'Formulas on their own line and worked solutions sit in a box, so '
            'they look the same in every note.',
        Switch(
          key: const Key('setting-box-formulas'),
          value: state.boxFormulas,
          onChanged: state.setBoxFormulas,
        ),
        group: 'Fonts',
      ),
      _Item(
        _Category.display,
        'Date format',
        'How dates show in lists, notes and the AI slipbox.',
        _ChoiceMenu<String>(
          id: 'setting-date-format',
          value: Dates.isValid(state.dateFormat)
              ? state.dateFormat
              : Dates.defaultFormat,
          choices: Dates.choices,
          onPick: state.setDateFormat,
        ),
        group: 'Interface',
      ),
      _Item(
        _Category.display,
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
        group: 'Interface',
      ),
      _Item(
        _Category.keywords,
        'Keywords in ${state.vaultName}',
        'Only this slipbox: each slipbox has its own notes and keywords. '
            'Search them, open one to see its notes, click a note to open it.',
        _KeywordsPanel(state: state),
        wide: true,
      ),
      _Item(
        _Category.files,
        'This slipbox',
        '${store == null ? 'In memory only (not saved).' : store.dir.path}\n'
            '${_counts(vault)}',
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
              ', each with its own notes. Switch at the top of the sidebar.',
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
          'Every note as a .md file for Obsidian or any editor, kept up '
              'to date. One-way: edits there are not read back.'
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
      if (store != null)
        _Item(
          _Category.files,
          'Back up',
          'Copies this slipbox (notes, files, Markdown and AI slipbox) to a '
              'dated folder in Documents\\${VaultStore.backupsFolder}. Nothing '
              'here changes.',
          OutlinedButton.icon(
            key: const Key('setting-backup'),
            onPressed: _backUp,
            style: _button,
            icon: const Icon(Icons.backup_outlined, size: 18),
            label: const Text('Back up now'),
          ),
        ),
      ..._aiItems(),
      _Item(
        _Category.hotkeys,
        'Change a shortcut',
        'Click a key and press the new one. Changes apply at once, the same '
            'in every slipbox.',
        OutlinedButton.icon(
          key: const Key('hotkeys-reset-all'),
          onPressed: state.hotkeys.isEmpty ? null : state.resetHotkeys,
          style: _button,
          icon: const Icon(Icons.restart_alt, size: 18),
          label: const Text('Reset all'),
        ),
      ),
      for (final a in HotkeyAction.values)
        _Item(
          _Category.hotkeys,
          a.label,
          Hotkeys.isCustom(a)
              ? 'Default: ${a.defaults.isEmpty ? 'none' : Hotkeys.describe(a.defaults.first)}'
              : '',
          _HotkeyControl(state: state, action: a),
          group: a.group.label,
        ),
      for (final (keys, what) in fixedHotkeys)
        _Item(
          _Category.hotkeys,
          what,
          '',
          _Keycap(keys),
          group: 'Fixed (part of how the editors work)',
        ),
      _Item(_Category.about, appName, '', _AboutHero(state: state), wide: true),
      _Item(
        _Category.about,
        'Guide',
        'How the method works and how to use the app.',
        OutlinedButton.icon(
          key: const Key('about-guide'),
          onPressed: () => showGuide(context, widget.state),
          style: _button,
          icon: const Icon(Icons.help_outline, size: 18),
          label: const Text('Open guide'),
        ),
        group: 'Help',
      ),
      _Item(
        _Category.about,
        'Version details',
        _versionDetails(),
        IconButton(
          key: const Key('about-copy-version'),
          tooltip: 'Copy, for a bug report',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _versionDetails()));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Version details copied.')),
            );
          },
          icon: const Icon(Icons.copy, size: 18),
        ),
        group: 'Help',
      ),
      _Item(
        _Category.about,
        'Your data',
        'Stays on this computer, in folders you choose: plain JSON '
            '(slipbox format ${Vault.formatVersion}) plus a Markdown copy of '
            'every note. No account, no tracking, nothing sent anywhere.',
        const SizedBox.shrink(),
        group: 'Help',
      ),
      _Item(
        _Category.about,
        'Open-source licences',
        '$appName is built with Flutter and open-source packages: Markdown, '
            'math, PDF reading, file pickers and the window frame.',
        OutlinedButton(
          key: const Key('about-licences'),
          onPressed: () => showLicences(context),
          style: _button,
          child: const Text('View licences'),
        ),
        group: 'Help',
      ),
    ];
  }

  static String _versionDetails() =>
      '$appName $appVersion, slipbox format ${Vault.formatVersion}, '
      '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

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
            style: const TextStyle(fontSize: TextSize.ui),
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
      final here = items.where((i) => i.category == _category).toList();
      // One card per group, in order of first appearance.
      final groups = <String?>[];
      for (final i in here) {
        if (!groups.contains(i.group)) groups.add(i.group);
      }
      content = [
        Text(_category.label, style: TextStyles.pageTitle),
        const SizedBox(height: 16),
        for (final g in groups) ...[
          if (g != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(g, style: TextStyles.groupLabel),
            ),
          _Card(items: here.where((i) => i.group == g).toList()),
          const SizedBox(height: 20),
        ],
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
          VerticalDivider(width: 1, thickness: 1, color: Palette.line),
          Expanded(
            child: ListView(
              // Each category opens at its top, not where the last one
              // was scrolled to.
              key: ValueKey(q.isEmpty ? _category : 'search'),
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
      borderRadius: BorderRadius.circular(Radii.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.medium),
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
                    fontSize: TextSize.ui,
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
      borderRadius: BorderRadius.circular(Radii.large),
      border: Border.all(color: Palette.line),
    ),
    child: Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Divider(height: 1, color: Palette.line),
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
            fontSize: TextSize.large,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (item.description.isNotEmpty) ...[
          const SizedBox(height: 3),
          SelectableText(item.description, style: TextStyles.body),
        ],
      ],
    );
    if (item.wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [text, const SizedBox(height: 12), item.control],
        ),
      );
    }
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

/// The About card: the mark, name, version, and the pipeline the app keeps.
class _AboutHero extends StatelessWidget {
  const _AboutHero({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    const steps = ['Capture', 'Process', 'Read', 'Promote', 'Link', 'Write'];
    return Column(
      key: const Key('about-hero'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Palette.surface,
                borderRadius: BorderRadius.circular(Radii.large),
                border: Border.all(color: Palette.line),
              ),
              child: BrandMark(size: 38, fill: Palette.surface),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appName,
                    style: TextStyles.pageTitle.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Version $appVersion',
                    key: const Key('about-version'),
                    style: TextStyles.meta,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'A slipbox that keeps the method: capture fast, empty the inbox, '
          'write literature notes in your own words, and promote ideas to '
          'permanent notes linked with reasons.',
          style: TextStyles.body.copyWith(
            color: Palette.text,
            fontSize: TextSize.ui,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) Icon(Icons.east, size: 13, color: Palette.faint),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Palette.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  steps[i],
                  maxLines: 1,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.meta,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// One changeable shortcut: its key (click to record a new one) and, once
/// changed, a button back to the default.
class _HotkeyControl extends StatelessWidget {
  const _HotkeyControl({required this.state, required this.action});

  final AppState state;
  final HotkeyAction action;

  @override
  Widget build(BuildContext context) {
    final none = Hotkeys.of(action).isEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (Hotkeys.isCustom(action))
          IconButton(
            key: Key('hotkey-default-${action.name}'),
            tooltip: 'Back to the default',
            onPressed: () => state.setHotkey(action.name, null),
            icon: const Icon(Icons.undo, size: 17),
          ),
        Tooltip(
          message: 'Click, then press the new keys',
          child: InkWell(
            key: Key('hotkey-${action.name}'),
            borderRadius: BorderRadius.circular(Radii.small),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => _RecordHotkeyDialog(state: state, action: action),
            ),
            child: none
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.small),
                      border: Border.all(color: Palette.line),
                    ),
                    child: Text(
                      'Set key',
                      style: TextStyle(
                        color: Palette.faint,
                        fontSize: TextSize.meta,
                      ),
                    ),
                  )
                : _Keycap(Hotkeys.label(action)),
          ),
        ),
      ],
    );
  }
}

/// Records a new shortcut: press the keys, see what they are and whether
/// another action has them, then save. Esc cancels.
class _RecordHotkeyDialog extends StatefulWidget {
  const _RecordHotkeyDialog({required this.state, required this.action});

  final AppState state;
  final HotkeyAction action;

  @override
  State<_RecordHotkeyDialog> createState() => _RecordHotkeyDialogState();
}

class _RecordHotkeyDialogState extends State<_RecordHotkeyDialog> {
  SingleActivator? _keys;

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.handled;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
      return KeyEventResult.handled;
    }
    if (Hotkeys.isModifier(k)) return KeyEventResult.handled;
    final hw = HardwareKeyboard.instance;
    setState(
      () => _keys = SingleActivator(
        k,
        control: hw.isControlPressed,
        alt: hw.isAltPressed,
        shift: hw.isShiftPressed,
        meta: hw.isMetaPressed,
      ),
    );
    return KeyEventResult.handled;
  }

  void _save() {
    final keys = _keys!;
    final taken = Hotkeys.usedBy(keys, except: widget.action);
    widget.state.setHotkey(
      widget.action.name,
      Hotkeys.encode(keys),
      clear: taken?.name,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final keys = _keys;
    final problem = keys == null ? null : Hotkeys.problem(keys);
    final taken = keys == null || problem != null
        ? null
        : Hotkeys.usedBy(keys, except: widget.action);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: AlertDialog(
        key: const Key('hotkey-dialog'),
        backgroundColor: Palette.paper,
        title: Text(widget.action.label, style: TextStyles.pageTitle),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Press the keys you want. Esc cancels.',
                style: TextStyles.body,
              ),
              const SizedBox(height: 16),
              Container(
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Palette.surface,
                  borderRadius: BorderRadius.circular(Radii.medium),
                  border: Border.all(
                    color: keys == null ? Palette.line : Palette.accent,
                  ),
                ),
                child: Text(
                  keys == null
                      ? 'Now: ${Hotkeys.label(widget.action)}'
                      : Hotkeys.describe(keys),
                  key: const Key('hotkey-recorded'),
                  style: TextStyle(
                    color: keys == null ? Palette.faint : Palette.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (problem != null)
                Text(
                  problem,
                  key: const Key('hotkey-problem'),
                  style: TextStyle(
                    color: Palette.danger,
                    fontSize: TextSize.meta,
                  ),
                )
              else if (taken != null)
                Text(
                  'Used by "${taken.label}". Saving moves it here and leaves '
                  'that one without a key.',
                  key: const Key('hotkey-taken'),
                  style: TextStyle(
                    color: Palette.warning,
                    fontSize: TextSize.meta,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('hotkey-dialog-none'),
            onPressed: () {
              widget.state.setHotkey(widget.action.name, '');
              Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: Palette.muted),
            child: const Text('No key'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: Palette.muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('hotkey-dialog-save'),
            onPressed: keys == null || problem != null ? null : _save,
            child: const Text('Save'),
          ),
        ],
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
      borderRadius: BorderRadius.circular(Radii.small),
      border: Border.all(color: Palette.line),
    ),
    child: Text(
      keys,
      style: TextStyle(color: Palette.text, fontSize: TextSize.meta),
    ),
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
              borderRadius: BorderRadius.circular(Radii.large),
              clipBehavior: Clip.antiAlias,
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.large),
                  border: Border.all(color: Palette.line),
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
                              'Settings - ${state.vaultName} - $appName',
                              style: TextStyle(
                                color: Palette.muted,
                                fontSize: TextSize.meta,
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
                    Divider(height: 1, color: Palette.line),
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

/// Switches to [next]. A theme built around its own fonts (Terminal) sets
/// them, in plain view in the font settings; leaving it puts the defaults
/// back, unless the fonts were changed while it was on.
@visibleForTesting
void pickTheme(AppState state, AppTheme next) {
  final had = AppTheme.byId(state.themeId).fonts;
  if (had != null &&
      next.fonts == null &&
      state.interfaceFont == had.$1 &&
      state.textFont == had.$2) {
    state.setFonts(interface: '', text: Fonts.defaultText);
  }
  state.setTheme(next.id);
  if (next.fonts case (final interface, final text)) {
    state.setFonts(interface: interface, text: text);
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
        borderRadius: BorderRadius.circular(Radii.medium),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 38,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.medium),
                border: Border.all(
                  color: selected ? Palette.accent : Palette.line,
                  width: selected ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.small),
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
                fontSize: TextSize.tiny,
                color: selected ? Palette.text : Palette.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every installed command, for the Claude Code settings rows.
final _skillList = skillNames.map((n) => '/$n').join(', ');

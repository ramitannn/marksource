import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

/// Preferences, the vault's location, and the keyboard shortcuts. Every
/// change applies and saves at once; there is no Save button.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  static const _shortcuts = [
    ('Ctrl+N', 'Capture a thought'),
    ('Ctrl+Enter', 'Save the capture'),
    ('Ctrl+K', 'Search (#word for keywords)'),
    ('Ctrl+G', 'Graph'),
    ('Ctrl+,', 'Settings'),
    ('Ctrl+\\', 'Fold or open the sidebar'),
    ('Ctrl+E', 'Edit the open note'),
    ('Ctrl+S', 'Save the edit'),
    ('Esc', 'Cancel the edit'),
    ('Ctrl+B / Ctrl+I', 'Bold / italic while editing'),
  ];

  static const _startLabels = {
    Section.capture: 'Capture',
    Section.inbox: 'Inbox',
    Section.notes: 'Notes',
    Section.graph: 'Graph',
  };

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    final store = state.store;
    final segmentStyle = SegmentedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: 12.5),
      selectedBackgroundColor: Palette.selected,
      selectedForegroundColor: Palette.text,
      foregroundColor: Palette.muted,
      side: const BorderSide(color: Palette.border),
    );
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: Palette.text,
      side: const BorderSide(color: Palette.border),
      visualDensity: VisualDensity.compact,
    );

    return ListView(
      children: [
        const PageHeader(
          title: 'Settings',
          subtitle: 'Changes apply and save straight away.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Group('Reading'),
                  _Row(
                    label: 'Text size',
                    help: 'For reading, editing and promoting notes.',
                    child: SegmentedButton<double>(
                      key: const Key('setting-text-size'),
                      showSelectedIcon: false,
                      style: segmentStyle,
                      segments: [
                        for (final (v, name) in AppState.readingScales)
                          ButtonSegment(value: v, label: Text(name)),
                      ],
                      selected: {state.readingScale},
                      onSelectionChanged: (s) => state.setReadingScale(s.first),
                    ),
                  ),
                  const _Group('Start'),
                  _Row(
                    label: 'Open on launch',
                    help: 'Capture keeps new thoughts one keystroke away.',
                    child: SegmentedButton<Section>(
                      key: const Key('setting-start'),
                      showSelectedIcon: false,
                      style: segmentStyle,
                      segments: [
                        for (final s in AppState.startSections)
                          ButtonSegment(
                            value: s,
                            label: Text(_startLabels[s]!),
                          ),
                      ],
                      selected: {state.startSection},
                      onSelectionChanged: (s) => state.setStartSection(s.first),
                    ),
                  ),
                  const _Group('Layout'),
                  _Row(
                    label: 'Pane sizes',
                    help:
                        'Sizes, folded sidebar, hidden list and graph '
                        'filters are remembered between runs.',
                    child: OutlinedButton.icon(
                      key: const Key('setting-reset-layout'),
                      onPressed: state.resetLayout,
                      style: buttonStyle,
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('Reset layout'),
                    ),
                  ),
                  const _Group('Vault'),
                  _Row(
                    label: state.vaultName,
                    help: _counts(vault),
                    child: store == null
                        ? const Text(
                            'In memory only (not saved).',
                            style: TextStyles.body,
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SelectableText(
                                store.dir.path,
                                style: TextStyles.body,
                              ),
                              const SizedBox(height: 8),
                              if (state.files.canOpenExternally)
                                OutlinedButton.icon(
                                  key: const Key('setting-open-folder'),
                                  onPressed: () =>
                                      state.files.open(store.dir.path),
                                  style: buttonStyle,
                                  icon: const Icon(
                                    Icons.folder_open_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Open folder'),
                                ),
                              const SizedBox(height: 8),
                              const Text(
                                'vault.json holds every note in an open '
                                'format; vault.json.bak is the version '
                                'before the last save; files/ holds PDFs '
                                'and images.',
                                style: TextStyles.meta,
                              ),
                            ],
                          ),
                  ),
                  const _Group('Keyboard shortcuts'),
                  const SizedBox(height: 4),
                  for (final (keys, what) in _shortcuts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 150,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _Keycap(keys),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              what,
                              style: const TextStyle(
                                color: Palette.text,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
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
    return '$permanent permanent, $literature literature, $sources sources, '
        '$fleeting fleeting; ${v.links.length} links.';
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Text(text, style: TextStyles.groupLabel.copyWith(fontSize: 13)),
  );
}

/// Label and help on the left, control on the right; stacks when narrow.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.help, required this.child});

  final String label;
  final String help;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Palette.text,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 3),
        Text(help, style: TextStyles.body),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 560
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 220, child: text),
                const SizedBox(width: 24),
                Expanded(
                  child: Align(alignment: Alignment.centerLeft, child: child),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 10), child],
            ),
    );
  }
}

class _Keycap extends StatelessWidget {
  const _Keycap(this.keys);

  final String keys;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: Palette.border),
    ),
    child: Text(
      keys,
      style: const TextStyle(
        color: Palette.text,
        fontSize: 12,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

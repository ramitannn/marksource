import 'package:flutter/foundation.dart';
import 'package:marksource/ui/theme/brand.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/version.dart';
import 'package:material_ui/material_ui.dart';

/// The open-source licences, in the app's own look: a window like Settings
/// (title bar, close button, Esc), packages on the left with a search box,
/// the chosen package's licences on the right. Replaces Flutter's
/// `showLicensePage`, which ignored the theme and re-flowed licence files
/// written with hard line breaks into ragged paragraphs: here each text is
/// shown as written, in the code font.
Future<void> showLicences(BuildContext context) => showDialog<void>(
  context: context,
  barrierColor: Palette.scrim,
  builder: (_) => const LicencesWindow(),
);

/// Licences grouped by package, package names sorted ignoring case.
Future<List<(String, List<LicenseEntry>)>> loadLicences() async {
  final byPackage = <String, List<LicenseEntry>>{};
  await for (final entry in LicenseRegistry.licenses) {
    for (final p in entry.packages) {
      (byPackage[p] ??= []).add(entry);
    }
  }
  final names = byPackage.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final n in names) (n, byPackage[n]!)];
}

/// The text of one licence, laid out as its file was: entries registered
/// with line breaks keep them; others are rebuilt from their paragraphs.
String licenceText(LicenseEntry entry) {
  if (entry is LicenseEntryWithLineBreaks) return entry.text.trimRight();
  return [
    for (final p in entry.paragraphs)
      p.indent == LicenseParagraph.centeredIndent
          ? p.text
          : '${'    ' * p.indent}${p.text}',
  ].join('\n\n');
}

class LicencesWindow extends StatefulWidget {
  const LicencesWindow({super.key});

  @override
  State<LicencesWindow> createState() => _LicencesWindowState();
}

class _LicencesWindowState extends State<LicencesWindow> {
  late final Future<List<(String, List<LicenseEntry>)>> _licences =
      loadLicences();
  final _search = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final width = (c.maxWidth - 48).clamp(320.0, 1040.0);
      final height = (c.maxHeight - 48).clamp(320.0, 760.0);
      return Center(
        child: Material(
          key: const Key('licences-window'),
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
                _titleBar(context),
                Divider(height: 1, color: Palette.line),
                Expanded(
                  child: FutureBuilder(
                    future: _licences,
                    builder: (context, snap) {
                      final all = snap.data;
                      if (all == null) {
                        return Center(
                          child: Text(
                            'Loading licences...',
                            style: TextStyles.body,
                          ),
                        );
                      }
                      return _body(all, width);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _titleBar(BuildContext context) => Container(
    height: 38,
    color: Palette.rail,
    child: Stack(
      children: [
        Center(
          child: Text(
            'Open-source licences - $appName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
            key: const Key('licences-close'),
            tooltip: 'Close (Esc)',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 18),
          ),
        ),
      ],
    ),
  );

  Widget _body(List<(String, List<LicenseEntry>)> all, double width) {
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if (q.isEmpty || p.$1.toLowerCase().contains(q)) p,
    ];
    final selected = all
        .where((p) => p.$1 == (_selected ?? all.firstOrNull?.$1))
        .firstOrNull;
    final listWidth = (width * 0.3).clamp(180.0, 280.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: listWidth,
          color: Palette.rail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                child: Row(
                  children: [
                    BrandMark(size: 28, fill: Palette.rail),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyles.pageTitle.copyWith(
                              fontSize: TextSize.lead,
                            ),
                          ),
                          Text(
                            'Version $appVersion',
                            maxLines: 1,
                            style: TextStyles.body.copyWith(
                              color: Palette.faint,
                              fontSize: TextSize.meta,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Built with Flutter and ${all.length} open-source '
                  'packages.',
                  style: TextStyles.body.copyWith(
                    color: Palette.muted,
                    fontSize: TextSize.meta,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: TextField(
                  key: const Key('licences-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: TextStyles.body,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search packages',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 32,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No package matches.',
                          style: TextStyles.body.copyWith(color: Palette.faint),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 12),
                        itemCount: shown.length,
                        itemExtent: 44,
                        itemBuilder: (context, i) {
                          final (name, entries) = shown[i];
                          return _PackageRow(
                            name: name,
                            count: entries.length,
                            selected: name == selected?.$1,
                            onTap: () => setState(() => _selected = name),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: Palette.line),
        Expanded(
          child: selected == null
              ? const SizedBox.shrink()
              : _LicenceDetail(
                  key: ValueKey(selected.$1),
                  name: selected.$1,
                  entries: selected.$2,
                ),
        ),
      ],
    );
  }
}

class _PackageRow extends StatefulWidget {
  const _PackageRow({
    required this.name,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PackageRow> createState() => _PackageRowState();
}

class _PackageRowState extends State<_PackageRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      key: Key('licence-${widget.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: widget.selected
              ? Palette.selected
              : _hover
              ? Palette.hover
              : null,
          borderRadius: BorderRadius.circular(Radii.medium),
        ),
        child: Row(
          children: [
            // The accent bar of an open row, as in the inbox.
            Container(
              width: 3,
              height: 22,
              decoration: BoxDecoration(
                color: widget.selected ? Palette.accent : null,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.body.copyWith(
                  color: widget.selected ? Palette.text : Palette.muted,
                  fontWeight: widget.selected ? FontWeight.w600 : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6, right: 10),
              child: Text(
                '${widget.count}',
                style: TextStyles.body.copyWith(
                  color: Palette.faint,
                  fontSize: TextSize.meta,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LicenceDetail extends StatelessWidget {
  const _LicenceDetail({super.key, required this.name, required this.entries});

  final String name;
  final List<LicenseEntry> entries;

  @override
  Widget build(BuildContext context) {
    final mono = TextStyle(
      fontFamily: TextStyles.mono,
      fontFamilyFallback: TextStyles.monoFallback,
      fontSize: TextSize.meta,
      height: 1.5,
      color: Palette.text,
    );
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
        children: [
          Text(
            name,
            key: const Key('licence-title'),
            style: TextStyles.pageTitle,
          ),
          const SizedBox(height: 4),
          Text(
            entries.length == 1 ? '1 licence' : '${entries.length} licences',
            style: TextStyles.body.copyWith(color: Palette.faint),
          ),
          const SizedBox(height: 18),
          for (final e in entries)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Palette.paper,
                borderRadius: BorderRadius.circular(Radii.medium),
                border: Border.all(color: Palette.line),
              ),
              child: SingleChildScrollView(
                // Long lines scroll sideways rather than re-flow.
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Text(licenceText(e), style: mono),
              ),
            ),
        ],
      ),
    );
  }
}

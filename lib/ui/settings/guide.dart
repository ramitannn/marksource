import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/platform/claude_skill.dart'
    show SkillHelp, skillHelp;
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/settings/tour.dart';
import 'package:marksource/ui/theme/ai_mark.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One topic of the guide: short paragraphs (`{action}` names that
/// action's key), the list group it sits in, and where "Go there" leads.
class GuideTopic {
  const GuideTopic({
    required this.title,
    required this.icon,
    required this.group,
    this.text = const [],
    this.go,
    this.goLabel,
    this.commands = false,
  });

  final String title;
  final IconData icon;
  final String group;
  final List<String> text;

  /// The section "Go there" opens, labelled [goLabel].
  final Section? go;
  final String? goLabel;

  /// Shows the Claude Code commands as cards after [text].
  final bool commands;
}

const _method = 'The method';
const _app = 'Using the app';

/// How to use the app, in the order the method runs: capture, process,
/// read, promote, link and find; then the app itself and Claude Code.
const List<GuideTopic> guideTopics = [
  GuideTopic(
    title: 'The idea',
    icon: Icons.lightbulb_outline,
    group: _method,
    text: [
      'A slipbox holds one idea per note, written in your own words and '
          'linked to other notes with a reason. Over time the links, not '
          'folders, become the structure you think and write with.',
      'The app keeps you to the method. Notes move through a pipeline: '
          'fleeting, then literature, then permanent. Each step asks a '
          'little more of you, and that friction is what turns reading into '
          'your own thinking.',
    ],
  ),
  GuideTopic(
    title: 'Capture',
    icon: Icons.bolt,
    group: _method,
    go: Section.capture,
    goLabel: 'Open Capture',
    text: [
      'Press {quickCapture} anywhere (or the bolt in the title bar) and type '
          'the thought. Enter saves it to the inbox and clears the box for '
          'the next one. Nothing is required: no title, no keywords.',
      'For a longer thought, open Capture in the sidebar. Type / for '
          'headings, lists, formulas, tables and figures, and #word to add a '
          'keyword. {saveCapture} saves it.',
    ],
  ),
  GuideTopic(
    title: 'Process the inbox',
    icon: Icons.inbox_outlined,
    group: _method,
    go: Section.inbox,
    goLabel: 'Open the inbox',
    text: [
      'Fleeting notes wait in the Inbox, oldest first. Work through it '
          'regularly: each note is either promoted into a permanent note or '
          'discarded. Ages turn amber after a week, as a nudge.',
      'Process inbox on the start screen opens the oldest note. Hover a row '
          'to Promote or Discard it.',
    ],
  ),
  GuideTopic(
    title: 'Reading sources',
    icon: Icons.menu_book_outlined,
    group: _method,
    go: Section.sources,
    goLabel: 'Open reference notes',
    text: [
      'Add a reference note for each book or article ({addReference}): '
          'author, title, year and a citation key, optionally with its PDF, '
          'which opens in the built-in reader.',
      'From a reference note, write literature notes: short, in your own '
          'words, about what the source says. A literature note always '
          'cites its source, so you can find your way back.',
    ],
  ),
  GuideTopic(
    title: 'Promote to permanent',
    icon: Icons.north_east,
    group: _method,
    go: Section.inbox,
    goLabel: 'Open the inbox',
    text: [
      'Promote shows the original beside a blank page. Rewrite the idea so '
          'it stands on its own, in full sentences. The original stays as it '
          'was.',
      'Save stays blocked until the note links to at least one other note, '
          'with a reason for each link ("contradicts", "an example of"). '
          'That is deliberate: an idea that connects to nothing is easy to '
          'lose. Only the very first permanent note may be saved alone.',
    ],
  ),
  GuideTopic(
    title: 'Links and search',
    icon: Icons.link,
    group: _method,
    go: Section.search,
    goLabel: 'Open Search',
    text: [
      'Every note can link to any other, always with a reason. Links and '
          'backlinks sit under the note text. Inline links come from / then '
          'Link note.',
      'Choose keywords for when you will want the note again, not for what '
          'it is about. Click a keyword to see every note with it. {search} '
          'searches everything; #word searches keywords.',
      'The graph ({graph}) shows clusters and gaps. Use it to look around, '
          'not to navigate.',
    ],
  ),
  GuideTopic(
    title: 'Writing and editing',
    icon: Icons.edit_outlined,
    group: _app,
    text: [
      'Editors format as you type. Select text for bold, italic, formulas '
          'and links. Type / for everything else. {toggleSource} switches to '
          'the plain Markdown source and back.',
      r'Math is LaTeX: $x^2$ inline, $$...$$ on its own line. {editNote} edits '
          'the open note, {save} saves, Esc cancels.',
    ],
  ),
  GuideTopic(
    title: 'Slipboxes and files',
    icon: Icons.folder_outlined,
    group: _app,
    go: Section.folders,
    goLabel: 'Open Folders',
    text: [
      'Each slipbox is a folder: its notes, files and a Markdown copy of '
          'every note in Notes/, readable in any editor. Switch or create '
          'slipboxes from the name at the top of the sidebar.',
      'Theme and layout are the same in every slipbox. Folders organise '
          'notes but carry no meaning; links and keywords do. Drag notes onto '
          'a folder to move them.',
    ],
  ),
  GuideTopic(
    title: 'AI slipbox',
    icon: aiSlipboxIcon,
    group: _app,
    go: Section.ai,
    goLabel: 'Open the AI slipbox',
    text: [
      'The AI slipbox is separate from your notes: short entries Claude '
          'reads when it helps, each with a one-line "when to use". Claude '
          'reads only the index first, so entries stay cheap.',
      'Install the Claude Code commands in Settings > AI slipbox (one '
          'click), then restart Claude Code. Suggestions from Claude appear '
          'at the top of the AI slipbox to accept or discard.',
    ],
  ),
  GuideTopic(
    title: 'Claude commands',
    icon: Icons.terminal,
    group: _app,
    commands: true,
    text: [
      'Type these in Claude Code once they are installed. Claude changes '
          'your notes only through files Marksource checks. It adds fleeting '
          'and reference notes, and drafts literature and permanent notes '
          'for you to review and save (top of the Inbox). Other changes wait '
          'for your approval; old versions are kept in Capture/done.',
    ],
  ),
];

/// Replaces `{actionName}` with that action's current key, so the guide
/// names the keys the user set (Settings > Hotkeys).
String withHotkeys(String text) => text.replaceAllMapped(
  RegExp(r'\{(\w+)\}'),
  (m) => switch (HotkeyAction.values.where((a) => a.name == m[1]).firstOrNull) {
    final a? => Hotkeys.label(a),
    null => m[0]!,
  },
);

/// [text] with each `{actionName}` drawn as a key chip.
InlineSpan _withKeyChips(String text, TextStyle style) {
  final spans = <InlineSpan>[];
  var at = 0;
  for (final m in RegExp(r'\{(\w+)\}').allMatches(text)) {
    final a = HotkeyAction.values.where((a) => a.name == m[1]).firstOrNull;
    if (a == null) continue;
    spans.add(TextSpan(text: text.substring(at, m.start)));
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: _KeyChip(Hotkeys.label(a)),
      ),
    );
    at = m.end;
  }
  spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: spans);
}

/// The guide as a dialog: Show me around and the topics on the left, the
/// chosen topic on the right, with Back and Next (or the arrow keys).
Future<void> showGuide(BuildContext context, AppState state) =>
    showDialog<void>(
      context: context,
      builder: (_) => GuideDialog(state: state),
    );

class GuideDialog extends StatefulWidget {
  const GuideDialog({super.key, required this.state});

  final AppState state;

  @override
  State<GuideDialog> createState() => _GuideDialogState();
}

class _GuideDialogState extends State<GuideDialog> {
  int _at = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(int i) {
    setState(() => _at = i.clamp(0, guideTopics.length - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _go(_at + 1);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _go(_at - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _tour() {
    final overlay = Overlay.of(context);
    Navigator.pop(context);
    startTour(overlay, widget.state);
  }

  void _goThere(Section s) {
    Navigator.pop(context);
    widget.state.closeSettings();
    widget.state.select(s);
  }

  @override
  Widget build(BuildContext context) {
    final topic = guideTopics[_at];
    final last = _at == guideTopics.length - 1;
    final body = TextStyles.reading;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Dialog(
        key: const Key('guide'),
        backgroundColor: Palette.paper,
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820, maxHeight: 560),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 236, child: _topicList()),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(topic),
                    Expanded(
                      child: ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(28, 14, 28, 16),
                        children: [
                          for (final p in topic.text)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Text.rich(_withKeyChips(p, body)),
                            ),
                          if (topic.commands)
                            for (final h in skillHelp) _CommandCard(h),
                        ],
                      ),
                    ),
                    _footer(last),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topicList() {
    String? group;
    return Material(
      color: Palette.surface,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Material(
              color: Palette.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.medium),
              child: ListTile(
                key: const Key('guide-tour'),
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.medium),
                ),
                iconColor: Palette.accent,
                textColor: Palette.accent,
                leading: const Icon(Icons.ads_click, size: 18),
                minLeadingWidth: 20,
                title: const Text(
                  'Show me around',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'A tour of where to click',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.muted,
                    fontSize: TextSize.meta,
                  ),
                ),
                onTap: _tour,
              ),
            ),
          ),
          for (var i = 0; i < guideTopics.length; i++) ...[
            if (guideTopics[i].group != group)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                child: Text(
                  group = guideTopics[i].group,
                  style: TextStyles.groupLabel,
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListTile(
                key: Key('guide-topic-$i'),
                dense: true,
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.medium),
                ),
                selected: i == _at,
                selectedTileColor: Palette.selected,
                selectedColor: Palette.text,
                leading: sectionGlyph(guideTopics[i].icon, size: 18),
                minLeadingWidth: 20,
                title: Text(
                  guideTopics[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _go(i),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _header(GuideTopic topic) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 18, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Palette.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(Radii.large),
              ),
              child: sectionGlyph(topic.icon, size: 20, color: Palette.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    topic.group,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.meta,
                  ),
                  Text(
                    topic.title,
                    key: const Key('guide-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.pageTitle,
                  ),
                ],
              ),
            ),
            if (topic.go != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: OutlinedButton.icon(
                  key: const Key('guide-go'),
                  onPressed: () => _goThere(topic.go!),
                  icon: const Icon(Icons.arrow_forward, size: 16),
                  label: Text(
                    topic.goLabel ?? 'Go there',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              key: const Key('guide-progress'),
              value: (_at + 1) / guideTopics.length,
              minHeight: 3,
              color: Palette.accent,
              backgroundColor: Palette.line,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _footer(bool last) {
    final next = last ? null : guideTopics[_at + 1];
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Palette.line)),
      ),
      child: Row(
        children: [
          Text(
            '${_at + 1} of ${guideTopics.length}',
            maxLines: 1,
            style: TextStyles.meta,
          ),
          const Spacer(),
          if (_at > 0)
            TextButton(
              key: const Key('guide-back'),
              onPressed: () => _go(_at - 1),
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('Back'),
            ),
          const SizedBox(width: 8),
          Flexible(
            child: FilledButton(
              key: const Key('guide-next'),
              onPressed: last
                  ? () => Navigator.pop(context)
                  : () => _go(_at + 1),
              child: Text(
                next == null ? 'Done' : 'Next: ${next.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One Claude Code command in the guide: name, where it works, what it
/// does, and an example to copy.
class _CommandCard extends StatelessWidget {
  const _CommandCard(this.h);

  final SkillHelp h;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('guide-command-${h.name}'),
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(Radii.medium),
      border: Border.all(color: Palette.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '/${h.name}',
              style: TextStyle(
                fontFamily: TextStyles.mono,
                color: Palette.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.small),
                border: Border.all(color: Palette.line),
              ),
              child: Text(h.area, style: TextStyles.meta),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(h.does, style: TextStyles.body),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: Palette.paper,
                  borderRadius: BorderRadius.circular(Radii.small),
                ),
                child: Text(
                  h.example,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: TextStyles.mono,
                    fontSize: TextSize.meta,
                  ),
                ),
              ),
            ),
            IconButton(
              key: Key('guide-copy-${h.name}'),
              tooltip: 'Copy the example',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy_outlined, size: 16, color: Palette.muted),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: h.example)),
            ),
          ],
        ),
      ],
    ),
  );
}

class _KeyChip extends StatelessWidget {
  const _KeyChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 2),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(Radii.small),
      border: Border.all(color: Palette.line),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontFamily: TextStyles.mono,
        fontSize: TextSize.meta,
        color: Palette.text,
      ),
    ),
  );
}

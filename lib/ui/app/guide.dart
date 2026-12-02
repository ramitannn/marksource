import 'package:marksource/platform/claude_skill.dart' show skillName;
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One topic of the guide: a title and short paragraphs. Shortcuts are
/// written into the text so the guide reads on its own.
typedef GuideTopic = ({String title, IconData icon, List<String> text});

/// How to use the app, in the order the method runs: capture, process,
/// read, promote, link, find, write.
const List<GuideTopic> guideTopics = [
  (
    title: 'The idea',
    icon: Icons.lightbulb_outline,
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
  (
    title: 'Capture',
    icon: Icons.bolt,
    text: [
      'Press {quickCapture} anywhere (or the bolt in the title bar) and type the '
          'thought. Enter saves it to the inbox and clears the box for the '
          'next one. Nothing is required: no title, no keywords.',
      'For a longer thought, open Capture in the sidebar. Type / for '
          'headings, lists, formulas, tables and figures, and #word to add a '
          'keyword.',
    ],
  ),
  (
    title: 'Process the inbox',
    icon: Icons.inbox_outlined,
    text: [
      'Fleeting notes wait in the Inbox, oldest first. Work through it '
          'regularly: each note is either promoted into a permanent note or '
          'discarded. Ages turn amber after a week, as a nudge.',
      'Process inbox on the start screen opens the oldest note. Hover a row '
          'to Promote or Discard it.',
    ],
  ),
  (
    title: 'Sources and literature notes',
    icon: Icons.menu_book_outlined,
    text: [
      'Add a reference note for each book or article ({addReference}): '
          'author, title, year and a citation key, optionally with its PDF, '
          'which opens in the built-in reader.',
      'From a reference note, write literature notes: short, in your own '
          'words, about what the source says. A literature note always '
          'cites its source, so you can find your way back.',
    ],
  ),
  (
    title: 'Promote to permanent',
    icon: Icons.north_east,
    text: [
      'Promote shows the original beside a blank page. Rewrite the idea '
          'so it stands on its own, in full sentences. The original stays '
          'as it was.',
      'Save stays blocked until the note links to at least one other note, '
          'with a reason for each link ("contradicts", "an example of"). '
          'That is deliberate: an idea that connects to nothing is easy to '
          'lose. Only the very first permanent note may be saved alone.',
    ],
  ),
  (
    title: 'Links, keywords and search',
    icon: Icons.link,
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
  (
    title: 'Writing and editing',
    icon: Icons.edit_outlined,
    text: [
      'Editors format as you type. Select text for bold, italic, formulas '
          'and links. Type / for everything else. {toggleSource} switches to the '
          'plain Markdown source and back.',
      r'Math is LaTeX: $x^2$ inline, $$...$$ on its own line. {editNote} edits '
          'the open note, {save} saves, Esc cancels.',
    ],
  ),
  (
    title: 'Slipboxes and files',
    icon: Icons.folder_outlined,
    text: [
      'Each slipbox is a folder: its notes, files and a Markdown copy of '
          'every note in Notes/, readable in any editor. Switch or create '
          'slipboxes from the name at the top of the sidebar.',
      'Theme and layout are the same in every slipbox. Folders organise '
          'notes but carry no meaning; links and keywords do.',
    ],
  ),
  (
    title: 'AI slipbox',
    icon: Icons.auto_awesome,
    text: [
      'The AI slipbox is separate from your notes: short entries Claude '
          'reads when it helps, each with a one-line "when to use". Claude '
          'reads only the index first, so entries stay cheap.',
      'Install the Claude Code skill in Settings > AI slipbox, then ask '
          '/$skillName followed by your question.',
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

/// The guide as a dialog: topics on the left, the chosen one on the right,
/// with Back and Next to read it in order.
Future<void> showGuide(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const GuideDialog());

class GuideDialog extends StatefulWidget {
  const GuideDialog({super.key});

  @override
  State<GuideDialog> createState() => _GuideDialogState();
}

class _GuideDialogState extends State<GuideDialog> {
  int _at = 0;

  void _go(int i) => setState(() => _at = i.clamp(0, guideTopics.length - 1));

  @override
  Widget build(BuildContext context) {
    final topic = guideTopics[_at];
    final last = _at == guideTopics.length - 1;
    return Dialog(
      key: const Key('guide'),
      backgroundColor: Palette.paper,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 520),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A Material, not a coloured box, so the tiles' selection and
            // hover show.
            SizedBox(
              width: 220,
              child: Material(
                color: Palette.surface,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Text('Guide', style: TextStyles.groupLabel),
                    ),
                    for (var i = 0; i < guideTopics.length; i++)
                      ListTile(
                        key: Key('guide-topic-$i'),
                        dense: true,
                        selected: i == _at,
                        selectedTileColor: Palette.selected,
                        selectedColor: Palette.text,
                        leading: Icon(guideTopics[i].icon, size: 18),
                        title: Text(
                          guideTopics[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _go(i),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 18, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            topic.title,
                            key: const Key('guide-title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyles.pageTitle,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(28, 10, 28, 16),
                      children: [
                        for (final p in topic.text)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(
                              withHotkeys(p),
                              style: TextStyles.reading,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Row(
                      children: [
                        Text(
                          '${_at + 1} of ${guideTopics.length}',
                          style: TextStyles.meta,
                        ),
                        const Spacer(),
                        if (_at > 0)
                          TextButton(
                            key: const Key('guide-back'),
                            onPressed: () => _go(_at - 1),
                            style: TextButton.styleFrom(
                              foregroundColor: Palette.muted,
                            ),
                            child: const Text('Back'),
                          ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('guide-next'),
                          onPressed: last
                              ? () => Navigator.pop(context)
                              : () => _go(_at + 1),
                          child: Text(last ? 'Done' : 'Next'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

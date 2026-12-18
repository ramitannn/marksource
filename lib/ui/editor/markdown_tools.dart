import 'dart:io' show FileSystemException;

import 'package:marksource/app_state.dart';
import 'package:marksource/core/md_table.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/editor/math.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/notes/note_dialogs.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps the selection in [left]/[right] (e.g. `**bold**`). With no
/// selection, inserts the pair and puts the cursor between them.
void wrapSelection(TextEditingController c, String left, [String? right]) {
  final r = right ?? left;
  final v = c.value;
  final text = v.text;
  final start = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final selected = text.substring(start, end);
  c.value = TextEditingValue(
    text: text.replaceRange(start, end, '$left$selected$r'),
    selection: selected.isEmpty
        ? TextSelection.collapsed(offset: start + left.length)
        : TextSelection(
            baseOffset: start + left.length,
            extentOffset: end + left.length,
          ),
  );
}

/// Toggles [prefix] (e.g. `- `, `> `) on every line touched by the
/// selection.
void prefixLines(TextEditingController c, String prefix) {
  final v = c.value;
  final text = v.text;
  final start = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
  final lines = text.substring(lineStart, end).split('\n');
  final allHave = lines.every((l) => l.startsWith(prefix));
  final changed = lines
      .map((l) => allHave ? l.substring(prefix.length) : '$prefix$l')
      .join('\n');
  c.value = TextEditingValue(
    text: text.replaceRange(lineStart, end, changed),
    selection: TextSelection(
      baseOffset: lineStart,
      extentOffset: lineStart + changed.length,
    ),
  );
}

/// Inserts [block] as its own paragraph at the cursor, replacing any
/// selection: a blank line before and after, so Markdown never runs it
/// into the surrounding text (an image would sit mid-sentence otherwise).
/// The cursor lands after the trailing blank line, ready for new text.
/// Spaces just before the cursor go ("tangent. /figure" leaves no
/// trailing space on the sentence).
void insertBlock(TextEditingController c, String block, {int? caret}) {
  final v = c.value;
  final text = v.text;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final pre = text
      .substring(0, v.selection.isValid ? v.selection.start : text.length)
      .replaceFirst(RegExp(r'[ \t]+$'), '');
  final start = pre.length;
  final post = text.substring(end);
  final lead = pre.isEmpty || pre.endsWith('\n\n')
      ? ''
      : pre.endsWith('\n')
      ? '\n'
      : '\n\n';
  final trail = post.startsWith('\n\n')
      ? ''
      : post.startsWith('\n')
      ? '\n'
      : '\n\n';
  final insert = '$lead$block$trail';
  c.value = TextEditingValue(
    text: text.replaceRange(start, end, insert),
    // [caret] places the cursor inside the block (a code block's empty
    // line); otherwise it goes after it.
    selection: TextSelection.collapsed(
      offset: caret == null
          ? start + insert.length
          : start + lead.length + caret,
    ),
  );
}

/// An empty fenced code block, the cursor on its empty line. Typing a
/// language after the opening ``` labels it (```python).
void insertCodeBlock(TextEditingController c) =>
    insertBlock(c, '```\n\n```', caret: 4);

/// Working steps lined up on `=` (LaTeX `aligned`): one line per step, `&`
/// marks where lines align and a double backslash ends a line. The cursor
/// goes where the first expression starts.
const solutionTemplate =
    r'$$'
    '\n'
    r'\begin{aligned}'
    '\n'
    r' &= \\'
    '\n'
    r' &= \\'
    '\n'
    r' &= '
    '\n'
    r'\end{aligned}'
    '\n'
    r'$$';

void insertSolution(TextEditingController c) =>
    insertBlock(c, solutionTemplate, caret: solutionTemplate.indexOf(' &='));

/// The text a toolbar button acts on: a plain editor's controller, or the
/// paragraph being edited in the live editor.
typedef EditTarget = ({TextEditingController controller, FocusNode focus});

/// What the toolbar, the slash menu and the selection bubble do, in one
/// place: formatting, Figure (an image placed in the text, with an
/// optional caption), PDF (a link that opens the file) and Link note.
/// Picked files are copied into the vault first.
class MarkdownActions {
  const MarkdownActions({
    required this.state,
    required this.target,
    required this.onError,
    this.onBlockInserted,
    this.linkFrom,
  });

  final AppState state;

  /// Asked at the moment an action runs, so it follows the cursor.
  final EditTarget Function() target;

  /// Shown by the owner, e.g. a failed copy into the vault.
  final ValueChanged<String> onError;

  /// Called after a figure or PDF is inserted (the live editor renders it
  /// and moves on to a fresh paragraph).
  final VoidCallback? onBlockInserted;

  /// The note being edited; null on Capture, where note links are drafts.
  final Note? linkFrom;

  /// Runs [edit] on the current target and puts the cursor back there.
  void apply(void Function(TextEditingController c) edit) {
    final t = target();
    edit(t.controller);
    t.focus.requestFocus();
  }

  Future<void> figure(BuildContext context) async {
    final path = await state.files.pickImage();
    if (path == null || !context.mounted) return;
    final caption = await showDialog<String>(
      context: context,
      builder: (_) => const _CaptionDialog(),
    );
    _import(path, (stored) => imageMarkdown(stored, caption: caption));
  }

  Future<void> pdf() async {
    final path = await state.files.pickPdf();
    if (path == null) return;
    _import(path, fileLinkMarkdown);
  }

  void _import(String path, String Function(String stored) markdown) {
    final String stored;
    try {
      stored = state.importFile(path);
    } on FileSystemException catch (e) {
      onError(
        'Could not copy ${fileName(path)} into the slipbox: ${e.message}',
      );
      return;
    }
    apply((c) => insertBlock(c, markdown(stored)));
    onBlockInserted?.call();
  }

  /// Picks a note (an existing link, or a new one with a reason) and puts
  /// `[text](note:id)` in place of the selection. The selected text becomes
  /// the link text; with none, the note's title does.
  Future<void> noteLink(BuildContext context) async {
    // Read the selection now: the dialog takes focus away from the text.
    final before = target().controller.selection;
    final id = await showDialog<String>(
      context: context,
      builder: (_) => NoteLinkDialog(state: state, note: linkFrom),
    );
    final note = id == null ? null : state.vault.byId(id);
    if (note == null) return;
    apply((c) {
      final v = c.value;
      final sel = v.selection.isValid ? v.selection : before;
      final start = sel.isValid ? sel.start : v.text.length;
      final end = sel.isValid ? sel.end : v.text.length;
      final selected = v.text.substring(start, end);
      final link = noteLinkMarkdown(
        selected.trim().isEmpty ? note.label : selected,
        note.id,
      );
      c.value = TextEditingValue(
        text: v.text.replaceRange(start, end, link),
        selection: TextSelection.collapsed(offset: start + link.length),
      );
    });
  }

  /// A math snippet: as it is inside a formula, wrapped in `$...$` outside
  /// one.
  void mathSnippet(String insert) => apply((c) => insertMathSnippet(c, insert));

  /// A new table, "Column 1" selected to type over.
  void table() => apply(insertTable);

  /// A row or column edit on the table under the cursor (nothing outside
  /// one).
  void tableEdit(MdEdit? Function(String text, int caret) edit) =>
      apply((c) => applyTableEdit(c, edit));
}

/// Inserts [tableTemplate] as its own paragraph and selects "Column 1".
void insertTable(TextEditingController c) {
  // One edit, no blank line after it at the end: the live editor reads a
  // trailing blank line as "start the next paragraph".
  final table = tableTemplate();
  final v = c.value;
  final text = v.text;
  final at = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final pre = text.substring(0, at).replaceFirst(RegExp(r'[ \t]+$'), '');
  final post = text.substring(end);
  final lead = pre.isEmpty || pre.endsWith('\n\n')
      ? ''
      : pre.endsWith('\n')
      ? '\n'
      : '\n\n';
  final trail = post.trim().isEmpty || post.startsWith('\n\n')
      ? ''
      : post.startsWith('\n')
      ? '\n'
      : '\n\n';
  final start = pre.length + lead.length;
  c.value = TextEditingValue(
    text: '$pre$lead$table$trail${post.trim().isEmpty ? '' : post}',
    selection: TextSelection(baseOffset: start + 2, extentOffset: start + 10),
  );
}

/// Runs a table edit from `core/md_table.dart` on [c]; false outside a
/// table.
bool applyTableEdit(
  TextEditingController c,
  MdEdit? Function(String text, int caret) edit,
) {
  final v = c.value;
  final e = edit(v.text, v.selection.isValid ? v.selection.start : 0);
  if (e == null) return false;
  c.value = TextEditingValue(
    text: e.text,
    selection: TextSelection(baseOffset: e.caret, extentOffset: e.selectEnd),
  );
  return true;
}

/// Inserts a math snippet: as it is inside a formula, wrapped in `$...$`
/// outside one, so a symbol picked anywhere renders. A bare symbol
/// (`\alpha |`) wrapped that way leaves the cursor after the closing `$`:
/// `$\alpha $` would not render (no space allowed before the closing `$`).
void insertMathSnippet(TextEditingController c, String insert) {
  final v = c.value;
  final at = v.selection.isValid ? v.selection.start : v.text.length;
  if (insideMath(v.text, at)) return insertSnippet(c, insert);
  insertSnippet(
    c,
    insert.endsWith(' |')
        ? '\$${insert.substring(0, insert.length - 2)}\$'
        : '\$$insert\$',
  );
}

/// The math symbol picker: [mathSymbolGroups] under their headings, each
/// symbol drawn as it will look, its name and LaTeX on hover. Scrolls when
/// taller than [maxHeight]. Used by every editor: the toolbar's Math menu
/// and the "..." menus of Capture, the note editor and Promote.
class MathSymbolGrid extends StatelessWidget {
  const MathSymbolGrid({super.key, required this.onPick, this.maxHeight = 360});

  /// Gets the snippet's insert text (`|` marks the cursor).
  final ValueChanged<String> onPick;
  final double maxHeight;

  static const _tile = Size(44, 38);
  static const _perRow = 8;

  @override
  Widget build(BuildContext context) {
    // A fixed size: menus measure their children, and a scroll view
    // cannot be measured.
    return SizedBox(
      key: const Key('math-symbols'),
      width: _perRow * (_tile.width + 4),
      height: maxHeight,
      child: SingleChildScrollView(
        // Not the page's scroll controller: the menu sits over the page.
        primary: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (group, items) in mathSymbolGroups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                child: Text(group, style: TextStyles.groupLabel),
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final (label, tex, insert) in items)
                    Tooltip(
                      message: '$label: $tex',
                      child: InkWell(
                        key: Key('math-snippet-$label'),
                        borderRadius: BorderRadius.circular(Radii.medium),
                        hoverColor: Palette.hover,
                        onTap: () => onPick(insert),
                        child: SizedBox.fromSize(
                          size: _tile,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Center(
                              child: FittedBox(
                                child: mathView(
                                  tex,
                                  display: false,
                                  fontSize: TextSize.large,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// True when [offset] in [text] sits inside a formula on the same
/// paragraph: after an opening `$` or `$$` that is not closed yet.
/// `\$` is a literal dollar; a lone `$` inside a `$$` block is ignored.
bool insideMath(String text, int offset) {
  final before = text.substring(0, offset.clamp(0, text.length));
  final para = before.substring(before.lastIndexOf('\n\n') + 1);
  String? open;
  for (final m in RegExp(r'(?<!\\)\$\$?').allMatches(para)) {
    final t = m[0]!;
    if (open == null) {
      open = t;
    } else if (open == t || t == r'$$') {
      open = null;
    }
  }
  return open != null;
}

/// The formula the cursor at [offset] is in, for the floating preview:
/// its LaTeX and whether it is a `$$` display formula. A formula still
/// being typed (no closing `$` yet) counts, up to the end of its paragraph
/// (an inline one, its line). Null outside any formula, and for text the
/// reading view would not draw as math either (`$ 5 $`, prices).
({String tex, bool display})? formulaAt(String text, int offset) {
  final at = offset.clamp(0, text.length);
  final paraStart = at == 0 ? 0 : text.lastIndexOf('\n\n', at - 1) + 1;
  final next = text.indexOf('\n\n', at);
  final paraEnd = next == -1 ? text.length : next;
  final para = text.substring(paraStart, paraEnd);
  final caret = at - paraStart;
  String? open;
  var openEnd = 0;
  for (final m in RegExp(r'(?<!\\)\$\$?').allMatches(para)) {
    final t = m[0]!;
    if (open == null) {
      open = t;
      openEnd = m.end;
      continue;
    }
    if (open != t && t != r'$$') continue;
    // A closed formula: is the cursor inside it?
    if (caret >= openEnd && caret <= m.start) {
      return _formula(para.substring(openEnd, m.start), open == r'$$');
    }
    open = null;
  }
  if (open != null && caret >= openEnd) {
    var rest = para.substring(openEnd);
    if (open == r'$') {
      final lineEnd = rest.indexOf('\n');
      if (lineEnd != -1) rest = rest.substring(0, lineEnd);
    }
    return _formula(rest, open == r'$$');
  }
  return null;
}

({String tex, bool display})? _formula(String tex, bool display) {
  if (tex.trim().isEmpty) return null;
  // Inline math needs no space just inside the dollars, as in the reader.
  if (!display && (tex.startsWith(RegExp(r'\s')))) return null;
  return (tex: tex.trim(), display: display);
}

/// A command offered when `/` is typed: [name] is what you type after the
/// slash; [aliases] match too.
/// Where a slash command is offered: in plain text, only inside a formula
/// (math symbols), or only inside a table (row and column commands, offered
/// alongside the plain-text ones).
enum SlashWhere { text, math, table }

class SlashCommand {
  const SlashCommand({
    required this.name,
    required this.label,
    required this.leading,
    required this.run,
    this.detail,
    this.aliases = const [],
    this.where = SlashWhere.text,
  });

  final SlashWhere where;
  final String name;
  final String label;
  final Widget leading;
  final String? detail;
  final List<String> aliases;
  final VoidCallback run;

  /// Prefix match on the name, an alias or any word of the label.
  /// 0 is the best match, null no match.
  int? rank(String query) {
    final q = query.toLowerCase();
    if (q.isEmpty) return 1;
    if (name.startsWith(q)) return 0;
    if (aliases.any((a) => a.startsWith(q))) return 1;
    final words = label.toLowerCase().split(' ');
    if (words.any((w) => w.startsWith(q))) return 2;
    return null;
  }
}

/// A button in the bubble that appears over selected text.
typedef SelectionAction = ({
  Key key,
  IconData icon,
  String tooltip,
  VoidCallback run,
});

Widget _commandIcon(IconData icon) =>
    Icon(icon, size: 18, color: Palette.muted);

/// Everything the toolbar offers, as slash commands: inserts first, then
/// formatting, then one command per math symbol (`/fraction`, `/alpha`).
List<SlashCommand> markdownSlashCommands(
  BuildContext context,
  MarkdownActions a, {
  bool files = true,
  bool links = true,
}) => [
  if (files)
    SlashCommand(
      name: 'figure',
      label: 'Figure',
      detail: 'Image with a caption',
      aliases: const ['image', 'picture', 'photo'],
      leading: _commandIcon(Icons.image_outlined),
      run: () => a.figure(context),
    ),
  if (files)
    SlashCommand(
      name: 'pdf',
      label: 'PDF',
      detail: 'Link that opens the file',
      aliases: const ['file', 'attach'],
      leading: _commandIcon(Icons.picture_as_pdf_outlined),
      run: a.pdf,
    ),
  if (links)
    SlashCommand(
      name: 'link',
      label: 'Link note',
      detail: 'Another note, in the text',
      aliases: const ['note'],
      leading: _commandIcon(Icons.link),
      run: () => a.noteLink(context),
    ),
  SlashCommand(
    name: 'math',
    label: 'Formula',
    detail: r'Inline  $x^2$',
    aliases: const ['latex', 'tex', 'inline'],
    leading: _commandIcon(Icons.functions),
    run: () => a.apply((c) => wrapSelection(c, r'$')),
  ),
  SlashCommand(
    name: 'block',
    label: 'Formula on its own line',
    detail: r'$$ ... $$',
    aliases: const ['display', 'equation', 'mathblock'],
    leading: _commandIcon(Icons.functions),
    run: () => a.apply(insertDisplayMath),
  ),
  SlashCommand(
    name: 'solution',
    label: 'Solution steps',
    detail: 'Working lined up on =',
    aliases: const ['steps', 'working', 'derivation', 'aligned', 'align'],
    leading: _commandIcon(Icons.format_align_left),
    run: () => a.apply(insertSolution),
  ),
  SlashCommand(
    name: 'heading',
    label: 'Heading',
    aliases: const ['h2', 'title'],
    leading: _commandIcon(Icons.title),
    run: () => a.apply((c) => prefixLines(c, '## ')),
  ),
  SlashCommand(
    name: 'list',
    label: 'List',
    aliases: const ['bullet'],
    leading: _commandIcon(Icons.format_list_bulleted),
    run: () => a.apply((c) => prefixLines(c, '- ')),
  ),
  SlashCommand(
    name: 'quote',
    label: 'Quote',
    leading: _commandIcon(Icons.format_quote_outlined),
    run: () => a.apply((c) => prefixLines(c, '> ')),
  ),
  SlashCommand(
    name: 'code',
    label: 'Code',
    detail: 'Inline  `x`',
    leading: _commandIcon(Icons.code),
    run: () => a.apply((c) => wrapSelection(c, '`')),
  ),
  SlashCommand(
    name: 'codeblock',
    label: 'Code block',
    detail: 'Tab indents, Enter keeps indentation',
    aliases: const ['snippet', 'program', 'fence', 'pre'],
    leading: _commandIcon(Icons.data_object),
    run: () => a.apply(insertCodeBlock),
  ),
  SlashCommand(
    name: 'table',
    label: 'Table',
    aliases: const ['grid'],
    leading: _commandIcon(Icons.table_chart_outlined),
    run: a.table,
  ),
  // Inside a table only.
  SlashCommand(
    name: 'row',
    label: 'Add row below',
    where: SlashWhere.table,
    leading: _commandIcon(Icons.table_rows_outlined),
    run: () => a.tableEdit(addTableRow),
  ),
  SlashCommand(
    name: 'column',
    label: 'Add column to the right',
    aliases: const ['col'],
    where: SlashWhere.table,
    leading: _commandIcon(Icons.view_column_outlined),
    run: () => a.tableEdit(addTableColumn),
  ),
  SlashCommand(
    name: 'deleterow',
    label: 'Delete row',
    where: SlashWhere.table,
    leading: _commandIcon(Icons.delete_outline),
    run: () => a.tableEdit(deleteTableRow),
  ),
  SlashCommand(
    name: 'deletecolumn',
    label: 'Delete column',
    where: SlashWhere.table,
    leading: _commandIcon(Icons.delete_outline),
    run: () => a.tableEdit(deleteTableColumn),
  ),
  SlashCommand(
    name: 'deletetable',
    label: 'Delete table',
    detail: 'The whole table',
    where: SlashWhere.table,
    leading: _commandIcon(Icons.delete_forever_outlined),
    run: () => a.tableEdit(deleteTable),
  ),
  // Inside a formula only: outside one, "/" offers the inserts above and
  // Formula, so the list stays short. The "..." menu's Math symbols
  // places a symbol anywhere.
  for (final (label, tex, insert) in mathSnippets)
    SlashCommand(
      name: label.toLowerCase().replaceAll(' ', ''),
      label: label,
      detail: tex,
      where: SlashWhere.math,
      leading: FittedBox(
        child: mathView(tex, display: false, fontSize: TextSize.ui),
      ),
      run: () => a.mathSnippet(insert),
    ),
];

/// The bubble over selected text: inline formatting, block formatting and
/// Link note (the selection becomes the link text).
List<SelectionAction> markdownSelectionActions(
  BuildContext context,
  MarkdownActions a, {
  bool links = true,
}) => [
  (
    key: const Key('bubble-bold'),
    icon: Icons.format_bold,
    tooltip: 'Bold${Hotkeys.hint(HotkeyAction.bold)}',
    run: () => a.apply((c) => wrapSelection(c, '**')),
  ),
  (
    key: const Key('bubble-italic'),
    icon: Icons.format_italic,
    tooltip: 'Italic${Hotkeys.hint(HotkeyAction.italic)}',
    run: () => a.apply((c) => wrapSelection(c, '_')),
  ),
  (
    key: const Key('bubble-code'),
    icon: Icons.code,
    tooltip: 'Code',
    run: () => a.apply((c) => wrapSelection(c, '`')),
  ),
  (
    key: const Key('bubble-math'),
    icon: Icons.functions,
    tooltip: r'Formula ($...$)',
    run: () => a.apply((c) => wrapSelection(c, r'$')),
  ),
  (
    key: const Key('bubble-heading'),
    icon: Icons.title,
    tooltip: 'Heading',
    run: () => a.apply((c) => prefixLines(c, '## ')),
  ),
  (
    key: const Key('bubble-quote'),
    icon: Icons.format_quote_outlined,
    tooltip: 'Quote',
    run: () => a.apply((c) => prefixLines(c, '> ')),
  ),
  (
    key: const Key('bubble-list'),
    icon: Icons.format_list_bulleted,
    tooltip: 'List',
    run: () => a.apply((c) => prefixLines(c, '- ')),
  ),
  if (links)
    (
      key: const Key('bubble-link'),
      icon: Icons.link,
      tooltip: 'Link note: the selection becomes the link text',
      run: () => a.noteLink(context),
    ),
];

/// Formatting buttons plus Figure, PDF, Link note and Math, in one row.
class MarkdownToolbar extends StatelessWidget {
  const MarkdownToolbar({
    super.key,
    required this.state,
    required this.target,
    required this.onError,
    this.onBlockInserted,
    this.showFiles = true,
    this.linkFrom,
    this.draftLinks = false,
  });

  /// The note being edited: shows "Link note", which places a reasoned
  /// link to another note in the text.
  final Note? linkFrom;

  /// True shows "Link note" for text that is not a note yet (Capture):
  /// links inserted there are drafts, with no reason until promotion.
  final bool draftLinks;

  bool get _canLink => draftLinks || linkFrom != null;

  final AppState state;

  /// Asked at the moment a button is used, so it can follow the cursor.
  final EditTarget Function() target;

  /// Shown by the owner, e.g. a failed copy into the vault.
  final ValueChanged<String> onError;

  /// Called after a figure or PDF is inserted (the live editor renders it
  /// and moves on to a fresh paragraph).
  final VoidCallback? onBlockInserted;

  /// False hides Figure and PDF (the AI vault keeps files as attachments,
  /// each with a summary).
  final bool showFiles;

  MarkdownActions get _actions => MarkdownActions(
    state: state,
    target: target,
    onError: onError,
    onBlockInserted: onBlockInserted,
    linkFrom: linkFrom,
  );

  void _then(void Function(TextEditingController c) edit) =>
      _actions.apply(edit);

  @override
  Widget build(BuildContext context) {
    final actions = _actions;
    final format = [
      (
        Icons.format_bold,
        'Bold${Hotkeys.hint(HotkeyAction.bold)}',
        (c) => wrapSelection(c, '**'),
      ),
      (
        Icons.format_italic,
        'Italic${Hotkeys.hint(HotkeyAction.italic)}',
        (c) => wrapSelection(c, '_'),
      ),
      (Icons.title, 'Heading', (c) => prefixLines(c, '## ')),
      (Icons.format_list_bulleted, 'List', (c) => prefixLines(c, '- ')),
      (Icons.format_quote_outlined, 'Quote', (c) => prefixLines(c, '> ')),
      (Icons.code, 'Code', (c) => wrapSelection(c, '`')),
      (
        Icons.table_chart_outlined,
        'Table (Tab moves between cells)',
        insertTable,
      ),
    ];
    final attachStyle = TextButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
      textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
    );

    // One row that never wraps (wrapping in a narrow pane split labels
    // letter by letter); below 520px the attach buttons drop their labels,
    // and if even that does not fit the row scrolls sideways.
    return LayoutBuilder(
      builder: (context, constraints) {
        final labels = constraints.maxWidth >= 520;
        Widget attach({
          required Key key,
          required String tooltip,
          required IconData icon,
          required String label,
          required VoidCallback onPressed,
        }) => Tooltip(
          message: labels ? tooltip : '$label: $tooltip',
          child: labels
              ? TextButton.icon(
                  key: key,
                  onPressed: onPressed,
                  style: attachStyle,
                  icon: Icon(icon, size: 18),
                  label: Text(label, maxLines: 1, softWrap: false),
                )
              : IconButton(
                  key: key,
                  onPressed: onPressed,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(icon, size: 18),
                ),
        );

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (icon, tip, action) in format)
                IconButton(
                  tooltip: tip,
                  onPressed: () => _then(action),
                  icon: Icon(icon, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              Container(
                width: 1,
                height: 20,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: Palette.line,
              ),
              if (_canLink)
                attach(
                  key: const Key('insert-note-link'),
                  tooltip:
                      'Link another note in the text; clicking it opens '
                      'the note',
                  icon: Icons.link,
                  label: 'Link note',
                  onPressed: () => actions.noteLink(context),
                ),
              if (showFiles)
                attach(
                  key: const Key('insert-figure'),
                  tooltip: 'Insert an image into the text, with a caption',
                  icon: Icons.image_outlined,
                  label: 'Figure',
                  onPressed: () => actions.figure(context),
                ),
              if (showFiles)
                attach(
                  key: const Key('insert-pdf'),
                  tooltip: 'Attach a PDF as a link that opens it',
                  icon: Icons.picture_as_pdf_outlined,
                  label: 'PDF',
                  onPressed: actions.pdf,
                ),
              _MathMenu(
                onEdit: (edit) => _then(edit),
                style: attachStyle,
                label: labels,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Replaces the selection with [snippet]; the cursor goes where `|` is
/// (the end if there is none). `\frac{|}{}` leaves you typing the top.
void insertSnippet(TextEditingController c, String snippet) {
  final v = c.value;
  final text = v.text;
  final start = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final at = snippet.indexOf('|');
  final clean = snippet.replaceFirst('|', '');
  c.value = TextEditingValue(
    text: text.replaceRange(start, end, clean),
    selection: TextSelection.collapsed(
      offset: start + (at < 0 ? clean.length : at),
    ),
  );
}

/// A `$$ $$` display formula as its own paragraph, cursor inside. Unlike
/// [insertBlock] it adds no blank line after when it is the last thing,
/// so the live editor keeps the paragraph open for typing.
void insertDisplayMath(TextEditingController c) {
  final v = c.value;
  final text = v.text;
  final start = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final pre = text.substring(0, start);
  final post = text.substring(end);
  final selected = text.substring(start, end);
  final lead = pre.isEmpty || pre.endsWith('\n\n')
      ? ''
      : pre.endsWith('\n')
      ? '\n'
      : '\n\n';
  final trail = post.isEmpty || post.startsWith('\n\n')
      ? ''
      : post.startsWith('\n')
      ? '\n'
      : '\n\n';
  final insert = '$lead\$\$ $selected \$\$$trail';
  c.value = TextEditingValue(
    text: text.replaceRange(start, end, insert),
    selection: TextSelection.collapsed(
      offset: start + lead.length + 3 + selected.length,
    ),
  );
}

/// Math: inline `$...$`, a display `$$...$$` block, and a grid of common
/// symbols drawn as they will look, each inserting its LaTeX.
class _MathMenu extends StatelessWidget {
  const _MathMenu({
    required this.onEdit,
    required this.style,
    required this.label,
  });

  final void Function(void Function(TextEditingController c) edit) onEdit;
  final ButtonStyle style;

  /// False in a narrow toolbar: icon only.
  final bool label;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Palette.raised),
        side: WidgetStatePropertyAll(BorderSide(color: Palette.line)),
        padding: WidgetStatePropertyAll(EdgeInsets.all(8)),
      ),
      builder: (context, controller, _) {
        void toggle() =>
            controller.isOpen ? controller.close() : controller.open();
        return Tooltip(
          message: label
              ? 'Insert a formula (LaTeX)'
              : 'Math: insert a formula (LaTeX)',
          child: label
              ? TextButton.icon(
                  key: const Key('insert-math'),
                  onPressed: toggle,
                  style: style,
                  icon: const Icon(Icons.functions, size: 18),
                  label: const Text('Math', maxLines: 1, softWrap: false),
                )
              : IconButton(
                  key: const Key('insert-math'),
                  onPressed: toggle,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.functions, size: 18),
                ),
        );
      },
      menuChildren: [
        MenuItemButton(
          key: const Key('math-inline'),
          onPressed: () => onEdit((c) => wrapSelection(c, r'$')),
          child: const Text(r'Inline formula   $x^2$'),
        ),
        MenuItemButton(
          key: const Key('math-display'),
          onPressed: () => onEdit(insertDisplayMath),
          child: const Text(r'Formula on its own line   $$ ... $$'),
        ),
        Divider(height: 12, color: Palette.line),
        Builder(
          builder: (context) => MathSymbolGrid(
            onPick: (insert) {
              MenuController.maybeOf(context)?.close();
              onEdit((c) => insertMathSnippet(c, insert));
            },
          ),
        ),
      ],
    );
  }
}

/// Asks for an optional caption. Enter inserts; Skip or Esc inserts the
/// figure without one.
class _CaptionDialog extends StatefulWidget {
  const _CaptionDialog();

  @override
  State<_CaptionDialog> createState() => _CaptionDialogState();
}

class _CaptionDialogState extends State<_CaptionDialog> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Figure caption', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 420,
        child: TextField(
          key: const Key('figure-caption-input'),
          controller: _caption,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
          decoration: const InputDecoration(
            hintText: 'e.g. Figure 1: secant lines approaching the tangent',
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('figure-skip-caption'),
          onPressed: () => Navigator.pop(context, ''),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('No caption'),
        ),
        FilledButton(
          key: const Key('figure-insert'),
          onPressed: () => Navigator.pop(context, _caption.text),
          child: const Text('Insert'),
        ),
      ],
    );
  }
}

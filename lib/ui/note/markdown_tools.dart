import 'dart:io' show FileSystemException;

import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/note_links.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/note/math.dart';
import 'package:zettel_app/ui/note/note_dialogs.dart';
import 'package:zettel_app/ui/theme.dart';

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
void insertBlock(TextEditingController c, String block) {
  final v = c.value;
  final text = v.text;
  final start = v.selection.isValid ? v.selection.start : text.length;
  final end = v.selection.isValid ? v.selection.end : text.length;
  final pre = text.substring(0, start);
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
    selection: TextSelection.collapsed(offset: start + insert.length),
  );
}

/// Formatting buttons plus Figure (an image placed in the text, with an
/// optional caption) and PDF (a link that opens the file). Picked files
/// are copied into the vault first.
/// The text a toolbar button acts on: a plain editor's controller, or the
/// paragraph being edited in the live editor.
typedef EditTarget = ({TextEditingController controller, FocusNode focus});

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

  /// The note being edited: shows "Link note", which places a link to
  /// another note in the text (a reasoned link from literature and
  /// permanent notes, a draft link from fleeting ones). Reference notes
  /// get none.
  final Note? linkFrom;

  /// True shows "Link note" for text that is not a note yet (Capture):
  /// links inserted there are drafts, like in a fleeting note.
  final bool draftLinks;

  bool get _canLink =>
      draftLinks || (linkFrom != null && linkFrom!.type != NoteType.reference);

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

  void _then(void Function(TextEditingController c) edit) {
    final t = target();
    edit(t.controller);
    t.focus.requestFocus();
  }

  Future<void> _figure(BuildContext context) async {
    final path = await state.files.pickImage();
    if (path == null || !context.mounted) return;
    final caption = await showDialog<String>(
      context: context,
      builder: (_) => const _CaptionDialog(),
    );
    _import(path, (stored) => imageMarkdown(stored, caption: caption));
  }

  Future<void> _pdf() async {
    final path = await state.files.pickPdf();
    if (path == null) return;
    _import(path, fileLinkMarkdown);
  }

  void _import(String path, String Function(String stored) markdown) {
    final String stored;
    try {
      stored = state.importFile(path);
    } on FileSystemException catch (e) {
      onError('Could not copy ${fileName(path)} into the vault: ${e.message}');
      return;
    }
    _then((c) => insertBlock(c, markdown(stored)));
    onBlockInserted?.call();
  }

  /// Picks a note (an existing link, or a new one with a reason) and puts
  /// `[text](note:id)` in place of the selection. The selected text becomes
  /// the link text; with none, the note's title does.
  Future<void> _noteLink(BuildContext context) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => NoteLinkDialog(state: state, note: linkFrom),
    );
    final target = id == null ? null : state.vault.byId(id);
    if (target == null) return;
    _then((c) {
      final v = c.value;
      final start = v.selection.isValid ? v.selection.start : v.text.length;
      final end = v.selection.isValid ? v.selection.end : v.text.length;
      final selected = v.text.substring(start, end);
      final link = noteLinkMarkdown(
        selected.trim().isEmpty ? target.label : selected,
        target.id,
      );
      c.value = TextEditingValue(
        text: v.text.replaceRange(start, end, link),
        selection: TextSelection.collapsed(offset: start + link.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final format = [
      (Icons.format_bold, 'Bold (Ctrl+B)', (c) => wrapSelection(c, '**')),
      (Icons.format_italic, 'Italic (Ctrl+I)', (c) => wrapSelection(c, '_')),
      (Icons.title, 'Heading', (c) => prefixLines(c, '## ')),
      (Icons.format_list_bulleted, 'List', (c) => prefixLines(c, '- ')),
      (Icons.format_quote_outlined, 'Quote', (c) => prefixLines(c, '> ')),
      (Icons.code, 'Code', (c) => wrapSelection(c, '`')),
    ];
    final attachStyle = TextButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: 12.5),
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
                color: Palette.border,
              ),
              if (_canLink)
                attach(
                  key: const Key('insert-note-link'),
                  tooltip:
                      'Link another note in the text; clicking it opens '
                      'the note',
                  icon: Icons.link,
                  label: 'Link note',
                  onPressed: () => _noteLink(context),
                ),
              if (showFiles)
                attach(
                  key: const Key('insert-figure'),
                  tooltip: 'Insert an image into the text, with a caption',
                  icon: Icons.image_outlined,
                  label: 'Figure',
                  onPressed: () => _figure(context),
                ),
              if (showFiles)
                attach(
                  key: const Key('insert-pdf'),
                  tooltip: 'Attach a PDF as a link that opens it',
                  icon: Icons.picture_as_pdf_outlined,
                  label: 'PDF',
                  onPressed: _pdf,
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
        side: WidgetStatePropertyAll(BorderSide(color: Palette.border)),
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
        Divider(height: 12, color: Palette.border),
        Builder(
          builder: (context) => SizedBox(
            width: 6 * 52,
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (label, tex, insert) in mathSnippets)
                  Tooltip(
                    message: '$label: $tex',
                    child: InkWell(
                      key: Key('math-snippet-$label'),
                      borderRadius: BorderRadius.circular(6),
                      hoverColor: Palette.hover,
                      onTap: () {
                        MenuController.maybeOf(context)?.close();
                        onEdit((c) => insertSnippet(c, insert));
                      },
                      child: SizedBox(
                        width: 48,
                        height: 40,
                        child: Center(
                          child: FittedBox(
                            child: mathView(tex, display: false, fontSize: 15),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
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

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/editor/editor_assist.dart';
import 'package:marksource/ui/editor/line_numbers.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Where a note's text is written: Live/Source tabs, the Markdown toolbar,
/// then the text. Live (the default) formats as you type; Source is plain
/// Markdown. The choice is [AppState.sourceMode], shared by Promote and the
/// literature note dialog.
///
/// [quiet] (the note editor) works like Capture instead: no tabs or
/// toolbar, `/` opens the insert menu, selecting text shows the formatting
/// bubble, `#tags` are coloured, and the text grows inside the owner's
/// scroll view. It always opens in Live and keeps its own Live/Source
/// switch (Ctrl+/, or the owner's menu through [MarkdownWriterState]);
/// Source is plain borderless text, no preview.
class MarkdownWriter extends StatefulWidget {
  const MarkdownWriter({
    super.key,
    required this.state,
    required this.controller,
    required this.sourceKey,
    this.height,
    this.hint = 'Start writing. Markdown turns into formatting as you type.',
    this.sourceHint = 'Write in Markdown',
    this.linkFrom,
    this.autofocus = false,
    this.onError,
    this.quiet = false,
    this.onSourceChanged,
    this.files = true,
    this.links = true,
    this.tags = true,
  });

  final AppState state;

  /// The whole text as Markdown; the single source of truth.
  final TextEditingController controller;

  /// Key of the Source text field (tests and focus look it up).
  final Key sourceKey;

  /// Fixed height of the text area; null fills the space given (or, when
  /// [quiet], is as tall as the text).
  final double? height;

  final String hint;
  final String sourceHint;

  /// The note being edited, for Link note.
  final Note? linkFrom;

  final bool autofocus;

  /// An insert error (e.g. a file that could not be copied in).
  final ValueChanged<String>? onError;

  /// No tabs or toolbar; see the class comment.
  final bool quiet;

  /// Called after Live/Source switches, so the owner's menu can follow.
  final ValueChanged<bool>? onSourceChanged;

  /// Figure and PDF inserts (false in the AI slipbox, where files go in
  /// Attachments with a summary).
  final bool files;

  /// Link note insert (false where there are no notes to link, the AI
  /// slipbox).
  final bool links;

  /// `#word` coloured as a keyword while typing (false where it is not one).
  final bool tags;

  @override
  State<MarkdownWriter> createState() => MarkdownWriterState();
}

class MarkdownWriterState extends State<MarkdownWriter> {
  final _live = GlobalKey<LiveMarkdownEditorState>();
  final _sourceFocus = FocusNode();
  String? _error;

  /// Quiet mode's own switch: always starts in Live, like Capture.
  bool _quietSource = false;

  bool get source => widget.quiet ? _quietSource : widget.state.sourceMode;

  @override
  void dispose() {
    _sourceFocus.dispose();
    super.dispose();
  }

  /// What the inserts act on, for an owner's own menu.
  MarkdownActions get actions => MarkdownActions(
    state: widget.state,
    target: target,
    linkFrom: widget.linkFrom,
    onError: (m) {
      setState(() => _error = m);
      widget.onError?.call(m);
    },
    onBlockInserted: () => source ? null : _live.currentState?.afterInsert(),
  );

  void setSource(bool on) {
    // setState too: inside a dialog nothing else rebuilds on the change.
    setState(() {
      if (widget.quiet) {
        _quietSource = on;
      } else {
        widget.state.setSourceMode(on);
      }
    });
    widget.onSourceChanged?.call(on);
    if (on) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sourceFocus.requestFocus();
      });
    }
  }

  /// Where inserts and Ctrl+B/I act: the paragraph being edited in Live,
  /// the whole text in Source.
  EditTarget target() {
    final live = _live.currentState;
    if (!source && live != null) return live.target();
    return (controller: widget.controller, focus: _sourceFocus);
  }

  @override
  Widget build(BuildContext context) {
    final body = source ? _sourceArea(context) : _liveArea(context);
    // Quiet: as tall as its text, inside the owner's scroll view.
    final fill = widget.height == null && !widget.quiet;

    return CallbackShortcuts(
      bindings: Hotkeys.bindings({
        HotkeyAction.toggleSource: () => setSource(!source),
        HotkeyAction.bold: () => wrapSelection(target().controller, '**'),
        HotkeyAction.italic: () => wrapSelection(target().controller, '_'),
      }),
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.quiet) ...[_header(), const SizedBox(height: 8)],
          if (fill)
            Expanded(child: body)
          else if (widget.height != null)
            SizedBox(height: widget.height, child: body)
          else
            body,
          if (_error != null && widget.onError == null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Palette.danger, fontSize: TextSize.ui),
            ),
          ],
        ],
      ),
    );
  }

  /// Tabs and toolbar (not in quiet mode).
  Widget _header() {
    final tabs = SegmentedButton<bool>(
      key: const Key('writer-tabs'),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
        selectedBackgroundColor: Palette.selected,
        selectedForegroundColor: Palette.text,
        foregroundColor: Palette.muted,
        side: BorderSide(color: Palette.line),
      ),
      segments: [
        ButtonSegment(
          value: false,
          label: const Text('Live'),
          tooltip:
              'Formatted as you type${Hotkeys.hint(HotkeyAction.toggleSource)}',
        ),
        ButtonSegment(
          value: true,
          label: const Text('Source'),
          tooltip: 'Plain Markdown${Hotkeys.hint(HotkeyAction.toggleSource)}',
        ),
      ],
      selected: {source},
      onSelectionChanged: (s) => setSource(s.first),
    );

    final toolbar = MarkdownToolbar(
      state: widget.state,
      target: target,
      linkFrom: widget.linkFrom,
      onError: (m) {
        setState(() => _error = m);
        widget.onError?.call(m);
      },
      onBlockInserted: () => source ? null : _live.currentState?.afterInsert(),
    );

    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [tabs, const SizedBox(height: 6), toolbar],
            )
          : Row(
              children: [
                tabs,
                const SizedBox(width: 12),
                Expanded(child: toolbar),
              ],
            ),
    );
  }

  List<SlashCommand> _commands(BuildContext context, MarkdownActions a) =>
      markdownSlashCommands(
        context,
        a,
        files: widget.files,
        links: widget.links,
      );

  List<SelectionAction> _bubble(BuildContext context, MarkdownActions a) =>
      markdownSelectionActions(context, a, links: widget.links);

  Widget _liveArea(BuildContext context) {
    final a = actions;
    if (!widget.quiet) {
      // The toolbar stays; `/` and the bubble work here too.
      return LiveMarkdownEditor(
        key: _live,
        state: widget.state,
        controller: widget.controller,
        hint: widget.hint,
        commands: _commands(context, a),
        selectionActions: _bubble(context, a),
      );
    }
    return LiveMarkdownEditor(
      key: _live,
      state: widget.state,
      controller: widget.controller,
      hint: widget.hint,
      grow: true,
      tags: widget.tags,
      autofocus: widget.autofocus,
      commands: _commands(context, a),
      selectionActions: _bubble(context, a),
    );
  }

  Widget _sourceArea(BuildContext context) {
    final a = actions;
    if (!widget.quiet) {
      return EditorAssist(
        controller: widget.controller,
        focus: _sourceFocus,
        commands: _commands(context, a),
        actions: _bubble(context, a),
        child: TextField(
          key: widget.sourceKey,
          controller: widget.controller,
          focusNode: _sourceFocus,
          autofocus: widget.autofocus,
          expands: true,
          maxLines: null,
          minLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: TextStyles.reading,
          decoration: InputDecoration(
            hintText: widget.sourceHint,
            contentPadding: const EdgeInsets.all(18),
          ),
        ),
      );
    }
    // Like Capture's Source: borderless, growing with the text.
    final assisted = EditorAssist(
      controller: widget.controller,
      focus: _sourceFocus,
      commands: _commands(context, a),
      actions: _bubble(context, a),
      mathPreview: true,
      child: TextField(
        key: widget.sourceKey,
        controller: widget.controller,
        focusNode: _sourceFocus,
        autofocus: widget.autofocus,
        minLines: 10,
        maxLines: null,
        style: TextStyles.reading,
        strutStyle: StrutStyle.disabled, // code lines tighter than prose
        cursorColor: Palette.accent,
        decoration: InputDecoration(
          hintText: widget.sourceHint,
          hintStyle: TextStyles.reading.copyWith(color: Palette.faint),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.only(top: 4, bottom: 40),
          isDense: true,
        ),
      ),
    );
    if (!widget.state.lineNumbers) return assisted;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) => NumberedField(
        controller: widget.controller,
        width: lineGutterWidth(lineCount(value.text)),
        child: assisted,
      ),
    );
  }
}

/// The "..." beside a quiet [MarkdownWriter]: the inserts for the mouse
/// (the same as `/`), and the Live/Source switch. Keys are
/// `<prefix>-more`, `<prefix>-menu-{figure,pdf,link,math}` and
/// `<prefix>-source-toggle`. The owner rebuilds it on
/// [MarkdownWriter.onSourceChanged] so the label follows Ctrl+/.
class WriterMenu extends StatefulWidget {
  const WriterMenu({
    super.key,
    required this.writer,
    required this.prefix,
    this.files = true,
    this.links = true,
  });

  final GlobalKey<MarkdownWriterState> writer;
  final String prefix;

  /// Show Figure and PDF; match [MarkdownWriter.files].
  final bool files;

  /// Show Link note; match [MarkdownWriter.links].
  final bool links;

  @override
  State<WriterMenu> createState() => _WriterMenuState();
}

class _WriterMenuState extends State<WriterMenu> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final writer = widget.writer;
    final prefix = widget.prefix;
    final source = writer.currentState?.source ?? false;
    Widget insert(
      String key,
      IconData icon,
      String label,
      String slash,
      void Function(MarkdownActions a) run,
    ) => MenuItemButton(
      key: Key('$prefix-menu-$key'),
      leadingIcon: Icon(icon, size: 18),
      trailingIcon: Text(slash, style: TextStyles.meta),
      onPressed: () {
        final a = writer.currentState?.actions;
        if (a != null) run(a);
      },
      child: Text(label),
    );
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => IconButton(
        key: Key('$prefix-more'),
        tooltip: 'Insert, Markdown source',
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.more_horiz, size: 20),
      ),
      menuChildren: [
        if (widget.files)
          insert(
            'figure',
            Icons.image_outlined,
            'Figure',
            '/figure',
            (a) => a.figure(context),
          ),
        if (widget.files)
          insert(
            'pdf',
            Icons.picture_as_pdf_outlined,
            'PDF',
            '/pdf',
            (a) => a.pdf(),
          ),
        if (widget.links)
          insert(
            'link',
            Icons.link,
            'Link note',
            '/link',
            (a) => a.noteLink(context),
          ),
        insert(
          'math',
          Icons.functions,
          'Formula',
          '/math',
          (a) => a.apply((c) => wrapSelection(c, r'$')),
        ),
        insert(
          'table',
          Icons.table_chart_outlined,
          'Table',
          '/table',
          (a) => a.table(),
        ),
        mathSymbolsSubmenu(
          key: Key('$prefix-menu-symbols'),
          onPick: (insert) {
            _menu.close();
            writer.currentState?.actions.mathSnippet(insert);
          },
        ),
        Divider(height: 12, color: Palette.line),
        MenuItemButton(
          key: Key('$prefix-source-toggle'),
          leadingIcon: Icon(
            source ? Icons.visibility_outlined : Icons.code,
            size: 18,
          ),
          trailingIcon: Text(
            Hotkeys.label(HotkeyAction.toggleSource),
            style: TextStyles.meta,
          ),
          onPressed: () => writer.currentState?.setSource(!source),
          child: Text(source ? 'Back to Live view' : 'Show Markdown source'),
        ),
      ],
    );
  }
}

/// "Math symbols" in a "..." menu: opens the [MathSymbolGrid] to the side.
Widget mathSymbolsSubmenu({
  required Key key,
  required ValueChanged<String> onPick,
}) => SubmenuButton(
  key: key,
  leadingIcon: const Icon(Icons.calculate_outlined, size: 18),
  menuStyle: MenuStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
    backgroundColor: WidgetStatePropertyAll(Palette.raised),
    side: WidgetStatePropertyAll(BorderSide(color: Palette.line)),
  ),
  menuChildren: [MathSymbolGrid(onPick: onPick)],
  child: const Text('Math symbols'),
);

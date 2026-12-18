import 'package:marksource/app_state.dart';
import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/editor/editor_assist.dart';
import 'package:marksource/ui/editor/line_numbers.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/editor/markdown_writer.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/shared/page_parts.dart';
import 'package:material_ui/material_ui.dart';

/// Detailed capture, kept as quiet as a blank page: no toolbar and no form
/// fields. Markdown formats as you type (Live); `/` inserts a figure, PDF,
/// note link or formula; selecting text shows a small formatting bubble;
/// `#word` in the text becomes a keyword. The "..." menu holds the same
/// inserts for the mouse and the Markdown source view (Ctrl+/).
///
/// Still a fleeting note (text and timestamp, no title, no required
/// fields), so it lands in the inbox like a quick capture does. For one
/// line from anywhere, use quick capture (Ctrl+N).
class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.state});

  final AppState state;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  late final _body = MarkdownSourceController(text: widget.state.captureDraft);
  final _bodyFocus = FocusNode();
  final _menu = MenuController();

  /// Holds focus on the page after Esc finishes a paragraph, so Ctrl+Enter
  /// and Ctrl+/ still reach it.
  final _pageFocus = FocusNode(debugLabel: 'capture page', skipTraversal: true);

  /// Live (formatted as you type) or Source (plain Markdown).
  bool _source = false;
  final _live = GlobalKey<LiveMarkdownEditorState>();
  String? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Keep the draft in AppState so leaving the page does not lose it.
    _body.addListener(() => widget.state.captureDraft = _body.text);
  }

  @override
  void didUpdateWidget(CapturePage old) {
    super.didUpdateWidget(old);
    // Quick capture's "More options" can add to the draft while this page
    // is open.
    if (widget.state.captureDraft != _body.text) {
      _body.text = widget.state.captureDraft;
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _bodyFocus.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  void _setSource(bool on) {
    setState(() => _source = on);
    if (on) _bodyFocus.requestFocus();
  }

  /// Where inserts and Ctrl+B/I act: the paragraph being edited in Live,
  /// the whole text in Source.
  EditTarget _target() {
    final live = _live.currentState;
    if (!_source && live != null) return live.target();
    return (controller: _body, focus: _bodyFocus);
  }

  void _save() {
    final note = widget.state.captureNote(_body.text);
    if (note == null) {
      setState(() => _error = 'Write something first.');
      return;
    }
    _body.clear();
    setState(() {
      _error = null;
      _status = 'Captured. ${widget.state.vault.inbox().length} in inbox.';
    });
    // Ready for the next thought.
    if (_source) {
      _bodyFocus.requestFocus();
    } else {
      _live.currentState?.target();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final actions = MarkdownActions(
      state: state,
      target: _target,
      onError: (m) => setState(() => _error = m),
      onBlockInserted: () => _source ? null : _live.currentState?.afterInsert(),
    );
    final commands = markdownSlashCommands(context, actions);
    final bubble = markdownSelectionActions(context, actions);

    final source = _source
        ? EditorAssist(
            controller: _body,
            focus: _bodyFocus,
            commands: commands,
            actions: bubble,
            mathPreview: true,
            child: TextField(
              key: const Key('capture-body'),
              controller: _body,
              focusNode: _bodyFocus,
              autofocus: true,
              minLines: 10,
              maxLines: null,
              style: TextStyles.reading,
              strutStyle: StrutStyle.disabled, // code lines tighter
              cursorColor: Palette.accent,
              decoration: InputDecoration(
                hintText: 'Markdown source. Type / to insert.',
                hintStyle: TextStyles.reading.copyWith(color: Palette.faint),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.only(top: 4, bottom: 40),
                isDense: true,
              ),
            ),
          )
        : null;
    final editor = source != null
        ? (state.lineNumbers
              ? ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _body,
                  builder: (context, value, _) => NumberedField(
                    controller: _body,
                    width: lineGutterWidth(lineCount(value.text)),
                    child: source,
                  ),
                )
              : source)
        : LiveMarkdownEditor(
            key: _live,
            state: state,
            controller: _body,
            grow: true,
            autofocus: true,
            tags: true,
            restFocus: _pageFocus,
            lineNumbers: false,
            commands: commands,
            selectionActions: bubble,
            hint:
                'A thought, a quote, a question. Type / to insert a figure, '
                'PDF, link or formula; #word adds a keyword.',
          );

    return CallbackShortcuts(
      bindings: Hotkeys.bindings({
        HotkeyAction.saveCapture: _save,
        HotkeyAction.toggleSource: () => _setSource(!_source),
        HotkeyAction.bold: () => wrapSelection(_target().controller, '**'),
        HotkeyAction.italic: () => wrapSelection(_target().controller, '_'),
      }),
      child: Focus(
        focusNode: _pageFocus,
        child: _page(context, actions, editor),
      ),
    );
  }

  Widget _page(BuildContext context, MarkdownActions actions, Widget editor) {
    final state = widget.state;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _narrow(
          PageHeader(
            title: 'Capture',
            // Icons only: this page can be squeezed to list width.
            stackAction: false,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _moreMenu(context, actions),
                IconButton(
                  key: const Key('open-quick-capture'),
                  tooltip:
                      'Quick capture${Hotkeys.hint(HotkeyAction.quickCapture)}: '
                      'a one-line box over any screen',
                  onPressed: state.openQuickCapture,
                  icon: const Icon(Icons.bolt, size: 20),
                ),
              ],
            ),
          ),
        ),
        _narrow(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_source) _sourceBar(),
                editor,
                _detectedKeywords(),
                // A faint hairline tethers the button to the writing above.
                Divider(height: 29, thickness: 1, color: Palette.line),
                _footer(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A readable line length on a wide window (about 720 of text), centred
  /// in the pane; the header shares it so its buttons stay over the text's
  /// right edge.
  Widget _narrow(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: child,
    ),
  );

  /// The "..." menu: the inserts for mouse users (and for Source, which
  /// has no paragraphs to format), plus the Source switch.
  Widget _moreMenu(BuildContext context, MarkdownActions actions) {
    Widget insert(
      String key,
      IconData icon,
      String label,
      String slash,
      VoidCallback run,
    ) => MenuItemButton(
      key: Key('capture-menu-$key'),
      leadingIcon: Icon(icon, size: 18),
      trailingIcon: Text(slash, style: TextStyles.meta),
      onPressed: run,
      child: Text(label),
    );
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      builder: (context, controller, _) => IconButton(
        key: const Key('capture-more'),
        tooltip: 'Insert, Markdown source',
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.more_horiz, size: 20),
      ),
      menuChildren: [
        insert(
          'figure',
          Icons.image_outlined,
          'Figure',
          '/figure',
          () => actions.figure(context),
        ),
        insert(
          'pdf',
          Icons.picture_as_pdf_outlined,
          'PDF',
          '/pdf',
          actions.pdf,
        ),
        insert(
          'link',
          Icons.link,
          'Link note',
          '/link',
          () => actions.noteLink(context),
        ),
        insert(
          'math',
          Icons.functions,
          'Formula',
          '/math',
          () => actions.apply((c) => wrapSelection(c, r'$')),
        ),
        insert(
          'table',
          Icons.table_chart_outlined,
          'Table',
          '/table',
          actions.table,
        ),
        mathSymbolsSubmenu(
          key: const Key('capture-menu-symbols'),
          onPick: (insert) {
            _menu.close();
            actions.mathSnippet(insert);
          },
        ),
        Divider(height: 12, color: Palette.line),
        MenuItemButton(
          key: const Key('capture-source-toggle'),
          leadingIcon: Icon(
            _source ? Icons.visibility_outlined : Icons.code,
            size: 18,
          ),
          trailingIcon: Text(
            Hotkeys.label(HotkeyAction.toggleSource),
            style: TextStyles.meta,
          ),
          onPressed: () => _setSource(!_source),
          child: Text(_source ? 'Back to Live view' : 'Show Markdown source'),
        ),
      ],
    );
  }

  /// Only in Source: says where you are and the way back.
  Widget _sourceBar() => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Flexible(
          child: Text(
            'Markdown source',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.meta,
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: const Key('capture-back-live'),
          onPressed: () => _setSource(false),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: TextStyles.ui.copyWith(fontSize: TextSize.meta),
          ),
          child: const Text('Back to Live', maxLines: 1),
        ),
      ],
    ),
  );

  /// The keywords Save will add: every `#word` in the text, as you type.
  Widget _detectedKeywords() => ValueListenableBuilder<TextEditingValue>(
    valueListenable: _body,
    builder: (context, value, _) {
      final tags = inlineTags(value.text);
      if (tags.isEmpty) return const SizedBox.shrink();
      return Padding(
        key: const Key('capture-keywords'),
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tooltip(
              message: 'Keywords from #words in the text, added on save',
              child: Icon(Icons.tag, size: 15, color: Palette.faint),
            ),
            for (final t in tags)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Palette.hover,
                  borderRadius: BorderRadius.circular(Radii.large),
                ),
                child: Text(
                  t,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: TextSize.meta,
                    color: Palette.muted,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _footer() => LayoutBuilder(
    builder: (context, c) {
      // The shortcut sits inside the button when there is room; in a
      // squeezed pane it moves to the tooltip.
      final roomy = c.maxWidth >= 360;
      // Quiet (a raised tint, no border) until there is something to save,
      // so the empty page's loudest thing is not the button.
      final button = ValueListenableBuilder<TextEditingValue>(
        valueListenable: _body,
        builder: (context, value, _) {
          final empty = value.text.trim().isEmpty;
          final label = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Save to inbox', maxLines: 1),
              if (roomy) ...[
                const SizedBox(width: 10),
                Text(
                  Hotkeys.label(HotkeyAction.saveCapture),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: TextSize.tiny,
                    fontWeight: FontWeight.w400,
                    color: empty
                        ? Palette.faint
                        : Palette.onAccent.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          );
          const key = Key('capture-save');
          return empty
              ? FilledButton(
                  key: key,
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: Palette.raised,
                    foregroundColor: Palette.text,
                  ),
                  child: label,
                )
              : FilledButton(key: key, onPressed: _save, child: label);
        },
      );
      // Wrap, not Row: this page shrinks when a note is open. Right-aligned:
      // you start top left and commit bottom right; the status sits before
      // the button.
      return Wrap(
        alignment: WrapAlignment.end,
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Palette.danger, fontSize: TextSize.ui),
            )
          else if (_status != null)
            Text(_status!, style: TextStyles.body),
          roomy
              ? button
              : Tooltip(
                  message: Hotkeys.label(HotkeyAction.saveCapture),
                  child: button,
                ),
        ],
      );
    },
  );
}

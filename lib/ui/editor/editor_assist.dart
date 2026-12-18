import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:marksource/core/code_fence.dart';
import 'package:marksource/core/md_table.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/editor/math.dart' show mathView;
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps a text field with two floating helpers, so the editor needs no
/// permanent toolbar:
///
/// - Slash menu: typing `/` at the start of a line or after a space (or
///   `$`, `{`, `(`) opens [commands] under the cursor, filtered as you
///   type (`/fig`). Inside a formula only math commands are offered; in a
///   table the row and column commands join the usual ones. Up/Down
///   choose, Enter or Tab runs (the `/word` is removed first), Esc closes.
///   A query that matches nothing closes the menu, so `and/or` stays text.
/// - Tables: Tab and Shift+Tab move between cells (Tab past the last cell
///   adds a row).
/// - Selection bubble: selecting text shows [actions] just above it.
///
/// Both float in the overlay and follow the field when the page scrolls.
class EditorAssist extends StatefulWidget {
  const EditorAssist({
    super.key,
    required this.controller,
    required this.focus,
    required this.child,
    this.commands = const [],
    this.actions = const [],
    this.mathPreview = false,
  });

  final TextEditingController controller;
  final FocusNode focus;

  /// The text field itself.
  final Widget child;
  final List<SlashCommand> commands;
  final List<SelectionAction> actions;

  /// While the cursor is inside a formula, that formula floats drawn as
  /// math beside the line: above it for inline `$...$`, below it for a
  /// `$$` block (so the block's own lines stay in view).
  final bool mathPreview;

  @override
  State<EditorAssist> createState() => _EditorAssistState();
}

/// `/` at the start of the text, a line or after a space, then the query.
final _trigger = RegExp(r'(^|[\s$({])/([A-Za-z0-9]*)$');

const _menuWidth = 280.0;
const _itemHeight = 36.0;
const _menuMaxHeight = _itemHeight * 8;

class _EditorAssistState extends State<EditorAssist> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  final _scroll = ScrollController();

  /// Offset of the `/` in the text while the menu is open.
  int? _slashAt;

  /// A `/` whose menu was closed with Esc stays closed while it is there.
  int? _dismissed;
  List<SlashCommand> _matches = const [];
  int _index = 0;
  bool _bubble = false;

  /// The formula the cursor is in, shown by the floating preview.
  ({String tex, bool display})? _formula;

  /// Where the menu (under the cursor) and the bubble (over the selection)
  /// sit, relative to the field.
  Offset _caret = Offset.zero;
  Offset _top = Offset.zero;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_update);
    widget.focus.addListener(_update);
  }

  @override
  void didUpdateWidget(EditorAssist old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_update);
      widget.controller.addListener(_update);
    }
    if (old.focus != widget.focus) {
      old.focus.removeListener(_update);
      widget.focus.addListener(_update);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    widget.focus.removeListener(_update);
    _scroll.dispose();
    super.dispose();
  }

  bool get _menuOpen => _slashAt != null;

  void _update() {
    if (!mounted) return;
    final v = widget.controller.value;
    final sel = v.selection;
    final focused = widget.focus.hasFocus;

    int? slashAt;
    var matches = const <SlashCommand>[];
    if (focused &&
        widget.commands.isNotEmpty &&
        sel.isValid &&
        sel.isCollapsed) {
      final before = v.text.substring(
        0,
        sel.baseOffset.clamp(0, v.text.length),
      );
      final m = _trigger.firstMatch(before);
      if (m != null) {
        slashAt = m.start + m[1]!.length;
        final query = m[2]!;
        final math = insideMath(v.text, slashAt);
        final table = !math && tableAt(v.text, slashAt) != null;
        bool offered(SlashCommand c) => switch (c.where) {
          SlashWhere.math => math,
          SlashWhere.table => table,
          SlashWhere.text => !math,
        };
        final ranked = [
          for (final c in widget.commands)
            if (offered(c))
              if (c.rank(query) case final r?) (c, r),
        ];
        // Stable sort: best rank first, the list's own order within a rank.
        mergeSort(ranked, compare: (a, b) => a.$2.compareTo(b.$2));
        matches = [for (final (c, _) in ranked) c];
      }
    }
    if (slashAt == null) _dismissed = null;
    if (slashAt != null && (slashAt == _dismissed || matches.isEmpty)) {
      slashAt = null;
    }
    final bubble =
        focused &&
        slashAt == null &&
        widget.actions.isNotEmpty &&
        sel.isValid &&
        !sel.isCollapsed;

    final formula =
        widget.mathPreview &&
            focused &&
            slashAt == null &&
            !bubble &&
            sel.isValid &&
            sel.isCollapsed
        ? formulaAt(v.text, sel.baseOffset)
        : null;

    final queryChanged =
        slashAt != _slashAt || matches.length != _matches.length;
    setState(() {
      _slashAt = slashAt;
      _matches = matches;
      _bubble = bubble;
      _formula = formula;
      if (queryChanged) _index = 0;
      _index = _index.clamp(0, math.max(0, matches.length - 1));
    });

    if (_menuOpen || _bubble || _formula != null) {
      // Place once the field has laid out the new text.
      WidgetsBinding.instance.addPostFrameCallback((_) => _place());
    } else if (_portal.isShowing) {
      _portal.hide();
    }
  }

  void _place() {
    if (!mounted || !(_menuOpen || _bubble || _formula != null)) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final editable = _findEditable(box);
    if (editable == null) return;
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    final points = editable.getEndpointsForSelection(sel);
    if (points.isEmpty) return;
    Offset local(Offset p) => box.globalToLocal(editable.localToGlobal(p));
    final line = editable.preferredLineHeight;
    final maxX = math.max(0.0, box.size.width - _menuWidth);
    final caret = local(points.last.point);
    final start = local(points.first.point);
    setState(() {
      _caret = Offset(caret.dx.clamp(0, maxX), caret.dy + 4);
      _top = Offset(start.dx.clamp(0, maxX), start.dy - line - 6);
    });
    if (!_portal.isShowing) _portal.show();
  }

  static RenderEditable? _findEditable(RenderObject root) {
    if (root is RenderEditable) return root;
    RenderEditable? found;
    root.visitChildren((child) => found ??= _findEditable(child));
    return found;
  }

  void _run(SlashCommand command) {
    final at = _slashAt;
    if (at == null) return;
    final v = widget.controller.value;
    final end = v.selection.baseOffset.clamp(at, v.text.length);
    widget.controller.value = TextEditingValue(
      text: v.text.replaceRange(at, end, ''),
      selection: TextSelection.collapsed(offset: at),
    );
    command.run();
  }

  void _move(int by) {
    if (_matches.isEmpty) return;
    setState(() => _index = (_index + by) % _matches.length);
    if (!_scroll.hasClients) return;
    final top = _index * _itemHeight;
    final view = _scroll.position.viewportDimension;
    if (top < _scroll.offset) {
      _scroll.jumpTo(top);
    } else if (top + _itemHeight > _scroll.offset + view) {
      _scroll.jumpTo(top + _itemHeight - view);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (!_menuOpen) {
      // In a code block: Tab and Shift+Tab indent and outdent (the
      // selected lines, or at the cursor), Enter keeps the indentation.
      final v = widget.controller.value;
      final sel = v.selection;
      final key = e.logicalKey;
      final isTab = key == LogicalKeyboardKey.tab;
      final isEnter =
          (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) &&
          !keys.isShiftPressed;
      if ((isTab || isEnter) && sel.isValid && inCodeFence(v.text, sel.start)) {
        if (isTab) {
          final edit = indentCode(
            v.text,
            sel.start,
            sel.end,
            back: keys.isShiftPressed,
          );
          widget.controller.value = TextEditingValue(
            text: edit.text,
            selection: TextSelection(
              baseOffset: edit.start,
              extentOffset: edit.end,
            ),
          );
        } else {
          final edit = newlineInCode(v.text, sel.start, sel.end);
          widget.controller.value = TextEditingValue(
            text: edit.text,
            selection: TextSelection.collapsed(offset: edit.caret),
          );
        }
        return KeyEventResult.handled;
      }
      // Tab in a table moves between cells instead of leaving the field.
      if (e.logicalKey == LogicalKeyboardKey.tab &&
          applyTableEdit(
            widget.controller,
            (text, caret) =>
                moveTableCell(text, caret, back: keys.isShiftPressed),
          )) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.tab:
        _run(_matches[_index]);
      case LogicalKeyboardKey.escape:
        _dismissed = _slashAt;
        _update();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: _overlay,
          child: widget.child,
        ),
      ),
    );
  }

  Widget _preview(String tex, {required bool display}) => Container(
    key: const Key('math-preview'),
    constraints: const BoxConstraints(maxWidth: 560),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(Radii.medium),
      border: Border.all(color: Palette.line),
      boxShadow: const [
        BoxShadow(
          color: Color(0x40000000),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: mathView(
        tex,
        display: display,
        fontSize: display ? 19 : 18,
        quiet: true, // half-typed LaTeX shows faint, not red
      ),
    ),
  );

  Widget _overlay(BuildContext context) {
    final Widget content;
    final Offset offset;
    final Alignment anchor;
    if (_menuOpen) {
      content = _menu();
      offset = _caret;
      anchor = Alignment.topLeft;
    } else if (_bubble) {
      content = _bubbleBar();
      offset = _top;
      anchor = Alignment.bottomLeft;
    } else if (_formula case final f?) {
      // Only to look at: clicks go through to the text.
      content = IgnorePointer(child: _preview(f.tex, display: f.display));
      offset = f.display ? _caret : _top;
      anchor = f.display ? Alignment.topLeft : Alignment.bottomLeft;
    } else {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        offset: offset,
        followerAnchor: anchor,
        // Clicks on the menu count as inside the field, so it keeps focus
        // and its selection.
        child: TextFieldTapRegion(child: content),
      ),
    );
  }

  BoxDecoration get _panel => BoxDecoration(
    color: Palette.raised,
    borderRadius: BorderRadius.circular(Radii.medium),
    border: Border.all(color: Palette.line),
    boxShadow: const [
      BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 4)),
    ],
  );

  Widget _menu() {
    return Material(
      key: const Key('slash-menu'),
      type: MaterialType.transparency,
      child: Container(
        width: _menuWidth,
        decoration: _panel,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _menuMaxHeight),
          child: ListView.builder(
            controller: _scroll,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemExtent: _itemHeight,
            itemCount: _matches.length,
            itemBuilder: (context, i) => _item(_matches[i], i == _index),
          ),
        ),
      ),
    );
  }

  Widget _item(SlashCommand c, bool selected) {
    return InkWell(
      key: Key('slash-${c.name}'),
      onTap: () => _run(c),
      onHover: (on) {
        if (on) setState(() => _index = _matches.indexOf(c));
      },
      child: Container(
        color: selected ? Palette.selected : null,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            SizedBox(width: 30, height: 22, child: Center(child: c.leading)),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text(
                c.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: TextSize.ui, color: Palette.text),
              ),
            ),
            const SizedBox(width: 8),
            // Long names (`/indefiniteintegral`) shorten rather than push
            // the row past the menu.
            Flexible(
              flex: 2,
              child: Text(
                '/${c.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: TextSize.tiny, color: Palette.faint),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubbleBar() {
    return Material(
      key: const Key('selection-bubble'),
      type: MaterialType.transparency,
      child: Container(
        decoration: _panel,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final a in widget.actions)
              IconButton(
                key: a.key,
                tooltip: a.tooltip,
                onPressed: a.run,
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: Palette.muted,
                icon: Icon(a.icon),
              ),
          ],
        ),
      ),
    );
  }
}

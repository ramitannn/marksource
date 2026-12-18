import 'package:flutter/gestures.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Invisible drag strip laid over the seam between two panes. Shows an accent
/// line while hovered or dragged. [axis] is the drag direction:
/// horizontal resizes widths, vertical resizes heights. Double-click resets.
class ResizeHandle extends StatefulWidget {
  const ResizeHandle({
    super.key,
    required this.onDrag,
    this.axis = Axis.horizontal,
    this.onStart,
    this.onEnd,
    this.onReset,
  });

  final ValueChanged<double> onDrag;
  final Axis axis;
  final VoidCallback? onStart;
  final VoidCallback? onEnd;
  final VoidCallback? onReset;

  @override
  State<ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<ResizeHandle> {
  bool _hover = false;
  bool _active = false;

  void _start() {
    setState(() => _active = true);
    widget.onStart?.call();
  }

  void _end() {
    setState(() => _active = false);
    widget.onEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    final lit = _hover || _active;

    return MouseRegion(
      cursor: horizontal
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onDoubleTap: widget.onReset,
        onHorizontalDragStart: horizontal ? (_) => _start() : null,
        onHorizontalDragUpdate: horizontal
            ? (d) => widget.onDrag(d.delta.dx)
            : null,
        onHorizontalDragEnd: horizontal ? (_) => _end() : null,
        onVerticalDragStart: horizontal ? null : (_) => _start(),
        onVerticalDragUpdate: horizontal
            ? null
            : (d) => widget.onDrag(d.delta.dy),
        onVerticalDragEnd: horizontal ? null : (_) => _end(),
        child: Center(
          child: Container(
            width: horizontal ? 2 : null,
            height: horizontal ? null : 2,
            color: lit
                ? Palette.accent.withValues(alpha: 0.8)
                : Colors.transparent,
          ),
        ),
      ),
    );
  }
}

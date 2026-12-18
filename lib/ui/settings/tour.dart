import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/ui/settings/guide.dart' show withHotkeys;
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One stop of the tour: the widget to point at (the first key found on
/// screen wins, so a step can name the title bar's button and the
/// toolbar's), what it is and what to do, and the section to show first.
/// No target, or none on screen, shows the card in the middle.
typedef TourStep = ({
  List<String> targets,
  String title,
  String text,
  Section? section,
});

/// The tour, in the method's order. `{action}` names the user's own keys.
const List<TourStep> tourSteps = [
  (
    targets: [],
    title: 'A quick tour',
    text:
        'This shows where things are and what to click. Next (or the right '
        'arrow) moves on, Back goes back, the x or Esc ends the tour.',
    section: null,
  ),
  (
    targets: ['slipbox-switcher'],
    title: 'Your slipbox',
    text:
        'A slipbox is a folder of notes. Click its name to switch to another, '
        'make a new one or open a folder.',
    section: null,
  ),
  (
    targets: ['quick-capture-bar', 'ribbon-capture'],
    title: 'Quick capture',
    text:
        'Click the bolt, or press {quickCapture} from anywhere, to jot a '
        'thought. Enter saves it to the inbox and clears the box for the '
        'next one. Nothing else is asked.',
    section: null,
  ),
  (
    targets: ['nav-capture'],
    title: 'Capture page',
    text:
        'For a longer thought. Type / for headings, lists, formulas, tables '
        'and figures, and #word to add a keyword. {saveCapture} saves.',
    section: Section.capture,
  ),
  (
    targets: ['nav-inbox'],
    title: 'Inbox',
    text:
        'Everything you capture waits here, oldest first, with a count. The '
        'aim is an empty inbox: promote each note or discard it.',
    section: Section.inbox,
  ),
  (
    targets: ['start-inbox', 'nav-inbox'],
    title: 'Process inbox',
    text:
        'Click Process inbox to open the oldest note. In the list, hover a '
        'note for Promote (rewrite it as a permanent note) or Discard.',
    section: Section.inbox,
  ),
  (
    targets: ['nav-sources'],
    title: 'Reference notes',
    text:
        'One per book or article: author, title, year and its PDF, which '
        'opens in the built-in reader. Add one with {addReference}.',
    section: Section.sources,
  ),
  (
    targets: ['nav-literature'],
    title: 'Literature notes',
    text:
        'What a source says, briefly and in your own words. Write one from a '
        'reference note; it always cites its source.',
    section: Section.literature,
  ),
  (
    targets: ['nav-notes'],
    title: 'Permanent notes',
    text:
        'One idea each, standing on its own. Promote makes them, and asks '
        'for at least one link to another note, with a reason. That '
        'friction is what builds the slipbox.',
    section: Section.notes,
  ),
  (
    targets: ['nav-folders'],
    title: 'Folders',
    text:
        'Every note by folder. Drag notes onto a folder to move them; '
        'right-click a folder for New subfolder, Rename and Delete.',
    section: Section.folders,
  ),
  (
    targets: ['nav-search'],
    title: 'Search',
    text:
        'Click here or press {search}. Every word must appear; #word searches '
        'keywords. Click a keyword chip on a note to list its notes.',
    section: null,
  ),
  (
    targets: ['nav-graph'],
    title: 'Graph',
    text:
        'Every note and its links ({graph}), to spot clusters and loose '
        'notes. Click a dot to open the note.',
    section: Section.graph,
  ),
  (
    targets: ['nav-ai'],
    title: 'AI slipbox',
    text:
        'Short entries Claude reads when they help: facts, rules, your '
        'projects. Suggestions from Claude appear here to accept or discard.',
    section: Section.ai,
  ),
  (
    targets: ['settings-bar', 'ribbon-settings', 'nav-settings'],
    title: 'Settings',
    text:
        'Themes, fonts, hotkeys and your slipboxes ({settings}). Under AI '
        'slipbox, Install connects the Claude Code commands, each explained '
        'there with an example to copy.',
    section: null,
  ),
  (
    targets: [],
    title: 'That is the tour',
    text:
        'The guide ({guide}) explains the method step by step, and can show '
        'you around again. Start by capturing a thought.',
    section: Section.capture,
  ),
];

/// Starts the tour over the app in [overlay]. Closes Settings first; with
/// unsaved text open it does not start, since moving between sections
/// would ask to discard it.
void startTour(OverlayState overlay, AppState state) {
  if (state.hasUnsavedText) {
    state.showNotice('Save or cancel your edit first, then start the tour.');
    return;
  }
  state.closeSettings();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => TourOverlay(state: state, onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

/// The tour on screen: the app dimmed except a cut-out around the target,
/// and a card beside it. It takes every click and key while it runs, so
/// the app's shortcuts cannot fire underneath.
class TourOverlay extends StatefulWidget {
  const TourOverlay({super.key, required this.state, required this.onDone});

  final AppState state;
  final VoidCallback onDone;

  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> {
  int _at = 0;
  Rect? _hole;
  Size? _size;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _go(0);
    // autofocus yields to whatever the app had focused; take the keys.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _go(int i) {
    final step = tourSteps[i];
    final state = widget.state;
    if (step.section != null && state.section != step.section) {
      state.select(step.section!);
    }
    // Process inbox shows only with no note open.
    if (step.targets.contains('start-inbox') && state.openNoteId != null) {
      state.closeNote();
    }
    setState(() => _at = i);
    _locateAfterFrame();
  }

  void _locateAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _hole = _locate(tourSteps[_at].targets));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// The target's rectangle in this overlay's coordinates (through the
  /// app's zoom), or null when none is laid out on screen.
  Rect? _locate(List<String> targets) {
    final me = context.findRenderObject() as RenderBox?;
    final root = WidgetsBinding.instance.rootElement;
    if (me == null || !me.hasSize || root == null) return null;
    for (final name in targets) {
      final key = Key(name);
      RenderBox? found;
      void visit(Element e) {
        if (found != null) return;
        if (e.widget.key == key) {
          final r = e.renderObject;
          if (r is RenderBox && r.attached && r.hasSize) found = r;
          return;
        }
        e.visitChildElements(visit);
      }

      root.visitChildElements(visit);
      final box = found;
      if (box == null || box.size.isEmpty) continue;
      final a = me.globalToLocal(box.localToGlobal(Offset.zero));
      final b = me.globalToLocal(
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      final rect = Rect.fromPoints(a, b);
      if (rect.overlaps(Offset.zero & me.size)) return rect.inflate(4);
    }
    return null;
  }

  void _next() => _at == tourSteps.length - 1 ? widget.onDone() : _go(_at + 1);

  void _back() {
    if (_at > 0) _go(_at - 1);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyDownEvent || e is KeyRepeatEvent) {
      final k = e.logicalKey;
      if (k == LogicalKeyboardKey.escape) {
        widget.onDone();
      } else if (k == LogicalKeyboardKey.arrowRight ||
          k == LogicalKeyboardKey.enter) {
        _next();
      } else if (k == LogicalKeyboardKey.arrowLeft) {
        _back();
      }
    }
    return KeyEventResult.handled; // nothing reaches the app meanwhile
  }

  @override
  Widget build(BuildContext context) {
    final step = tourSteps[_at];
    final last = _at == tourSteps.length - 1;
    return LayoutBuilder(
      builder: (context, box) {
        // A resized window moves the target: find it again.
        if (_size != box.biggest) {
          _size = box.biggest;
          _locateAfterFrame();
        }
        final hole = _hole;
        return Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Stack(
            key: const Key('tour'),
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {}, // the app underneath stays still
                  child: CustomPaint(
                    painter: _Shade(hole: hole, ring: Palette.accent),
                  ),
                ),
              ),
              CustomSingleChildLayout(
                delegate: _CardPlace(hole),
                child: _Card(
                  step: step,
                  at: _at,
                  last: last,
                  onBack: _at > 0 ? _back : null,
                  onNext: _next,
                  onSkip: widget.onDone,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Dims everything except [hole], which gets an accent ring.
class _Shade extends CustomPainter {
  _Shade({required this.hole, required this.ring});

  final Rect? hole;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    final shade = Paint()..color = Palette.scrim;
    if (h == null) {
      canvas.drawPath(all, shade);
      return;
    }
    final cut = RRect.fromRectAndRadius(h, const Radius.circular(8));
    canvas.drawPath(
      Path.combine(PathOperation.difference, all, Path()..addRRect(cut)),
      shade,
    );
    canvas.drawRRect(
      cut,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Shade old) => old.hole != hole || old.ring != ring;
}

/// Puts the card beside the target: right of it, else left, else below,
/// else above, kept inside the window; centred when there is no target.
class _CardPlace extends SingleChildLayoutDelegate {
  _CardPlace(this.hole);

  final Rect? hole;
  static const _gap = 14.0;
  static const _margin = 12.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    maxWidth: (c.maxWidth - 2 * _margin).clamp(0, 360),
    maxHeight: c.maxHeight - 2 * _margin,
  );

  @override
  Offset getPositionForChild(Size size, Size card) {
    final h = hole;
    double clampX(double x) => x.clamp(
      _margin,
      (size.width - card.width - _margin).clamp(_margin, double.infinity),
    );
    double clampY(double y) => y.clamp(
      _margin,
      (size.height - card.height - _margin).clamp(_margin, double.infinity),
    );
    if (h == null) {
      return Offset(
        (size.width - card.width) / 2,
        (size.height - card.height) / 2,
      );
    }
    if (h.right + _gap + card.width <= size.width - _margin) {
      return Offset(h.right + _gap, clampY(h.top));
    }
    if (h.left - _gap - card.width >= _margin) {
      return Offset(h.left - _gap - card.width, clampY(h.top));
    }
    if (h.bottom + _gap + card.height <= size.height - _margin) {
      return Offset(clampX(h.left), h.bottom + _gap);
    }
    return Offset(clampX(h.left), clampY(h.top - _gap - card.height));
  }

  @override
  bool shouldRelayout(_CardPlace old) => old.hole != hole;
}

class _Card extends StatelessWidget {
  const _Card({
    required this.step,
    required this.at,
    required this.last,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
  });

  final TourStep step;
  final int at;
  final bool last;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('tour-card'),
    color: Palette.raised,
    elevation: 8,
    borderRadius: BorderRadius.circular(Radii.large),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  step.title,
                  key: const Key('tour-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: TextSize.lead,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                key: const Key('tour-skip'),
                tooltip: 'End the tour (Esc)',
                visualDensity: VisualDensity.compact,
                onPressed: onSkip,
                icon: Icon(Icons.close, size: 18, color: Palette.muted),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Flexible(
            child: SingleChildScrollView(
              child: Text(withHotkeys(step.text), style: TextStyles.body),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '${at + 1} of ${tourSteps.length}',
                maxLines: 1,
                style: TextStyles.meta,
              ),
              const Spacer(),
              if (onBack != null)
                TextButton(
                  key: const Key('tour-back'),
                  onPressed: onBack,
                  style: TextButton.styleFrom(foregroundColor: Palette.muted),
                  child: const Text('Back'),
                ),
              const SizedBox(width: 4),
              FilledButton(
                key: const Key('tour-next'),
                onPressed: onNext,
                child: Text(last ? 'Done' : 'Next'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

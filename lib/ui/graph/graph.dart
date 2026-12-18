import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/graph/graph_sim.dart';
import 'package:marksource/ui/theme/colors.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Graph of the open note and its neighbours within [depth] links.
class LocalGraph extends StatelessWidget {
  const LocalGraph({
    super.key,
    required this.state,
    required this.centreId,
    required this.depth,
    this.quiet = false,
  });

  final AppState state;
  final String centreId;
  final int depth;

  /// Dots and lines only: see [ForceGraph.quiet].
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    // Breadth-first search over links in both directions, recording depth.
    final links = state.vault.links;
    final depths = <String, int>{centreId: 0};
    var frontier = [centreId];
    for (var d = 1; d <= depth && frontier.isNotEmpty; d++) {
      final next = <String>[];
      for (final id in frontier) {
        for (final l in links) {
          final other = l.fromId == id
              ? l.toId
              : (l.toId == id ? l.fromId : null);
          if (other != null && !depths.containsKey(other)) {
            depths[other] = d;
            next.add(other);
          }
        }
      }
      frontier = next;
    }
    return NoteGraph(
      paintKey: const Key('local-graph'),
      state: state,
      ids: depths.keys.toList(),
      depths: depths,
      centreId: centreId,
      emptyText: 'No links yet, so nothing sits around this note.',
      hint: 'Click a note to open it. Drag to rearrange.',
      quiet: quiet,
    );
  }
}

/// One node in a [ForceGraph]: a note, an AI vault entry, a tag.
class GraphItem {
  const GraphItem({
    required this.id,
    required this.label,
    this.color,
    this.hollow = false,
    this.small = false,
    this.detail,
  });

  final String id;
  final String label;

  /// Fill colour; null draws the neutral grey.
  final Color? color;

  /// Drawn as a ring (unprocessed fleeting notes).
  final bool hollow;

  /// A minor node (a tag): smaller dot, never sized by its links.
  final bool small;

  /// Shown at the bottom while hovered; defaults to [label].
  final String? detail;
}

/// An undirected edge between two [GraphItem] ids.
typedef GraphLink = (String, String);

/// Force-directed graph of [items] and [links], drawn with a hand-rolled
/// simulation (no package).
///
/// Layout is [GraphSim] (graph_sim.dart). A graph opens already settled
/// as far as a short time budget allows, so it does not swirl into place.
class ForceGraph extends StatefulWidget {
  const ForceGraph({
    super.key,
    required this.items,
    required this.links,
    required this.onOpen,
    this.depths,
    this.centreId,
    this.selectedId,
    this.interactive = false,
    this.paintKey,
    this.emptyText = 'Nothing to show.',
    this.hint = 'Click to open.',
    this.quiet = false,
  });

  final List<GraphItem> items;
  final List<GraphLink> links;

  /// Called with the id of a clicked node (never the centre).
  final void Function(String id) onOpen;

  /// Distance from the centre, used to seed rings. Null seeds a spiral.
  final Map<String, int>? depths;

  /// Pinned in the middle and never opened on click (it is already open).
  final String? centreId;

  /// Highlighted with a ring, e.g. the item open beside the graph.
  final String? selectedId;

  /// Wheel zoom, drag empty space to pan, labels only when zoomed in.
  final bool interactive;
  final Key? paintKey;
  final String emptyText;
  final String hint;

  /// Dots and lines only, for a small graph beside other content: no hint
  /// line and no labels, except the name of the dot under the pointer.
  final bool quiet;

  /// Large graphs lay out on a worker isolate. Tests that drive a large
  /// graph frame by frame turn this off, since a worker answers in real
  /// time, outside the test's clock.
  static bool layoutOnWorker = true;

  @override
  State<ForceGraph> createState() => _ForceGraphState();
}

/// The note graph: notes as nodes, links as edges, colour from the note's
/// own colour or its first coloured keyword, fleeting notes hollow.
class NoteGraph extends StatelessWidget {
  const NoteGraph({
    super.key,
    required this.state,
    required this.ids,
    this.depths,
    this.centreId,
    this.selectedId,
    this.interactive = false,
    this.paintKey,
    this.emptyText = 'Nothing to show.',
    this.hint = 'Click a note to open it.',
    this.quiet = false,
  });

  final AppState state;
  final List<String> ids;
  final Map<String, int>? depths;
  final String? centreId;
  final String? selectedId;
  final bool interactive;
  final Key? paintKey;
  final String emptyText;
  final String hint;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    final items = <GraphItem>[
      for (final id in ids)
        if (vault.byId(id) case final n?)
          GraphItem(
            id: n.id,
            label: n.label,
            color: vault.displayColor(n),
            hollow: n.type == NoteType.fleeting,
            detail: '${n.type.noun}: ${n.label}',
          ),
    ];
    final present = {for (final i in items) i.id};
    final links = <GraphLink>[
      for (final l in vault.links)
        if (present.contains(l.fromId) && present.contains(l.toId))
          (l.fromId, l.toId),
    ];
    return ForceGraph(
      items: items,
      links: links,
      onOpen: state.open,
      depths: depths,
      centreId: centreId,
      selectedId: selectedId,
      interactive: interactive,
      quiet: quiet,
      paintKey: paintKey,
      emptyText: emptyText,
      hint: hint,
    );
  }
}

/// A node as drawn: its item, where it is (copied from the [GraphSim]
/// after each step) and its index in the simulation's arrays.
class _Node {
  _Node(this.item, Offset at) : x = at.dx, y = at.dy;

  GraphItem item;
  double x, y;
  int index = 0;
  int degree = 0;

  Offset get pos => Offset(x, y);
  set pos(Offset p) {
    x = p.dx;
    y = p.dy;
  }
}

/// An edge holds its two nodes, so the painter does not look them up by id.
class _Edge {
  const _Edge(this.a, this.b);

  final _Node a;
  final _Node b;
}

class _ForceGraphState extends State<ForceGraph> with TickerProviderStateMixin {
  /// The layout (graph_sim.dart): run here for graphs up to
  /// [GraphSim.largeGraph] nodes, on a worker isolate ([_worker]) above, so
  /// a large graph settling never holds up hovering, panning or the rest of
  /// the app.
  GraphSim? _sim;
  GraphSimWorker? _worker;

  /// Temperature to raise the worker's layout to with its next step.
  double _reheatTo = 0;

  late final Ticker _ticker = createTicker((_) => _step());

  /// Eases [_scale] towards [_targetScale] after a wheel or trackpad
  /// scroll, keeping [_zoomWorld] under [_zoomAt], as Obsidian's graph does.
  late final Ticker _zoomTicker = createTicker(_zoomFrame);
  double _targetScale = 1;
  Offset _zoomAt = Offset.zero;
  Offset _zoomWorld = Offset.zero;
  Duration _zoomLast = Duration.zero;
  final Map<String, _Node> _nodes = {};
  List<_Node> _list = const [];

  /// Laid-out labels, reused across frames: text layout is the costliest
  /// part of a frame. Keyed by note id plus everything that changes the
  /// label's look.
  final Map<String, TextPainter> _labels = {};
  final List<_Edge> _edges = [];
  String _signature = '';
  double _alpha = 1;
  double _scale = 1;
  Offset _pan = Offset.zero;
  bool _userView = false; // zoomed or panned by hand: stop auto-fitting
  bool _fitted = false; // first fit snaps; later ones ease
  bool _reduceMotion = false;
  bool _started = false;
  String? _hovered;
  String? _dragging;
  bool _panning = false;
  Offset _origin = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_started) {
      _started = true;
      _rebuildGraph();
    }
  }

  @override
  void didUpdateWidget(ForceGraph old) {
    super.didUpdateWidget(old);
    _rebuildGraph();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _zoomTicker.dispose();
    _worker?.dispose();
    for (final tp in _labels.values) {
      tp.dispose();
    }
    super.dispose();
  }

  /// Recomputes nodes and edges. Keeps positions of nodes still present so
  /// a change elsewhere does not scramble the layout.
  void _rebuildGraph() {
    final byId = {for (final i in widget.items) i.id: i};
    final ids = [for (final i in widget.items) i.id];
    final signature =
        '${widget.centreId}|${widget.links.length}|${ids.join(',')}';
    if (signature == _signature) {
      // Same shape: only labels or colours may have changed.
      for (final n in _list) {
        n.item = byId[n.item.id] ?? n.item;
      }
      return;
    }
    _signature = signature;
    _byId = byId;

    final previous = Map.of(_nodes);
    final kept = ids.where(previous.containsKey).length;
    _nodes.clear();
    final depths = widget.depths;
    if (depths != null) {
      // Rings by depth so the first frame is already tidy.
      final byDepth = <int, List<String>>{};
      for (final id in ids) {
        byDepth.putIfAbsent(depths[id] ?? 1, () => []).add(id);
      }
      for (final entry in byDepth.entries) {
        final ids = entry.value;
        for (var i = 0; i < ids.length; i++) {
          final angle = 2 * math.pi * i / ids.length + entry.key * 0.6;
          _add(
            ids[i],
            previous,
            Offset(math.cos(angle), math.sin(angle)) * (entry.key * 120.0),
          );
        }
      }
    } else {
      // Sunflower spiral: even spread for any count.
      const golden = 2.39996;
      for (var i = 0; i < ids.length; i++) {
        final r = 40.0 * math.sqrt(i + 0.5);
        _add(
          ids[i],
          previous,
          Offset(math.cos(i * golden), math.sin(i * golden)) * r,
        );
      }
    }
    _list = _nodes.values.toList();

    _edges.clear();
    final seen = <String>{};
    for (final (a, b) in widget.links) {
      if (a == b) continue;
      final na = _nodes[a], nb = _nodes[b];
      if (na == null || nb == null) continue;
      final key = a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';
      if (!seen.add(key)) continue;
      _edges.add(_Edge(na, nb));
      na.degree++;
      nb.degree++;
    }

    // Arrays for the simulation, in node order.
    final n = _list.length;
    final xs = Float64List(n), ys = Float64List(n);
    for (var i = 0; i < n; i++) {
      final node = _list[i]..index = i;
      xs[i] = node.x;
      ys[i] = node.y;
    }
    final ea = Int32List(_edges.length), eb = Int32List(_edges.length);
    for (var e = 0; e < _edges.length; e++) {
      ea[e] = _edges[e].a.index;
      eb[e] = _edges[e].b.index;
    }
    final pinned = _nodes[widget.centreId]?.index ?? -1;
    // Most notes already placed (one added, a filter changed): warm the
    // layout a little instead of shaking all of it.
    _alpha = kept > 0 && kept * 2 >= n ? 0.3 : 1;
    _reheatTo = 0;
    if (n > GraphSim.largeGraph &&
        ForceGraph.layoutOnWorker &&
        !_reduceMotion &&
        !(_worker?.failed ?? false)) {
      _sim = null;
      (_worker ??= GraphSimWorker(onStep: _applyStep)).start(
        xs,
        ys,
        ea,
        eb,
        pinned: pinned,
        alpha: _alpha,
        settle: _workerSettle,
      );
    } else {
      _worker?.dispose();
      _worker = null;
      final sim = _sim = GraphSim(
        x: xs,
        y: ys,
        edgeA: ea,
        edgeB: eb,
        pinned: pinned,
        alpha: _alpha,
      );
      // Settle before the first frame: a few hundred notes take a few
      // milliseconds, so the graph opens still rather than bouncing.
      sim.settle(_settleBudget);
      _copyPositions(sim);
    }
    if (_reduceMotion) {
      while (_alpha > GraphSim.minAlpha) {
        _simulate();
      }
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  Map<String, GraphItem> _byId = {};

  /// Time spent settling a graph laid out here before it is first drawn
  /// (a one-off cost, on the UI thread), and on the worker for a large one
  /// (off it; the seeded layout shows meanwhile).
  static const _settleBudget = Duration(milliseconds: 16);
  static const _workerSettle = Duration(milliseconds: 250);

  void _add(String id, Map<String, _Node> previous, Offset seed) {
    final item = _byId[id];
    if (item == null) return;
    _nodes[id] = _Node(item, previous[id]?.pos ?? seed);
  }

  /// One step here (small graphs), positions copied to the nodes.
  void _simulate() {
    final sim = _sim;
    if (sim == null) return;
    sim.dragging = _nodes[_dragging]?.index ?? -1;
    sim.step();
    _copyPositions(sim);
  }

  void _copyPositions(GraphSim sim) {
    for (final node in _list) {
      node
        ..x = sim.x[node.index]
        ..y = sim.y[node.index];
    }
    _alpha = sim.alpha;
  }

  /// A step done by the worker: its positions, drawn on the next frame.
  void _applyStep(Float64List xy, double alpha) {
    if (!mounted || xy.length != _list.length * 2) return;
    final held = _nodes[_dragging];
    for (final node in _list) {
      if (identical(node, held)) continue; // the pointer has it
      node
        ..x = xy[node.index * 2]
        ..y = xy[node.index * 2 + 1];
    }
    _alpha = alpha;
    setState(() {});
  }

  void _step() {
    final worker = _worker;
    if (worker != null && !worker.failed) {
      if (!worker.busy) {
        final held = _nodes[_dragging];
        worker.request(
          dragging: held?.index ?? -1,
          dx: held?.x ?? 0,
          dy: held?.y ?? 0,
          reheat: _reheatTo,
        );
        _reheatTo = 0;
      }
      if (_alpha < GraphSim.minAlpha && _dragging == null && !worker.busy) {
        _ticker.stop();
      }
      return;
    }
    if (worker != null && worker.failed && _sim == null) {
      // The worker could not start: simulate here instead.
      _signature = '';
      _rebuildGraph();
      return;
    }
    _simulate();
    if (_alpha < GraphSim.minAlpha && _dragging == null) _ticker.stop();
    setState(() {});
  }

  void _reheat() {
    _alpha = math.max(_alpha, 0.3);
    _sim?.reheat();
    _reheatTo = 0.3;
    if (!_reduceMotion && !_ticker.isActive) _ticker.start();
  }

  Offset _toWorld(Offset screen) => (screen - _origin - _pan) / _scale;

  static double radiusOf(_Node n, bool centre) => centre
      ? 9
      : n.item.small
      ? 3.5
      : 5 + 1.6 * math.sqrt(n.degree.toDouble());

  String? _hit(Offset screen) {
    // In world units, without an Offset per node.
    final wx = (screen.dx - _origin.dx - _pan.dx) / _scale;
    final wy = (screen.dy - _origin.dy - _pan.dy) / _scale;
    String? best;
    var bestDist = double.infinity;
    for (final n in _list) {
      final dx = n.x - wx, dy = n.y - wy;
      final d = math.sqrt(dx * dx + dy * dy) * _scale;
      final reach = radiusOf(n, n.item.id == widget.centreId) * _scale + 8;
      if (d < reach && d < bestDist) {
        best = n.item.id;
        bestDist = d;
      }
    }
    return best;
  }

  void _fitScale(Size size) {
    if (_userView || _dragging != null || _list.isEmpty) return;
    var maxX = 1.0, maxY = 1.0;
    for (final n in _list) {
      maxX = math.max(maxX, n.x.abs());
      maxY = math.max(maxY, n.y.abs());
    }
    const margin = 70.0; // room for labels
    final target = math
        .min(
          1.0,
          math.min(
            (size.width / 2 - margin) / maxX,
            (size.height / 2 - margin) / maxY,
          ),
        )
        .clamp(widget.interactive ? 0.1 : 0.3, 1.0);
    // The first fit snaps: easing in from 1x on opening read as a bounce.
    _scale += (target - _scale) * (_reduceMotion || !_fitted ? 1 : 0.15);
    _fitted = true;
    _pan = Offset.zero;
  }

  static const _minScale = 0.1, _maxScale = 3.0;

  /// Zoom by [factor] around [at]. Sets a target the view eases to, so a
  /// burst of wheel notches reads as one smooth glide rather than jumps.
  void _zoom(Offset at, double factor) {
    if (!_zoomTicker.isActive) _targetScale = _scale;
    _targetScale = (_targetScale * factor).clamp(_minScale, _maxScale);
    _zoomAt = at;
    // The world point under the pointer as drawn now, so the glide pivots
    // on what the user is looking at even mid-animation.
    _zoomWorld = _toWorld(at);
    _userView = true;
    if (_reduceMotion) {
      _applyZoom(_targetScale);
      return;
    }
    if (!_zoomTicker.isActive) {
      _zoomLast = Duration.zero;
      _zoomTicker.start();
    }
  }

  void _applyZoom(double scale) {
    setState(() {
      _scale = scale;
      _pan = _zoomAt - _origin - _zoomWorld * _scale;
    });
  }

  void _zoomFrame(Duration elapsed) {
    final dt = (elapsed - _zoomLast).inMicroseconds / 1e6;
    _zoomLast = elapsed;
    // Exponential ease, frame-rate independent: about 90% of the way in
    // 0.2 s. Eased in log space so zooming in and out feel the same.
    final k = 1 - math.exp(-dt / 0.085);
    final now = math.log(_scale), goal = math.log(_targetScale);
    if ((goal - now).abs() < 0.002) {
      _zoomTicker.stop();
      _applyZoom(_targetScale);
      return;
    }
    _applyZoom(math.exp(now + (goal - now) * k));
  }

  void _fit() {
    _zoomTicker.stop();
    setState(() => _userView = false);
  }

  /// How visible labels are at the current zoom: none zoomed out, fading
  /// in between [_labelFadeFrom] and [_labelFadeTo], full beyond.
  static const _labelFadeFrom = 0.55, _labelFadeTo = 0.9;
  double get _labelOpacity {
    if (!widget.interactive) return 1;
    final t = ((_scale - _labelFadeFrom) / (_labelFadeTo - _labelFadeFrom))
        .clamp(0.0, 1.0);
    return t * t * (3 - 2 * t); // smoothstep
  }

  @override
  Widget build(BuildContext context) {
    final hoveredItem = _hovered == null ? null : _nodes[_hovered]?.item;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _origin = size.center(Offset.zero);
        _fitScale(size);

        Widget canvas = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final hit = _hit(d.localPosition);
            if (hit != null && hit != widget.centreId) widget.onOpen(hit);
          },
          onPanStart: (d) {
            _dragging = _hit(d.localPosition);
            _panning = _dragging == null && widget.interactive;
            if (_dragging != null) _reheat();
          },
          onPanUpdate: (d) {
            if (_panning) {
              setState(() {
                _userView = true;
                _pan += d.delta;
              });
              return;
            }
            final n = _dragging == null ? null : _nodes[_dragging];
            if (n == null) return;
            setState(() {
              n.pos = _toWorld(d.localPosition);
              final sim = _sim;
              if (sim != null) {
                sim.x[n.index] = n.x;
                sim.y[n.index] = n.y;
                sim.vx[n.index] = 0;
                sim.vy[n.index] = 0;
              }
            });
            _reheat();
          },
          onPanEnd: (_) {
            _dragging = null;
            _panning = false;
          },
          // The graph repaints every frame while it moves or is hovered;
          // the boundary keeps that from repainting the rest of the window.
          child: RepaintBoundary(
            child: CustomPaint(
              key: widget.paintKey,
              size: size,
              painter: _GraphPainter(
                nodes: _list,
                edges: _edges,
                centreId: widget.centreId,
                selectedId: widget.selectedId,
                hovered: _hovered,
                origin: _origin + _pan,
                scale: _scale,
                labelOpacity: _labelOpacity,
                labels: _labels,
                quiet: widget.quiet,
              ),
            ),
          ),
        );
        if (widget.interactive) {
          canvas = Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                // A mouse notch is about 100 px (a 14% step); trackpads
                // send many small deltas and zoom in proportion.
                final dy = e.scrollDelta.dy.clamp(-300.0, 300.0);
                _zoom(e.localPosition, math.exp(-dy * 0.0015));
              }
            },
            child: canvas,
          );
        }

        return Stack(
          children: [
            MouseRegion(
              cursor: _hovered != null
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              onHover: (e) {
                final hit = _hit(e.localPosition);
                if (hit != _hovered) setState(() => _hovered = hit);
              },
              onExit: (_) => setState(() => _hovered = null),
              child: canvas,
            ),
            if (!widget.quiet || hoveredItem != null)
              Positioned(
                left: 16,
                bottom: 14,
                right: 16,
                child: IgnorePointer(
                  child: Text(
                    _nodes.length <= 1 && widget.centreId != null ||
                            _nodes.isEmpty
                        ? widget.emptyText
                        : hoveredItem != null
                        ? (hoveredItem.detail ?? hoveredItem.label)
                        : widget.hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.meta,
                  ),
                ),
              ),
            if (widget.interactive && _userView)
              Positioned(
                right: 12,
                bottom: 8,
                child: TextButton.icon(
                  key: const Key('graph-fit'),
                  onPressed: _fit,
                  style: TextButton.styleFrom(
                    foregroundColor: Palette.muted,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.fit_screen_outlined, size: 16),
                  label: const Text('Fit'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.nodes,
    required this.edges,
    required this.centreId,
    required this.selectedId,
    required this.hovered,
    required this.origin,
    required this.scale,
    required this.labelOpacity,
    required this.labels,
    this.quiet = false,
  });

  /// Labels only for the hovered dot (the hint line names it).
  final bool quiet;

  final List<_Node> nodes;
  final List<_Edge> edges;
  final String? centreId;
  final String? selectedId;
  final String? hovered;

  /// Screen position of the world origin (centre plus pan).
  final Offset origin;
  final double scale;

  /// Opacity of ordinary labels (0 hides them). Labels of the open,
  /// selected, hovered and hovered-neighbour notes always show in full.
  final double labelOpacity;
  final Map<String, TextPainter> labels;

  /// How far past the edge of the view a node still counts as visible: its
  /// dot or label may reach in.
  static const _margin = 120.0;

  @override
  void paint(Canvas canvas, Size size) {
    final ox = origin.dx, oy = origin.dy, s = scale;
    const left = -_margin, top = -_margin;
    final right = size.width + _margin, bottom = size.height + _margin;

    // When a node is hovered, everything not touching it recedes.
    final focus = <String>{};
    final dimming = hovered != null;
    if (dimming) {
      focus.add(hovered!);
      for (final e in edges) {
        if (e.a.item.id == hovered) focus.add(e.b.item.id);
        if (e.b.item.id == hovered) focus.add(e.a.item.id);
      }
    }

    // Edges in two batched draw calls (plain, then the hovered note's),
    // skipping any whose box misses the view.
    final plain = Float32List(edges.length * 4);
    final active = <double>[];
    var count = 0;
    for (final e in edges) {
      final ax = ox + e.a.x * s, ay = oy + e.a.y * s;
      final bx = ox + e.b.x * s, by = oy + e.b.y * s;
      if ((ax < left && bx < left) ||
          (ax > right && bx > right) ||
          (ay < top && by < top) ||
          (ay > bottom && by > bottom)) {
        continue;
      }
      if (dimming && (e.a.item.id == hovered || e.b.item.id == hovered)) {
        active.addAll([ax, ay, bx, by]);
      } else {
        plain
          ..[count++] = ax
          ..[count++] = ay
          ..[count++] = bx
          ..[count++] = by;
      }
    }
    if (count > 0) {
      canvas.drawRawPoints(
        PointMode.lines,
        Float32List.sublistView(plain, 0, count),
        Paint()
          ..strokeWidth = 1
          // Light enough to read as a web between the dots.
          ..color = Palette.muted.withValues(alpha: dimming ? 0.12 : 0.32),
      );
    }
    if (active.isNotEmpty) {
      canvas.drawRawPoints(
        PointMode.lines,
        Float32List.fromList(active),
        Paint()
          ..strokeWidth = 1.6
          ..color = Palette.accent.withValues(alpha: 0.75),
      );
    }

    // Dots batched by colour and size: one round-capped point draw per
    // group instead of one circle per note. Sizes are rounded to half a
    // pixel so the groups stay few. Hollow notes get a paper-coloured
    // centre in a second pass.
    // Pass 1: which nodes are on screen, and each one's group: colour (with
    // fade) and diameter in half pixels, packed into one int so no object is
    // made per node. Pass 2 fills one fixed-size float buffer per group.
    final visible = <_Node>[];
    final keys = <int>[];
    final counts = <int, int>{};
    final holeCounts = <int, int>{};
    // Dots shrink with the zoom (to a floor), so a zoomed-out graph of
    // thousands reads as texture rather than one grey blob.
    final rScale = (s * 1.6).clamp(0.3, 1.0);
    for (final n in nodes) {
      final px = ox + n.x * s, py = oy + n.y * s;
      if (px < left || px > right || py < top || py > bottom) continue;
      final id = n.item.id;
      final r = _ForceGraphState.radiusOf(n, id == centreId) * rScale;
      final half = (r * 4).round(); // diameter in half pixels
      final fade = dimming && !focus.contains(id) ? 0.3 : 1.0;
      final fill =
          n.item.color ?? (id == hovered ? Palette.text : Palette.muted);
      final key = fill.withValues(alpha: fade).toARGB32() * 256 + half;
      visible.add(n);
      keys.add(key);
      counts[key] = (counts[key] ?? 0) + 1;
      // Too small to show a hole: a tiny ring reads as a dark speck.
      if (n.item.hollow && half >= 16) {
        holeCounts[half - 8] = (holeCounts[half - 8] ?? 0) + 1;
      }
    }
    final buffers = {
      for (final MapEntry(:key, :value) in counts.entries)
        key: Float32List(value * 2),
    };
    final holeBuffers = {
      for (final MapEntry(:key, :value) in holeCounts.entries)
        key: Float32List(value * 2),
    };
    final fill = <int, int>{};
    final holeFill = <int, int>{};
    for (var i = 0; i < visible.length; i++) {
      final n = visible[i];
      final px = ox + n.x * s, py = oy + n.y * s;
      final key = keys[i];
      final at = fill[key] ?? 0;
      buffers[key]!
        ..[at] = px
        ..[at + 1] = py;
      fill[key] = at + 2;
      final half = key % 256;
      if (n.item.hollow && half >= 16) {
        final h = half - 8;
        final hat = holeFill[h] ?? 0;
        holeBuffers[h]!
          ..[hat] = px
          ..[hat + 1] = py;
        holeFill[h] = hat + 2;
      }
    }
    for (final MapEntry(:key, value: points) in buffers.entries) {
      canvas.drawRawPoints(
        PointMode.points,
        points,
        Paint()
          ..color = Color(key ~/ 256)
          ..strokeWidth = (key % 256) / 2
          ..strokeCap = StrokeCap.round,
      );
    }
    final paper = Palette.paper;
    for (final MapEntry(:key, value: points) in holeBuffers.entries) {
      canvas.drawRawPoints(
        PointMode.points,
        points,
        Paint()
          ..color = paper
          ..strokeWidth = key / 2
          ..strokeCap = StrokeCap.round,
      );
    }

    // Rings and labels for visible nodes only. A ring marks the open note;
    // a fainter one the hovered note.
    // Labels drawn this frame; the rest of the cache is released below.
    final used = <String>{};
    final fadeLabels = labelOpacity > 0.01;
    final faded = <(TextPainter, Offset)>[];
    final solid = <(TextPainter, Offset)>[];
    for (final n in visible) {
      final id = n.item.id;
      final isCentre = id == centreId;
      final marked = isCentre || id == selectedId;
      final hot = id == hovered;
      final always = marked || hot || focus.contains(id);
      if (quiet && !hot) {
        if (marked) {
          // Still ring the open note, without its name.
          final r = _ForceGraphState.radiusOf(n, isCentre) * rScale;
          canvas.drawCircle(
            Offset(ox + n.x * s, oy + n.y * s),
            r + 3,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Palette.accent,
          );
        }
        continue;
      }
      if (!always && !fadeLabels) continue;
      final r = _ForceGraphState.radiusOf(n, isCentre) * rScale;
      final p = Offset(ox + n.x * s, oy + n.y * s);
      final fade = dimming && !focus.contains(id) ? 0.3 : 1.0;
      if (marked || hot) {
        canvas.drawCircle(
          p,
          r + 3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = marked ? 2 : 1.2
            ..color = (marked ? Palette.accent : Palette.text).withValues(
              alpha: marked ? fade : 0.6,
            ),
        );
      }
      final label = n.item.label;
      final bright = marked || hot;
      final key = '$id|$label|$bright|$marked|$fade|${Palette.version}';
      final tp = labels[key] ??= _layoutLabel(label, bright, marked, fade);
      used.add(key);
      final at = p + Offset(-tp.width / 2, r + 5);
      if (always || labelOpacity >= 0.99) {
        solid.add((tp, at));
      } else {
        faded.add((tp, at));
      }
    }
    // Fading labels share one translucent layer, so the cached layouts are
    // reused at any opacity and the layer exists only mid-fade.
    if (faded.isNotEmpty) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, labelOpacity),
      );
      for (final (tp, at) in faded) {
        tp.paint(canvas, at);
      }
      canvas.restore();
    }
    // Full-strength labels (open, hovered and their neighbours) on top.
    for (final (tp, at) in solid) {
      tp.paint(canvas, at);
    }
    _trimLabels(used);
  }

  /// Keeps the label cache close to what the view shows. Each laid-out
  /// label holds a paragraph in memory, so thousands of them cost real RAM.
  /// Labels drawn this frame ([used]) always stay; others stay while there
  /// is slack (panning back and forth reuses them) and go once the cache is
  /// over twice what is shown, plus a little. Zoomed out, with no labels
  /// shown, the cache empties. A fixed cap used to clear everything, which
  /// at 5,000 notes laid every label out again on every frame.
  void _trimLabels(Set<String> used) {
    final limit = used.length * 2 + 200;
    if (labels.length <= limit) return;
    final stale = [
      for (final k in labels.keys)
        if (!used.contains(k)) k,
    ];
    for (final k in stale) {
      labels.remove(k)?.dispose();
    }
  }

  TextPainter _layoutLabel(
    String label,
    bool bright,
    bool marked,
    double fade,
  ) {
    return TextPainter(
      text: TextSpan(
        text: label.length > 28 ? '${label.substring(0, 27)}...' : label,
        style: TextStyle(
          fontSize: TextSize.meta,
          color: (bright ? Palette.text : Palette.muted).withValues(
            alpha: fade,
          ),
          fontWeight: marked ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: 200);
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}

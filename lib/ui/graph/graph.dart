import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/look/colors.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Graph of the open note and its neighbours within [depth] links.
class LocalGraph extends StatelessWidget {
  const LocalGraph({
    super.key,
    required this.state,
    required this.centreId,
    required this.depth,
  });

  final AppState state;
  final String centreId;
  final int depth;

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
/// Repulsion is all-pairs up to 150 nodes, then neighbouring grid cells
/// only, so a few thousand nodes stay smooth.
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
      paintKey: paintKey,
      emptyText: emptyText,
      hint: hint,
    );
  }
}

class _Node {
  _Node(this.item, this.pos);

  GraphItem item;
  Offset pos;
  Offset vel = Offset.zero;
  Offset force = Offset.zero;
  int degree = 0;
}

class _Edge {
  const _Edge(this.a, this.b);

  final String a;
  final String b;
}

class _ForceGraphState extends State<ForceGraph>
    with SingleTickerProviderStateMixin {
  // Simulation constants, tuned for up to a few hundred notes.
  static const _repulsion = 9000.0;
  static const _spring = 0.04;
  static const _restLength = 110.0;
  static const _gravity = 0.012;
  static const _damping = 0.82;
  static const _cooling = 0.985;
  static const _minAlpha = 0.01;

  late final Ticker _ticker = createTicker((_) => _step());
  final Map<String, _Node> _nodes = {};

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
      for (final n in _nodes.values) {
        n.item = byId[n.item.id] ?? n.item;
      }
      return;
    }
    _signature = signature;
    _byId = byId;

    final previous = Map.of(_nodes);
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

    _edges.clear();
    final seen = <String>{};
    for (final (a, b) in widget.links) {
      if (a == b) continue;
      if (!_nodes.containsKey(a) || !_nodes.containsKey(b)) continue;
      final key = ([a, b]..sort()).join('|');
      if (!seen.add(key)) continue;
      _edges.add(_Edge(a, b));
      _nodes[a]!.degree++;
      _nodes[b]!.degree++;
    }

    _alpha = 1;
    if (_reduceMotion) {
      while (_alpha > _minAlpha) {
        _simulate();
      }
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  Map<String, GraphItem> _byId = {};

  void _add(String id, Map<String, _Node> previous, Offset seed) {
    final item = _byId[id];
    if (item == null) return;
    _nodes[id] = _Node(item, previous[id]?.pos ?? seed);
  }

  void _simulate() {
    final list = _nodes.values.toList();
    for (final n in list) {
      n.force = -n.pos * _gravity;
    }
    if (list.length <= _exactLimit) {
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          _repel(list[i], list[j]);
        }
      }
    } else {
      _repelNearby(list);
    }
    for (final e in _edges) {
      final a = _nodes[e.a]!, b = _nodes[e.b]!;
      final delta = b.pos - a.pos;
      final d = math.max(delta.distance, 0.01);
      final f = delta / d * ((d - _restLength) * _spring);
      a.force += f;
      b.force -= f;
    }
    for (final n in list) {
      if (n.item.id == widget.centreId || n.item.id == _dragging) continue;
      n.vel = (n.vel + n.force * _alpha) * _damping;
      n.pos += n.vel;
    }
    _alpha *= _cooling;
  }

  // Up to this many nodes every pair repels (exact). Above it, only nodes
  // in neighbouring grid cells do: repulsion falls with distance squared,
  // so the far pairs barely matter, and this turns O(n^2) into about O(n).
  static const _exactLimit = 150;
  static const _cell = 320.0;

  static void _repel(_Node a, _Node b) {
    final delta = a.pos - b.pos;
    final d2 = math.max(delta.distanceSquared, 25.0);
    final f = delta / math.sqrt(d2) * (_repulsion / d2);
    a.force += f;
    b.force -= f;
  }

  static void _repelNearby(List<_Node> list) {
    final grid = <(int, int), List<_Node>>{};
    for (final n in list) {
      final key = ((n.pos.dx / _cell).floor(), (n.pos.dy / _cell).floor());
      (grid[key] ??= []).add(n);
    }
    // Each cell against itself and four forward neighbours, so every
    // pair of nearby nodes is visited once.
    const forward = [(1, 0), (-1, 1), (0, 1), (1, 1)];
    for (final MapEntry(key: (cx, cy), value: cell) in grid.entries) {
      for (var i = 0; i < cell.length; i++) {
        for (var j = i + 1; j < cell.length; j++) {
          _repel(cell[i], cell[j]);
        }
      }
      for (final (dx, dy) in forward) {
        final other = grid[(cx + dx, cy + dy)];
        if (other == null) continue;
        for (final a in cell) {
          for (final b in other) {
            _repel(a, b);
          }
        }
      }
    }
  }

  void _step() {
    _simulate();
    if (_alpha < _minAlpha && _dragging == null) _ticker.stop();
    setState(() {});
  }

  void _reheat() {
    _alpha = math.max(_alpha, 0.3);
    if (!_reduceMotion && !_ticker.isActive) _ticker.start();
  }

  Offset _toScreen(Offset world) => _origin + _pan + world * _scale;
  Offset _toWorld(Offset screen) => (screen - _origin - _pan) / _scale;

  static double radiusOf(_Node n, bool centre) => centre
      ? 9
      : n.item.small
      ? 3.5
      : 5 + 1.6 * math.sqrt(n.degree.toDouble());

  String? _hit(Offset screen) {
    String? best;
    var bestDist = double.infinity;
    for (final n in _nodes.values) {
      final d = (_toScreen(n.pos) - screen).distance;
      final reach = radiusOf(n, n.item.id == widget.centreId) * _scale + 8;
      if (d < reach && d < bestDist) {
        best = n.item.id;
        bestDist = d;
      }
    }
    return best;
  }

  void _fitScale(Size size) {
    if (_userView || _dragging != null || _nodes.isEmpty) return;
    var maxX = 1.0, maxY = 1.0;
    for (final n in _nodes.values) {
      maxX = math.max(maxX, n.pos.dx.abs());
      maxY = math.max(maxY, n.pos.dy.abs());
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
    _scale += (target - _scale) * (_reduceMotion ? 1 : 0.15);
    _pan = Offset.zero;
  }

  void _zoom(Offset at, double factor) {
    final world = _toWorld(at);
    setState(() {
      _userView = true;
      _scale = (_scale * factor).clamp(0.1, 3.0);
      _pan = at - _origin - world * _scale;
    });
  }

  void _fit() => setState(() => _userView = false);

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
              n.vel = Offset.zero;
            });
            _reheat();
          },
          onPanEnd: (_) {
            _dragging = null;
            _panning = false;
          },
          child: CustomPaint(
            key: widget.paintKey,
            size: size,
            painter: _GraphPainter(
              nodes: _nodes.values.toList(),
              edges: _edges,
              lookup: _nodes,
              centreId: widget.centreId,
              selectedId: widget.selectedId,
              hovered: _hovered,
              toScreen: _toScreen,
              scale: _scale,
              allLabels: !widget.interactive || _scale >= 0.75,
              labels: _labels,
            ),
          ),
        );
        if (widget.interactive) {
          canvas = Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                _zoom(e.localPosition, e.scrollDelta.dy > 0 ? 0.9 : 1 / 0.9);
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
    required this.lookup,
    required this.centreId,
    required this.selectedId,
    required this.hovered,
    required this.toScreen,
    required this.scale,
    required this.allLabels,
    required this.labels,
  });

  final List<_Node> nodes;
  final List<_Edge> edges;
  final Map<String, _Node> lookup;
  final String? centreId;
  final String? selectedId;
  final String? hovered;
  final Offset Function(Offset) toScreen;
  final double scale;
  final bool allLabels;
  final Map<String, TextPainter> labels;

  @override
  void paint(Canvas canvas, Size size) {
    // When a node is hovered, everything not touching it recedes.
    final focus = <String>{};
    if (hovered != null) {
      focus.add(hovered!);
      for (final e in edges) {
        if (e.a == hovered) focus.add(e.b);
        if (e.b == hovered) focus.add(e.a);
      }
    }
    bool dimmed(String id) => hovered != null && !focus.contains(id);

    for (final e in edges) {
      final a = lookup[e.a]!, b = lookup[e.b]!;
      final active = hovered != null && (e.a == hovered || e.b == hovered);
      final paint = Paint()
        ..strokeWidth = active ? 1.6 : 1
        ..color = active
            ? Palette.accent.withValues(alpha: 0.75)
            : Palette.border.withValues(alpha: hovered != null ? 0.4 : 1);
      canvas.drawLine(toScreen(a.pos), toScreen(b.pos), paint);
    }

    for (final n in nodes) {
      final id = n.item.id;
      final isCentre = id == centreId;
      final marked = isCentre || id == selectedId;
      final r = _ForceGraphState.radiusOf(n, isCentre) * scale.clamp(0.6, 1.0);
      final p = toScreen(n.pos);
      final fade = dimmed(id) ? 0.3 : 1.0;
      final own = n.item.color;

      final fill = own ?? (id == hovered ? Palette.text : Palette.muted);
      canvas.drawCircle(p, r, Paint()..color = fill.withValues(alpha: fade));
      // Fleeting notes are drawn hollow: unprocessed, not yet part of the web.
      if (n.item.hollow) {
        canvas.drawCircle(
          p,
          r - 2,
          Paint()..color = Palette.paper.withValues(alpha: fade),
        );
      }
      // A ring marks the open note; a fainter one the hovered note.
      if (marked || id == hovered) {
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

      if (!allLabels && !marked && !focus.contains(id)) continue;
      final label = n.item.label;
      final bright = marked || id == hovered;
      final key = '$id|$label|$bright|$marked|$fade|${Palette.version}';
      final tp = labels[key] ??= _layoutLabel(label, bright, marked, fade);
      tp.paint(canvas, p + Offset(-tp.width / 2, r + 5));
    }
  }

  TextPainter _layoutLabel(
    String label,
    bool bright,
    bool marked,
    double fade,
  ) {
    // A stale entry per look change is fine; cap the cache so it cannot grow
    // without bound over a long session.
    if (labels.length > 4000) {
      for (final tp in labels.values) {
        tp.dispose();
      }
      labels.clear();
    }
    return TextPainter(
      text: TextSpan(
        text: label.length > 28 ? '${label.substring(0, 27)}...' : label,
        style: TextStyle(
          fontSize: 12,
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

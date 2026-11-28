import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';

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

/// Force-directed graph of [ids] and the links among them, drawn with a
/// hand-rolled simulation (no package). Node colour comes from the note's
/// own colour, else its first coloured keyword.
///
/// Repulsion is all-pairs, fine for a few hundred notes. Past that, add a
/// Barnes-Hut grid before anything else.
class NoteGraph extends StatefulWidget {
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

  /// Distance from the centre, used to seed rings. Null seeds a spiral.
  final Map<String, int>? depths;

  /// Pinned in the middle and never opened on click (it is already open).
  final String? centreId;

  /// Highlighted with a ring, e.g. the note open beside the global graph.
  final String? selectedId;

  /// Wheel zoom, drag empty space to pan, labels only when zoomed in.
  final bool interactive;
  final Key? paintKey;
  final String emptyText;
  final String hint;

  @override
  State<NoteGraph> createState() => _NoteGraphState();
}

class _Node {
  _Node(this.note, this.pos);

  final Note note;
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

class _NoteGraphState extends State<NoteGraph>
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
  void didUpdateWidget(NoteGraph old) {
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
    final vault = widget.state.vault;
    final signature =
        '${widget.centreId}|${vault.links.length}|${widget.ids.join(',')}';
    if (signature == _signature) return;
    _signature = signature;

    final previous = Map.of(_nodes);
    _nodes.clear();
    final depths = widget.depths;
    if (depths != null) {
      // Rings by depth so the first frame is already tidy.
      final byDepth = <int, List<String>>{};
      for (final id in widget.ids) {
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
      for (var i = 0; i < widget.ids.length; i++) {
        final r = 40.0 * math.sqrt(i + 0.5);
        _add(
          widget.ids[i],
          previous,
          Offset(math.cos(i * golden), math.sin(i * golden)) * r,
        );
      }
    }

    _edges.clear();
    final seen = <String>{};
    for (final l in vault.links) {
      if (l.fromId == l.toId) continue;
      if (!_nodes.containsKey(l.fromId) || !_nodes.containsKey(l.toId)) {
        continue;
      }
      final key = ([l.fromId, l.toId]..sort()).join('|');
      if (!seen.add(key)) continue;
      _edges.add(_Edge(l.fromId, l.toId));
      _nodes[l.fromId]!.degree++;
      _nodes[l.toId]!.degree++;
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

  void _add(String id, Map<String, _Node> previous, Offset seed) {
    final note = widget.state.vault.byId(id);
    if (note == null) return;
    _nodes[id] = _Node(note, previous[id]?.pos ?? seed);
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
      if (n.note.id == widget.centreId || n.note.id == _dragging) continue;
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

  static double radiusOf(_Node n, bool centre) =>
      centre ? 9 : 5 + 1.6 * math.sqrt(n.degree.toDouble());

  String? _hit(Offset screen) {
    String? best;
    var bestDist = double.infinity;
    for (final n in _nodes.values) {
      final d = (_toScreen(n.pos) - screen).distance;
      final reach = radiusOf(n, n.note.id == widget.centreId) * _scale + 8;
      if (d < reach && d < bestDist) {
        best = n.note.id;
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
    final hoveredNote = _hovered == null ? null : _nodes[_hovered]?.note;
    final vault = widget.state.vault;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _origin = size.center(Offset.zero);
        _fitScale(size);

        Widget canvas = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final hit = _hit(d.localPosition);
            if (hit != null && hit != widget.centreId) {
              widget.state.open(hit);
            }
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
              colorOf: vault.displayColor,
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
                      : hoveredNote != null
                      ? '${hoveredNote.type.noun}: ${hoveredNote.label}'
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
    required this.colorOf,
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
  final Color? Function(Note) colorOf;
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
      final id = n.note.id;
      final isCentre = id == centreId;
      final marked = isCentre || id == selectedId;
      final r = _NoteGraphState.radiusOf(n, isCentre) * scale.clamp(0.6, 1.0);
      final p = toScreen(n.pos);
      final fade = dimmed(id) ? 0.3 : 1.0;
      final own = colorOf(n.note);

      final fill = own ?? (id == hovered ? Palette.text : Palette.muted);
      canvas.drawCircle(p, r, Paint()..color = fill.withValues(alpha: fade));
      // Fleeting notes are drawn hollow: unprocessed, not yet part of the web.
      if (n.note.type == NoteType.fleeting) {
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
      final label = n.note.label;
      final bright = marked || id == hovered;
      final key = '$id|$label|$bright|$marked|$fade';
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

import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';

/// Force-directed graph of the open note and its neighbours within
/// [depth] links. Deliberately local: a whole-vault graph is out of scope
/// (see CLAUDE.md, market gaps).
class LocalGraph extends StatefulWidget {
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
  State<LocalGraph> createState() => _LocalGraphState();
}

class _Node {
  _Node(this.note, this.depth, this.pos);

  final Note note;
  final int depth;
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

class _LocalGraphState extends State<LocalGraph>
    with SingleTickerProviderStateMixin {
  // Simulation constants, tuned for neighbourhoods of up to ~60 notes.
  static const _repulsion = 9000.0;
  static const _spring = 0.04;
  static const _restLength = 110.0;
  static const _gravity = 0.012;
  static const _damping = 0.82;
  static const _cooling = 0.985;
  static const _minAlpha = 0.01;

  late final Ticker _ticker = createTicker((_) => _step());
  final Map<String, _Node> _nodes = {};
  final List<_Edge> _edges = [];
  String _signature = '';
  double _alpha = 1;
  double _scale = 1;
  bool _reduceMotion = false;
  bool _started = false;
  String? _hovered;
  String? _dragging;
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
  void didUpdateWidget(LocalGraph old) {
    super.didUpdateWidget(old);
    _rebuildGraph();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// Recomputes nodes and edges from the vault. Keeps positions of nodes that
  /// are still present so a change elsewhere does not scramble the layout.
  void _rebuildGraph() {
    final vault = widget.state.vault;
    final signature =
        '${widget.centreId}|${widget.depth}|${vault.notes.length}|${vault.links.length}';
    if (signature == _signature) return;
    _signature = signature;

    // Breadth-first search over links in both directions, recording depth.
    final depths = <String, int>{widget.centreId: 0};
    var frontier = [widget.centreId];
    for (var d = 1; d <= widget.depth && frontier.isNotEmpty; d++) {
      final next = <String>[];
      for (final id in frontier) {
        for (final l in vault.links) {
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

    // Seed new nodes on rings by depth so the first frame is already tidy.
    final byDepth = <int, List<String>>{};
    for (final e in depths.entries) {
      byDepth.putIfAbsent(e.value, () => []).add(e.key);
    }
    final previous = Map.of(_nodes);
    _nodes.clear();
    for (final entry in byDepth.entries) {
      final ids = entry.value;
      for (var i = 0; i < ids.length; i++) {
        final note = vault.byId(ids[i]);
        if (note == null) continue;
        final angle = 2 * math.pi * i / ids.length + entry.key * 0.6;
        final seed =
            Offset(math.cos(angle), math.sin(angle)) * (entry.key * 120.0);
        _nodes[note.id] = _Node(
          note,
          entry.key,
          previous[note.id]?.pos ?? seed,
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

  void _simulate() {
    final list = _nodes.values.toList();
    for (final n in list) {
      n.force = -n.pos * _gravity;
    }
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        final a = list[i], b = list[j];
        final delta = a.pos - b.pos;
        final d2 = math.max(delta.distanceSquared, 25.0);
        final f = delta / math.sqrt(d2) * (_repulsion / d2);
        a.force += f;
        b.force -= f;
      }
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

  void _step() {
    _simulate();
    if (_alpha < _minAlpha && _dragging == null) _ticker.stop();
    setState(() {});
  }

  void _reheat() {
    _alpha = math.max(_alpha, 0.3);
    if (!_reduceMotion && !_ticker.isActive) _ticker.start();
  }

  Offset _toScreen(Offset world) => _origin + world * _scale;
  Offset _toWorld(Offset screen) => (screen - _origin) / _scale;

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
    if (_dragging != null || _nodes.isEmpty) return;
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
        .clamp(0.3, 1.0);
    _scale += (target - _scale) * (_reduceMotion ? 1 : 0.15);
  }

  @override
  Widget build(BuildContext context) {
    final hoveredNote = _hovered == null ? null : _nodes[_hovered]?.note;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _origin = size.center(Offset.zero);
        _fitScale(size);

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
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final hit = _hit(d.localPosition);
                  if (hit != null && hit != widget.centreId) {
                    widget.state.open(hit);
                  }
                },
                onPanStart: (d) {
                  _dragging = _hit(d.localPosition);
                  if (_dragging != null) _reheat();
                },
                onPanUpdate: (d) {
                  final n = _dragging == null ? null : _nodes[_dragging];
                  if (n == null) return;
                  setState(() {
                    n.pos = _toWorld(d.localPosition);
                    n.vel = Offset.zero;
                  });
                  _reheat();
                },
                onPanEnd: (_) => _dragging = null,
                child: CustomPaint(
                  key: const Key('local-graph'),
                  size: size,
                  painter: _GraphPainter(
                    nodes: _nodes.values.toList(),
                    edges: _edges,
                    lookup: _nodes,
                    centreId: widget.centreId,
                    hovered: _hovered,
                    toScreen: _toScreen,
                    scale: _scale,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 14,
              right: 16,
              child: IgnorePointer(
                child: Text(
                  _nodes.length <= 1
                      ? 'No links yet, so nothing sits around this note.'
                      : hoveredNote != null
                      ? '${hoveredNote.type.noun}: ${hoveredNote.label}'
                      : 'Click a note to open it. Drag to rearrange.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.meta,
                ),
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
    required this.hovered,
    required this.toScreen,
    required this.scale,
  });

  final List<_Node> nodes;
  final List<_Edge> edges;
  final Map<String, _Node> lookup;
  final String centreId;
  final String? hovered;
  final Offset Function(Offset) toScreen;
  final double scale;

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
      final r = _LocalGraphState.radiusOf(n, isCentre) * scale.clamp(0.6, 1.0);
      final p = toScreen(n.pos);
      final fade = dimmed(id) ? 0.3 : 1.0;

      final fill = isCentre
          ? Palette.accent
          : id == hovered
          ? Palette.text
          : Palette.muted;
      canvas.drawCircle(p, r, Paint()..color = fill.withValues(alpha: fade));
      // Fleeting notes are drawn hollow: unprocessed, not yet part of the web.
      if (n.note.type == NoteType.fleeting && !isCentre) {
        canvas.drawCircle(
          p,
          r - 2,
          Paint()..color = Palette.paper.withValues(alpha: fade),
        );
      }

      final label = n.note.label;
      final tp = TextPainter(
        text: TextSpan(
          text: label.length > 28 ? '${label.substring(0, 27)}...' : label,
          style: TextStyle(
            fontSize: 12,
            color: (isCentre || id == hovered ? Palette.text : Palette.muted)
                .withValues(alpha: fade),
            fontWeight: isCentre ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: 200);
      tp.paint(canvas, p + Offset(-tp.width / 2, r + 5));
    }
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}

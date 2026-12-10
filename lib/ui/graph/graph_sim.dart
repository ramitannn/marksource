import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// The force-directed layout behind every graph, on flat arrays so it can
/// run on the UI isolate (small graphs) or on a worker ([GraphSimWorker],
/// large ones) with the same maths. Pure Dart: no Flutter.
///
/// Forces: a pull to the centre (gravity), repulsion between every pair
/// (exact up to [exactLimit] nodes, Barnes-Hut above: a quadtree where a
/// far-off cell pushes as one body at its centre of mass, O(n log n)) and a
/// spring along every edge. Motion is damped and cools each step until
/// [cold].
///
/// Kept stable on purpose (a graph that swung on opening was the bug):
/// repulsion is softened ([softening]) so two close nodes push hard but
/// never so stiffly that one step overshoots and the next throws them
/// back; each spring is shared by its ends in proportion to the other end's
/// links, as d3-force does, so a note with many links is not yanked by all
/// of them at once (stiffness summed over 60 links blew a large graph up);
/// and no node moves more than [maxSpeed] in one step.
class GraphSim {
  GraphSim({
    required this.x,
    required this.y,
    required this.edgeA,
    required this.edgeB,
    this.pinned = -1,
    this.alpha = 1,
  }) : vx = Float64List(x.length),
       vy = Float64List(x.length),
       fx = Float64List(x.length),
       fy = Float64List(x.length),
       _shareA = Float64List(edgeA.length),
       _shareB = Float64List(edgeA.length) {
    final degree = Int32List(x.length);
    for (var e = 0; e < edgeA.length; e++) {
      degree[edgeA[e]]++;
      degree[edgeB[e]]++;
    }
    for (var e = 0; e < edgeA.length; e++) {
      final da = degree[edgeA[e]], db = degree[edgeB[e]];
      // Together the two shares make the pair's pull twice one end's, as
      // before; the end with more links takes the smaller share.
      _shareA[e] = 2 * db / (da + db);
      _shareB[e] = 2 * da / (da + db);
    }
  }

  final Float64List x, y, vx, vy, fx, fy;

  /// Edge i joins node [edgeA][i] and node [edgeB][i].
  final Int32List edgeA, edgeB;

  /// How much of edge e's pull moves each end (see the class comment).
  final Float64List _shareA, _shareB;

  /// A node held still (the centre of a local graph); -1 for none.
  final int pinned;

  /// A node being dragged: held where the pointer puts it. -1 for none.
  int dragging = -1;

  /// How hot the layout is: forces are scaled by it, and it cools a little
  /// every step.
  double alpha;

  int get length => x.length;

  static const repulsion = 9000.0;
  static const gravity = 0.012;
  static const damping = 0.82;
  static const minAlpha = 0.01;
  static const exactLimit = 150;

  /// Added to every squared distance in the repulsion. Caps how stiff the
  /// push between two close nodes gets (at most repulsion / 25^3 per unit
  /// moved, well inside what one damped step can follow) while leaving
  /// nodes at their usual spacing within about 10% of the plain force.
  static const softening = 625.0;

  /// The furthest a node moves in one step: a safety net, so even a node
  /// dropped on top of another eases away instead of jumping.
  static const maxSpeed = 30.0;

  /// Cell width over distance below which a cell counts as one body.
  static const theta = 0.9;

  /// Above this many nodes: faster cooling (about 150 steps of motion, not
  /// 300) and shorter, stiffer links, which pull linked notes into a
  /// compact core so orphans settle in a ring around it.
  static const largeGraph = 1000;

  bool get large => length > largeGraph;
  bool get cold => alpha < minAlpha;

  void reheat([double to = 0.3]) => alpha = math.max(alpha, to);

  /// Steps until the layout is cold or [budget] is spent, so a graph can
  /// open already settled rather than swirl into place. Returns the steps
  /// run.
  int settle(Duration budget) {
    final watch = Stopwatch()..start();
    var steps = 0;
    while (!cold && watch.elapsed < budget) {
      step();
      steps++;
    }
    return steps;
  }

  /// One step of the simulation.
  void step() {
    final n = length;
    for (var i = 0; i < n; i++) {
      fx[i] = -x[i] * gravity;
      fy[i] = -y[i] * gravity;
    }
    if (n <= exactLimit) {
      for (var i = 0; i < n; i++) {
        for (var j = i + 1; j < n; j++) {
          var dx = x[i] - x[j], dy = y[i] - y[j];
          if (dx == 0 && dy == 0) dx = -0.1; // stacked: part them
          final d2 = dx * dx + dy * dy + softening;
          final f = repulsion / (d2 * math.sqrt(d2));
          fx[i] += dx * f;
          fy[i] += dy * f;
          fx[j] -= dx * f;
          fy[j] -= dy * f;
        }
      }
    } else {
      _repelTree();
    }
    final rest = large ? 30.0 : 110.0;
    final spring = large ? 0.15 : 0.04;
    for (var e = 0; e < edgeA.length; e++) {
      final a = edgeA[e], b = edgeB[e];
      final dx = x[b] - x[a], dy = y[b] - y[a];
      final d = math.max(math.sqrt(dx * dx + dy * dy), 0.01);
      final k = (d - rest) * spring / d;
      final ka = k * _shareA[e], kb = k * _shareB[e];
      fx[a] += dx * ka;
      fy[a] += dy * ka;
      fx[b] -= dx * kb;
      fy[b] -= dy * kb;
    }
    const max2 = maxSpeed * maxSpeed;
    for (var i = 0; i < n; i++) {
      if (i == pinned || i == dragging) continue;
      var nx = (vx[i] + fx[i] * alpha) * damping;
      var ny = (vy[i] + fy[i] * alpha) * damping;
      final v2 = nx * nx + ny * ny;
      if (v2 > max2) {
        final cut = maxSpeed / math.sqrt(v2);
        nx *= cut;
        ny *= cut;
      }
      vx[i] = nx;
      vy[i] = ny;
      x[i] += nx;
      y[i] += ny;
    }
    alpha *= large ? 0.97 : 0.985;
  }

  void _repelTree() {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (var i = 0; i < length; i++) {
      if (x[i] < minX) minX = x[i];
      if (y[i] < minY) minY = y[i];
      if (x[i] > maxX) maxX = x[i];
      if (y[i] > maxY) maxY = y[i];
    }
    final size = math.max(math.max(maxX - minX, maxY - minY), 1.0) + 1;
    final root = _Quad(minX, minY, size);
    for (var i = 0; i < length; i++) {
      root.insert(this, i, 0);
    }
    for (var i = 0; i < length; i++) {
      _fx = 0;
      _fy = 0;
      _pushFrom(root, i, x[i], y[i]);
      fx[i] += _fx;
      fy[i] += _fy;
    }
  }

  // Force summed by [_pushFrom] for one node.
  double _fx = 0, _fy = 0;

  /// Adds the repulsion of everything in [q] on node [i] at ([px], [py]) to
  /// [_fx]/[_fy] (one-sided: every node takes its own turn, so each pair
  /// still counts both ways).
  void _pushFrom(_Quad q, int i, double px, double py) {
    final kids = q.kids;
    if (kids == null) {
      for (final b in q.bodies) {
        if (b == i) continue;
        var dx = px - x[b], dy = py - y[b];
        if (dx == 0 && dy == 0) dx = i < b ? -0.1 : 0.1; // stacked
        final d2 = dx * dx + dy * dy + softening;
        final f = repulsion / (d2 * math.sqrt(d2));
        _fx += dx * f;
        _fy += dy * f;
      }
      return;
    }
    final dx = px - q.cx, dy = py - q.cy;
    final d2 = dx * dx + dy * dy;
    if (q.size * q.size < theta * theta * d2) {
      final soft = d2 + softening;
      final f = repulsion * q.mass / (soft * math.sqrt(soft));
      _fx += dx * f;
      _fy += dy * f;
      return;
    }
    for (final k in kids) {
      if (k != null) _pushFrom(k, i, px, py);
    }
  }
}

/// A square of the Barnes-Hut quadtree: its nodes' count and centre of
/// mass, and either up to one body (or several stacked at the depth limit)
/// or four children.
class _Quad {
  _Quad(this.x, this.y, this.size);

  final double x, y, size;
  int mass = 0;
  double cx = 0, cy = 0;
  List<int> bodies = [];
  List<_Quad?>? kids;

  static const _maxDepth = 24;

  void insert(GraphSim s, int i, int depth) {
    final px = s.x[i], py = s.y[i];
    cx = (cx * mass + px) / (mass + 1);
    cy = (cy * mass + py) / (mass + 1);
    mass++;
    if (kids == null) {
      if (bodies.isEmpty || depth >= _maxDepth) {
        bodies.add(i);
        return;
      }
      kids = List.filled(4, null);
      final old = bodies;
      bodies = [];
      for (final b in old) {
        _child(s, b, depth);
      }
    }
    _child(s, i, depth);
  }

  void _child(GraphSim s, int i, int depth) {
    final half = size / 2;
    final right = s.x[i] >= x + half, down = s.y[i] >= y + half;
    final k = (right ? 1 : 0) + (down ? 2 : 0);
    final kid = kids![k] ??= _Quad(
      right ? x + half : x,
      down ? y + half : y,
      half,
    );
    kid.insert(s, i, depth + 1);
  }
}

/// Runs a [GraphSim] on its own isolate, as Obsidian runs its graph physics
/// in a Web Worker: the UI isolate only draws, so hovering and panning stay
/// smooth while a large graph settles.
///
/// One step is in flight at a time. [request] asks for the next one (with
/// the dragged node's position, if any); [onStep] receives the positions and
/// the temperature when it is done. [start] replaces the graph; answers for
/// an older one are dropped.
class GraphSimWorker {
  GraphSimWorker({required this.onStep}) {
    final replies = ReceivePort();
    _replies = replies;
    replies.listen(_onReply);
    Isolate.spawn(_main, replies.sendPort, debugName: 'Graph layout').then(
      (iso) {
        if (_closed) {
          iso.kill();
        } else {
          _isolate = iso;
        }
      },
      onError: (Object _) {
        failed = true;
      },
    );
  }

  /// Positions (x0, y0, x1, y1, ...) and alpha after a step.
  final void Function(Float64List xy, double alpha) onStep;

  late final ReceivePort _replies;
  Isolate? _isolate;
  SendPort? _send;
  bool _closed = false;

  /// The isolate could not start: the caller simulates on its own.
  bool failed = false;

  int _generation = 0;
  bool _inFlight = false;
  Object? _queuedStart;

  /// True while a step is being computed.
  bool get busy => _inFlight;

  /// A new graph: positions, edges, the pinned node and the temperature.
  /// The worker first settles it for up to [settle] ([GraphSim.settle]), so
  /// the first positions back are close to the final layout.
  void start(
    Float64List x,
    Float64List y,
    Int32List edgeA,
    Int32List edgeB, {
    int pinned = -1,
    double alpha = 1,
    Duration settle = Duration.zero,
  }) {
    _generation++;
    _inFlight = false;
    final message = [
      'start',
      _generation,
      x,
      y,
      edgeA,
      edgeB,
      pinned,
      alpha,
      settle.inMicroseconds,
    ];
    final send = _send;
    if (send == null) {
      _queuedStart = message;
    } else {
      send.send(message);
    }
  }

  /// Asks for one step. [dragging] (-1 for none) is held at ([dx], [dy]);
  /// [reheat] raises the temperature to at least that.
  void request({
    int dragging = -1,
    double dx = 0,
    double dy = 0,
    double reheat = 0,
  }) {
    final send = _send;
    if (send == null || _inFlight || _closed) return;
    _inFlight = true;
    send.send(['step', _generation, dragging, dx, dy, reheat]);
  }

  void _onReply(Object? message) {
    if (message is SendPort) {
      _send = message;
      if (_queuedStart case final start?) {
        _queuedStart = null;
        message.send(start);
      }
      return;
    }
    if (message is List && message.length == 3) {
      if (message[0] != _generation) return; // an older graph
      _inFlight = false;
      final xy = (message[1] as TransferableTypedData)
          .materialize()
          .asFloat64List();
      onStep(xy, message[2] as double);
    }
  }

  void dispose() {
    _closed = true;
    _replies.close();
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  static void _main(SendPort reply) {
    final inbox = ReceivePort();
    reply.send(inbox.sendPort);
    GraphSim? sim;
    var generation = 0;
    inbox.listen((message) {
      if (message is! List) return;
      switch (message[0]) {
        case 'start':
          generation = message[1] as int;
          sim = GraphSim(
            x: message[2] as Float64List,
            y: message[3] as Float64List,
            edgeA: message[4] as Int32List,
            edgeB: message[5] as Int32List,
            pinned: message[6] as int,
            alpha: message[7] as double,
          )..settle(Duration(microseconds: message[8] as int));
        case 'step':
          final s = sim;
          if (s == null || message[1] != generation) return;
          final dragging = message[2] as int;
          s.dragging = dragging;
          if (dragging >= 0 && dragging < s.length) {
            s.x[dragging] = message[3] as double;
            s.y[dragging] = message[4] as double;
            s.vx[dragging] = 0;
            s.vy[dragging] = 0;
          }
          final reheat = message[5] as double;
          if (reheat > 0) s.reheat(reheat);
          s.step();
          final xy = Float64List(s.length * 2);
          for (var i = 0; i < s.length; i++) {
            xy[i * 2] = s.x[i];
            xy[i * 2 + 1] = s.y[i];
          }
          reply.send([
            generation,
            TransferableTypedData.fromList([xy]),
            s.alpha,
          ]);
      }
    });
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/ui/graph/graph_sim.dart';

/// [n] nodes on a spiral, the first [linked] of them joined at random.
GraphSim _sim(int n, {int linked = 0, int links = 0, int pinned = -1}) {
  final rng = math.Random(5);
  final x = Float64List(n), y = Float64List(n);
  for (var i = 0; i < n; i++) {
    final r = 40.0 * math.sqrt(i + 0.5);
    x[i] = math.cos(i * 2.39996) * r;
    y[i] = math.sin(i * 2.39996) * r;
  }
  final a = Int32List(links), b = Int32List(links);
  for (var e = 0; e < links; e++) {
    a[e] = rng.nextInt(linked);
    b[e] = (a[e] + 1 + rng.nextInt(linked - 1)) % linked;
  }
  return GraphSim(x: x, y: y, edgeA: a, edgeB: b, pinned: pinned);
}

double _distance(GraphSim s, int i, int j) =>
    math.sqrt(math.pow(s.x[i] - s.x[j], 2) + math.pow(s.y[i] - s.y[j], 2));

void main() {
  test('a small graph settles, the pinned node stays, links pull together', () {
    final s = _sim(60, linked: 30, links: 60, pinned: 0);
    final x0 = s.x[0], y0 = s.y[0];
    var steps = 0;
    while (!s.cold && steps < 1000) {
      s.step();
      steps++;
    }
    expect(s.cold, isTrue);
    expect(steps, lessThan(400));
    expect((s.x[0], s.y[0]), (x0, y0), reason: 'pinned');
    // Linked notes sit closer together than an orphan does to them.
    var linkedSum = 0.0;
    for (var e = 0; e < s.edgeA.length; e++) {
      linkedSum += _distance(s, s.edgeA[e], s.edgeB[e]);
    }
    var orphanSum = 0.0;
    for (var i = 30; i < 60; i++) {
      orphanSum += _distance(s, i, 1);
    }
    expect(linkedSum / s.edgeA.length, lessThan(orphanSum / 30));
  });

  test('a hub with linked neighbours settles without swinging', () {
    // The shape of a real slipbox whose graph bounced on opening: a hub
    // whose neighbours also link to each other, so they get squeezed
    // together. Unsoftened repulsion threw them back and forth (229 units in
    // one step) and the fitted view pumped in and out with them.
    final s = _sim(47);
    final edges = [
      for (var i = 1; i <= 13; i++) (i, 0),
      for (final j in [5, 6, 8, 10, 12]) (14, j),
      for (var i = 35; i <= 41; i++) (i, 33),
      (42, 34),
      (43, 27),
      (43, 33),
      (43, 34),
      (44, 23),
      (44, 33),
      (45, 28),
      (45, 33),
      (45, 34),
      (46, 32),
      (46, 33),
    ];
    final sim = GraphSim(
      x: s.x,
      y: s.y,
      edgeA: Int32List.fromList([for (final e in edges) e.$1]),
      edgeB: Int32List.fromList([for (final e in edges) e.$2]),
    );
    double extent() {
      var e = 0.0;
      for (var i = 0; i < sim.length; i++) {
        e = math.max(e, math.max(sim.x[i].abs(), sim.y[i].abs()));
      }
      return e;
    }

    final extents = <double>[];
    while (!sim.cold) {
      final x0 = Float64List.fromList(sim.x), y0 = Float64List.fromList(sim.y);
      sim.step();
      for (var i = 0; i < sim.length; i++) {
        final moved = math.sqrt(
          math.pow(sim.x[i] - x0[i], 2) + math.pow(sim.y[i] - y0[i], 2),
        );
        expect(moved, lessThanOrEqualTo(GraphSim.maxSpeed + 1e-9));
      }
      extents.add(extent());
    }
    // The extent the view fits to grows, then holds: it never jumps out
    // and back.
    final top = extents.reduce(math.max);
    expect(top, lessThan(extents.first * 1.6));
    expect(extents.last, greaterThan(top * 0.9));
  });

  test('a note with many links does not blow up a large graph', () {
    final s = _sim(1500, linked: 1200, links: 1500);
    final edges = [
      for (var i = 1; i < 60; i++) (0, i),
      for (var e = 0; e < s.edgeA.length; e++) (s.edgeA[e], s.edgeB[e]),
    ];
    final sim = GraphSim(
      x: s.x,
      y: s.y,
      edgeA: Int32List.fromList([for (final e in edges) e.$1]),
      edgeB: Int32List.fromList([for (final e in edges) e.$2]),
    );
    final start = sim.x.map((v) => v.abs()).reduce(math.max);
    while (!sim.cold) {
      sim.step();
    }
    final end = sim.x.map((v) => v.abs()).reduce(math.max);
    expect(end.isFinite, isTrue);
    expect(end, lessThan(start * 2));
  });

  test('settle runs a graph cold within its budget', () {
    final s = _sim(60, linked: 30, links: 60);
    final steps = s.settle(const Duration(seconds: 5));
    expect(s.cold, isTrue);
    expect(steps, greaterThan(0));
  });

  test('a large graph (Barnes-Hut) cools in about half the steps', () {
    final s = _sim(1500, linked: 800, links: 1200);
    var steps = 0;
    while (!s.cold) {
      s.step();
      steps++;
    }
    expect(steps, lessThan(200));
    expect(s.x.every((v) => v.isFinite), isTrue);
  });

  test('the worker computes exactly what the simulation does here', () async {
    final here = _sim(1500, linked: 800, links: 1200);
    final there = _sim(1500, linked: 800, links: 1200);
    late Completer<Float64List> next;
    final worker = GraphSimWorker(onStep: (xy, alpha) => next.complete(xy));
    addTearDown(worker.dispose);
    worker.start(there.x, there.y, there.edgeA, there.edgeB);
    Float64List? xy;
    for (var step = 0; step < 5; step++) {
      next = Completer();
      // The isolate may still be starting: ask until it answers.
      while (!next.isCompleted) {
        worker.request();
        await Future.any([
          next.future,
          Future<void>.delayed(const Duration(milliseconds: 20)),
        ]);
      }
      xy = await next.future;
      here.step();
    }
    for (var i = 0; i < here.length; i++) {
      expect(xy![i * 2], here.x[i]);
      expect(xy[i * 2 + 1], here.y[i]);
    }
  });
}

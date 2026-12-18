// Temporary benchmark: time graph frames at 5,000 nodes. Not committed.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:marksource/ui/graph/graph.dart';

void main() {
  testWidgets('bench 5000', (tester) async {
    final rng = Random(1);
    const n = 5000;
    final items = [
      for (var i = 0; i < n; i++) GraphItem(id: 'n$i', label: 'Note $i'),
    ];
    final links = <GraphLink>[
      for (var i = 0; i < 7000; i++)
        ('n${rng.nextInt(n)}', 'n${rng.nextInt(n)}'),
    ];
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForceGraph(
            items: items,
            links: links,
            onOpen: (_) {},
            interactive: true,
          ),
        ),
      ),
    );
    final sw = Stopwatch()..start();
    final times = <int>[];
    for (var f = 0; f < 60; f++) {
      final t = sw.elapsedMicroseconds;
      await tester.pump(const Duration(milliseconds: 16));
      times.add(sw.elapsedMicroseconds - t);
    }
    String ms(int us) => (us / 1000).toStringAsFixed(1);
    for (final f in [0, 1, 10, 30, 59]) {
      // ignore: avoid_print
      print('frame $f: ${ms(times[f])} ms');
    }
    // ignore: avoid_print
    print('total ${ms(sw.elapsedMicroseconds)} ms over 60 frames');
  });
}

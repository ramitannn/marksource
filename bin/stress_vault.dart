// Builds a large throwaway slipbox for memory and speed checks.
//
//   dart run bin/stress_vault.dart [notes]   (default 5000)
//
// Writes Documents/_marksource/Stress <notes>/vault.json through the Vault
// API, so every method rule holds. Refuses to touch a folder that already
// exists. Open it in the app with the slipbox switcher > Open folder.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:marksource/core/vault.dart';

const _words = [
  'limit',
  'derivative',
  'integral',
  'function',
  'continuity',
  'series',
  'memory',
  'attention',
  'habit',
  'argument',
  'evidence',
  'model',
  'system',
  'feedback',
  'growth',
  'risk',
  'signal',
  'noise',
  'structure',
  'pattern',
  'reading',
  'writing',
  'method',
  'source',
  'claim',
  'context',
  'question',
];

void main(List<String> args) {
  final total = args.isEmpty ? 5000 : int.parse(args.first);
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  final dir = Directory('$home/Documents/_marksource/Stress $total');
  if (dir.existsSync()) {
    stderr.writeln('${dir.path} already exists; delete it first.');
    exit(1);
  }

  final rng = Random(42);
  String sentence() => List.generate(
    8 + rng.nextInt(10),
    (_) => _words[rng.nextInt(_words.length)],
  ).join(' ');
  String body(int paragraphs) {
    final parts = <String>[];
    for (var p = 0; p < paragraphs; p++) {
      parts.add('${sentence()}. ${sentence()}. ${sentence()}.');
      if (rng.nextInt(5) == 0) parts.add(r'$$\int_0^1 x^2\,dx = \frac{1}{3}$$');
      if (rng.nextInt(6) == 0) parts.add('- ${sentence()}\n- ${sentence()}');
    }
    return parts.join('\n\n');
  }

  // Shares: 6% references, 24% literature, 40% fleeting, 30% permanent.
  // The permanent notes are promoted from fleeting ones, leaving 10% in the inbox.
  final refs = total * 6 ~/ 100;
  final lits = total * 24 ~/ 100;
  final perms = total * 30 ~/ 100;
  final fleeting = total - refs - lits - perms; // perms of these get promoted
  final v = Vault();
  final folders = [for (var i = 0; i < 20; i++) 'Topic ${i ~/ 4}/Area $i'];
  for (final f in folders) {
    v.createFolder(f);
  }

  final refIds = <String>[];
  for (var i = 0; i < refs; i++) {
    final n = v.addReference(
      Citation(
        author: 'Author $i',
        title: 'Source title $i ${sentence()}',
        year: 1950 + rng.nextInt(75),
        sourceType: 'book',
        citationKey: 'author$i',
      ),
    );
    refIds.add(n.id);
  }
  final targets = <String>[...refIds];
  for (var i = 0; i < lits; i++) {
    final n = v.addLiterature(body(2), referenceId: refIds[rng.nextInt(refs)]);
    targets.add(n.id);
  }
  final fleetIds = <String>[];
  for (var i = 0; i < fleeting; i++) {
    fleetIds.add(v.capture(body(1)).id);
  }
  // Promote the first `perms` fleeting notes, each linked to 2-4 notes.
  for (var i = 0; i < perms; i++) {
    final links = <String, String>{};
    while (links.length < 2 + rng.nextInt(3)) {
      links[targets[rng.nextInt(targets.length)]] = sentence();
    }
    final n = v.promote(
      fleetIds[i],
      title: 'Idea $i: ${sentence()}',
      body: body(3),
      linksTo: links,
    );
    targets.add(n.id);
  }

  // Keywords and folders across every note.
  for (final id in [...targets, ...fleetIds]) {
    v.addKeywords(id, [
      for (var k = 0; k < 1 + rng.nextInt(3); k++)
        _words[rng.nextInt(_words.length)],
    ]);
    if (rng.nextInt(3) != 0) {
      v.moveToFolder(id, folders[rng.nextInt(folders.length)]);
    }
  }

  dir.createSync(recursive: true);
  final file = File('${dir.path}/vault.json')
    ..writeAsStringSync(jsonEncode(v.toJson()));
  stdout.writeln(
    'Wrote ${file.path}: ${v.notes.length} notes, '
    '${v.links.length} links, '
    '${(file.lengthSync() / 1024 / 1024).toStringAsFixed(1)} MB',
  );
}

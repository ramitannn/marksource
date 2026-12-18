// ignore_for_file: avoid_print
// Command line for the open slipbox. Writes go through Capture/, so the app
// applies them under the method rules; vault.json is never touched here.
// Its own package with no dependencies, so `dart run` builds no native hooks.
//
//   dart run bin/ms.dart add "a fleeting thought"
//   dart run bin/ms.dart find word
import 'dart:convert';
import 'dart:io';

final _sep = Platform.pathSeparator;

void main(List<String> args) {
  final text = args.skip(1).join(' ').trim();
  if (args.isEmpty || text.isEmpty || !{'add', 'find'}.contains(args[0])) {
    stderr.writeln('usage: ms add <text> | ms find <word>');
    exitCode = 64;
    return;
  }
  final dir = slipboxDir();
  if (args[0] == 'add') {
    final file = addDrop(dir, text);
    print('Dropped ${file.path}; it reaches the Inbox while the app runs.');
  } else {
    final hits = find(dir, text);
    hits.forEach(print);
    if (hits.isEmpty) exitCode = 1;
  }
}

/// The slipbox the app has open. Copies `AppConfig.system().vaultPath` and
/// `VaultStore.defaultDir` (lib/platform/), which this package cannot import
/// without pulling in the app's build hooks; test/platform/ms_cli_test.dart
/// checks they still agree.
Directory slipboxDir() {
  final env = Platform.environment;
  final config = Platform.isWindows
      ? '${env['APPDATA']}\\Marksource\\config.json'
      : '${env['HOME']}/.config/marksource/config.json';
  try {
    final p = (jsonDecode(File(config).readAsStringSync()) as Map)['vaultPath'];
    if (p is String && p.isNotEmpty) return Directory(p);
  } on Object {
    // Missing or broken config means the default, as in the app.
  }
  final home = env[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  return Directory(['$home', 'Documents', '_marksource', 'Slipbox'].join(_sep));
}

/// Writes [text] as a fleeting-note drop in [slipbox]'s `Capture/`. Temp
/// name first, so the app never reads a half-written file (it only picks up
/// `.md`).
File addDrop(Directory slipbox, String text) {
  final capture = Directory('${slipbox.path}${_sep}Capture')
    ..createSync(recursive: true);
  final stem =
      '${capture.path}${_sep}cli-${DateTime.now().microsecondsSinceEpoch}';
  final tmp = File('$stem.tmp')..writeAsStringSync('$text\n');
  return tmp.renameSync('$stem.md');
}

/// Notes in [slipbox]'s `Notes/` Markdown copy whose text contains [word],
/// any case, as paths relative to `Notes/`. Reads the copy, so it can lag
/// the app by a save.
List<String> find(Directory slipbox, String word) {
  final notes = Directory('${slipbox.path}${_sep}Notes');
  if (!notes.existsSync()) return const [];
  final needle = word.toLowerCase();
  return [
    for (final f in notes.listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.md') &&
          f.readAsStringSync().toLowerCase().contains(needle))
        f.path.substring(notes.path.length + 1),
  ]..sort();
}

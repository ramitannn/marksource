import 'dart:convert';
import 'dart:io';

import 'package:marksource/core/markdown_export.dart';

/// Keeps `<vault>/Notes` in step with the vault as Markdown files.
///
/// Safe by design: only files whose content changed are written, and only
/// files this app wrote (listed in `Notes/.marksource-export.json`) are ever
/// deleted or overwritten. A file of the user's that happens to have an
/// export file's name is left alone and reported. Folders the app created
/// are removed only when empty.
class MarkdownMirror {
  MarkdownMirror(this.vaultDir, {this.root = exportRoot});

  final Directory vaultDir;

  /// Folder this mirror owns inside the vault (`Notes`, or `AI`).
  final String root;

  /// Content last written, by relative path, so unchanged notes are not
  /// rewritten on every save.
  final Map<String, String> _written = {};
  bool _loaded = false;
  Set<String> _ownedFiles = {};
  Set<String> _ownedDirs = {};

  String _abs(String rel) =>
      '${vaultDir.path}${Platform.pathSeparator}'
      '${rel.replaceAll('/', Platform.pathSeparator)}';

  File get manifest => File(_abs('$root/.marksource-export.json'));

  /// The manifest's name before 1.4. Read when [manifest] is missing, and
  /// deleted once [manifest] has been written.
  File get legacyManifest => File(_abs('$root/.zettel-export.json'));

  void _loadManifest() {
    if (_loaded) return;
    _loaded = true;
    try {
      final source = manifest.existsSync() ? manifest : legacyManifest;
      final json = jsonDecode(source.readAsStringSync());
      if (json is Map<String, Object?>) {
        _ownedFiles = {...?(json['files'] as List?)?.whereType<String>()};
        _ownedDirs = {...?(json['dirs'] as List?)?.whereType<String>()};
      }
    } on Object {
      // No manifest yet (first export) or unreadable: own nothing.
    }
  }

  /// Writes [export]. Returns the paths skipped because a file the app did
  /// not write is in the way.
  List<String> write(MarkdownExport export) {
    _loadManifest();
    final skipped = <String>[];

    for (final dir in export.dirs) {
      Directory(_abs(dir)).createSync(recursive: true);
    }

    // Ours ignoring case: Windows sees "chain rule.md" and "Chain rule.md"
    // as one file, so a case-only rename must not look like a stranger's.
    final ownedByLower = {for (final r in _ownedFiles) r.toLowerCase(): r};
    final nowOwned = <String>{};
    for (final MapEntry(key: rel, value: content) in export.files.entries) {
      if (_written[rel] == content) {
        nowOwned.add(rel);
        continue;
      }
      final file = File(_abs(rel));
      final previous = ownedByLower[rel.toLowerCase()];
      if (previous != null && previous != rel) {
        // Case-only rename of our own file: rename it so the new case shows.
        final old = File(_abs(previous));
        if (old.existsSync()) old.renameSync(file.path);
        _written.remove(previous);
      }
      if (file.existsSync() && previous == null) {
        if (file.readAsStringSync() != content) {
          skipped.add(rel);
          continue;
        }
      } else if (!file.existsSync() || file.readAsStringSync() != content) {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(content, flush: true);
      }
      _written[rel] = content;
      nowOwned.add(rel);
    }

    // Our files that are no longer part of the export (renamed, moved,
    // discarded notes).
    // A rename that only changes case ("chain rule" to "Chain rule") is the
    // same file on Windows: deleting the old name would delete the new one.
    final keptLower = {for (final r in nowOwned) r.toLowerCase()};
    for (final rel in _ownedFiles.difference(nowOwned)) {
      if (keptLower.contains(rel.toLowerCase())) continue;
      final f = File(_abs(rel));
      if (f.existsSync()) f.deleteSync();
      _written.remove(rel);
    }

    // Our folders that are gone from the app, deepest first, when empty.
    final goneDirs = _ownedDirs.difference(export.dirs).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final keptDirsLower = {for (final d in export.dirs) d.toLowerCase()};
    for (final rel in goneDirs) {
      if (keptDirsLower.contains(rel.toLowerCase())) continue;
      final d = Directory(_abs(rel));
      if (d.existsSync() && d.listSync().isEmpty) d.deleteSync();
    }

    _ownedFiles = nowOwned;
    _ownedDirs = {...export.dirs};
    manifest.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'note':
            'Written by Marksource. Files listed here are rewritten or '
            'deleted by the app; anything else in this folder is left alone.',
        'files': _ownedFiles.toList()..sort(),
        'dirs': _ownedDirs.toList()..sort(),
      }),
    );
    try {
      if (legacyManifest.existsSync()) legacyManifest.deleteSync();
    } on Object {
      // Harmless to leave: [manifest] is read first.
    }
    return skipped;
  }
}

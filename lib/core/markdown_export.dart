// The vault as plain Markdown files: one .md per note, in folders that
// mirror the app's. Pure Dart, no file access: platform/markdown_mirror.dart
// writes the result to disk. The export is one-way; vault.json stays the
// source of truth.

import 'package:zettel_app/core/vault.dart';

/// What the export should look like on disk, relative to the vault folder,
/// with forward slashes.
class MarkdownExport {
  const MarkdownExport({required this.files, required this.dirs});

  /// Path (`Notes/Calculus/Chain rule.md`) to file content.
  final Map<String, String> files;

  /// Every folder to exist, empty ones included (`Notes`, `Notes/Calculus`).
  final Set<String> dirs;
}

const exportRoot = 'Notes';

// Built once: these run for every note on every save.
final _spaces = RegExp(r'\s+');
final _trailingDotsSpaces = RegExp(r'[. ]+$');
final _markers = RegExp(r'[#*_`>$]');
final _filesLink = RegExp(r'\]\((files/)');
final _pathSep = RegExp(r'[\\/]');
final _driveLetter = RegExp(r'^[A-Za-z]:[\\/]');

/// `[text](note:id)` (see note_links.dart); group 1 the text, 2 the id.
final _inlineNoteLink = RegExp(r'\[((?:\\.|[^\]\\])*)\]\(note:([^)\s]+)\)');

final _badName = RegExp(r'[<>:"/\\|?*\x00-\x1F#^\[\]]');
final _reserved = RegExp(
  r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
  caseSensitive: false,
);

/// A file name (without `.md`) that is safe on Windows, Linux and macOS
/// and in Obsidian wiki links (no `# ^ [ ]`).
String safeFileName(String raw) {
  var s = raw.replaceAll(_badName, ' ').replaceAll(_spaces, ' ').trim();
  if (s.length > 80) s = s.substring(0, 80).trimRight();
  s = s.replaceAll(_trailingDotsSpaces, '');
  if (s.isEmpty) s = 'Untitled';
  if (_reserved.hasMatch(s)) s = '_$s';
  return s;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Base file name for a note: its title, or for an untitled (fleeting)
/// note, its date and time and the start of its text.
String _baseName(Note n) {
  if (n.title.trim().isNotEmpty) return safeFileName(n.title);
  final c = n.created;
  final stamp =
      '${c.year}-${_two(c.month)}-${_two(c.day)} ${_two(c.hour)}${_two(c.minute)}';
  final firstLine = n.body
      .split('\n')
      .map((l) => l.replaceAll(_markers, '').trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  final words = firstLine.length > 50 ? firstLine.substring(0, 50) : firstLine;
  return safeFileName(words.isEmpty ? stamp : '$stamp $words');
}

String _yaml(String s) =>
    '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', ' ')}"';

/// Builds the whole export. File names are stable: notes are named in
/// creation order, so an earlier note keeps its name when a later one
/// would clash with it.
List<Note> _ordered(Vault v) => v.notes.toList()
  ..sort((a, b) {
    final c = a.created.compareTo(b.created);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// Path (without .md) per note id, unique per folder ignoring case.
Map<String, String> _paths(List<Note> ordered) {
  final paths = <String, String>{};
  final taken = <String>{};
  for (final n in ordered) {
    final dir = n.folder == null ? exportRoot : '$exportRoot/${n.folder}';
    final base = _baseName(n);
    var name = base;
    for (var i = 2; taken.contains('$dir/$name'.toLowerCase()); i++) {
      name = '$base ($i)';
    }
    taken.add('$dir/$name'.toLowerCase());
    paths[n.id] = '$dir/$name';
  }
  return paths;
}

/// Where note [id] sits in the export (`Notes/Calculus/Chain rule.md`),
/// relative to the vault folder; null for an unknown id.
String? exportPathOf(Vault v, String id) {
  final p = _paths(_ordered(v))[id];
  return p == null ? null : '$p.md';
}

MarkdownExport buildMarkdownExport(Vault v) {
  final ordered = _ordered(v);
  final paths = _paths(ordered);

  /// Obsidian wiki link: path from the export root, shown as the name.
  String wiki(Note n) {
    final p = paths[n.id]!.substring(exportRoot.length + 1);
    final name = p.split('/').last;
    return p == name ? '[[$name]]' : '[[$p|$name]]';
  }

  // Outgoing links grouped once, in link order: asking the vault per note
  // scans every link each time, which grows with notes x links.
  final outgoing = <String, List<Link>>{};
  for (final l in v.links) {
    (outgoing[l.fromId] ??= []).add(l);
  }

  final files = <String, String>{};
  for (final n in ordered) {
    final path = paths[n.id]!;
    // From the note's folder back up to the vault folder, for files/.
    final up = '../' * (path.split('/').length - 1);
    // Inline note links become relative links to the target's .md file
    // (percent-encoded, since names hold spaces); a link to a deleted note
    // keeps only its text.
    // Most bodies hold neither kind of link, so a plain search comes first.
    String relink(String text) {
      if (text.contains('](files/')) {
        text = text.replaceAllMapped(_filesLink, (m) => ']($up${m[1]}');
      }
      if (!text.contains('](note:')) return text;
      return text.replaceAllMapped(_inlineNoteLink, (m) {
        final target = paths[m[2]!];
        if (target == null) return m[1]!;
        final href = '$target.md'.split('/').map(Uri.encodeComponent);
        return '[${m[1]}]($up${href.join('/')})';
      });
    }

    final out = StringBuffer()
      ..writeln('---')
      ..writeln('id: ${_yaml(n.id)}')
      ..writeln('type: ${n.type.name}')
      ..writeln('created: ${n.created.toIso8601String()}');
    if (n.updated != null) {
      out.writeln('updated: ${n.updated!.toIso8601String()}');
    }
    if (n.keywords.isNotEmpty) {
      out.writeln('keywords:');
      for (final k in n.keywords) {
        out.writeln('  - ${_yaml(k)}');
      }
    }
    final c = n.citation;
    if (c != null) {
      out
        ..writeln('author: ${_yaml(c.author)}')
        ..writeln('source_title: ${_yaml(c.title)}');
      if (c.year != null) out.writeln('year: ${c.year}');
      out
        ..writeln('source_type: ${_yaml(c.sourceType)}')
        ..writeln('citation_key: ${_yaml(c.citationKey)}');
      if (c.locator != null) out.writeln('locator: ${_yaml(c.locator!)}');
    }
    out
      ..writeln('---')
      ..writeln();

    if (n.title.trim().isNotEmpty) {
      out
        ..writeln('# ${n.title.trim()}')
        ..writeln();
    }
    if (c != null) {
      final year = c.year == null ? '' : ' (${c.year})';
      final locator = c.locator == null ? '' : ', ${c.locator}';
      out
        ..writeln('${c.author}$year. *${c.title}*. ${c.sourceType}$locator.')
        ..writeln();
      final pdf = n.pdfPath;
      if (pdf != null) {
        final name = pdf.split(_pathSep).last;
        final target = isRelativeVaultPath(pdf)
            ? '$up${Uri.file(pdf, windows: false)}'
            : Uri.file(pdf).toString();
        out
          ..writeln('[PDF: $name]($target)')
          ..writeln();
      }
    }
    if (n.body.trim().isNotEmpty) {
      out
        ..writeln(relink(n.body.trimRight()))
        ..writeln();
    }
    final links = outgoing[n.id] ?? const <Link>[];
    if (links.isNotEmpty) {
      out
        ..writeln('## Links')
        ..writeln();
      for (final l in links) {
        final target = v.byId(l.toId);
        if (target != null) out.writeln('- ${wiki(target)}: ${l.reason}');
      }
      out.writeln();
    }
    files['$path.md'] = '${out.toString().trimRight()}\n';
  }

  final dirs = <String>{
    exportRoot,
    for (final f in v.folders) '$exportRoot/$f',
  };
  return MarkdownExport(files: files, dirs: dirs);
}

/// `files/x.pdf` (stored inside the vault) rather than an absolute path.
bool isRelativeVaultPath(String p) =>
    !(p.startsWith('/') || p.startsWith(r'\\') || _driveLetter.hasMatch(p));

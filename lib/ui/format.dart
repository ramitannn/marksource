/// Display helpers: note labels, type icons and names, dates.
library;

import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/core/vault.dart';

extension NoteLabel on Note {
  /// Title if set, otherwise the first non-blank line of the body with
  /// Markdown markers stripped, so lists and the sidebar show plain text.
  String get label {
    if (title.isNotEmpty) return title;
    final firstLine = body
        .split('\n')
        .map(plainMarkdown)
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return firstLine.isEmpty ? '(empty)' : firstLine;
  }
}

final _blockMarker = RegExp(r'^\s*(#{1,6}\s+|>\s?|[-*+]\s+|\d+\.\s+)');
final _inlineMarker = RegExp(r'(\*\*|__|\*|`|~~)');
final _mdLink = RegExp(r'\[([^\]]*)\]\([^)]*\)');

/// Rough Markdown-to-plain-text for one line: drops heading, quote and list
/// markers, emphasis and code ticks, and keeps link text. Underscores are
/// left alone because they appear in ordinary words.
String plainMarkdown(String line) => line
    .replaceFirst(_blockMarker, '')
    .replaceAllMapped(_mdLink, (m) => m[1]!)
    .replaceAll(_inlineMarker, '')
    .trim();

extension NoteTypeLook on NoteType {
  IconData get icon => switch (this) {
    NoteType.fleeting => Icons.bolt,
    NoteType.literature => Icons.format_quote_outlined,
    NoteType.reference => Icons.menu_book_outlined,
    NoteType.permanent => Icons.sticky_note_2_outlined,
  };

  String get noun => switch (this) {
    NoteType.fleeting => 'Fleeting note',
    NoteType.literature => 'Literature note',
    NoteType.reference => 'Reference',
    NoteType.permanent => 'Permanent note',
  };
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "27 Nov", or "27 Nov 2025" outside the current year.
String shortDate(DateTime d) {
  final base = '${d.day} ${_months[d.month - 1].substring(0, 3)}';
  return d.year == DateTime.now().year ? base : '$base ${d.year}';
}

/// "27 November 2026".
String longDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Last path segment, for either separator.
String fileName(String path) => path.split(RegExp(r'[\\/]')).last;

/// "how_to-take.smart.notes.pdf" -> "how to take smart notes".
String titleFromFileName(String path) {
  final name = fileName(path);
  final dot = name.lastIndexOf('.');
  return (dot > 0 ? name.substring(0, dot) : name)
      .replaceAll(RegExp(r'[_\-.]+'), ' ')
      .trim();
}

/// Markdown for a local image. Uses a file URI (`file:///C:/a%20b.png`) so
/// Windows drive letters and spaces survive the Markdown parser.
String imageMarkdown(String path) =>
    '![${titleFromFileName(path)}](${Uri.file(path)})';

/// "Sonke Ahrens" + "2017" -> "ahrens2017". Last word of the author, letters
/// only, lower case. Empty if there is no author yet.
String suggestCitationKey(String author, String year) {
  final words = author.trim().split(RegExp(r'\s+'));
  final surname = words.last.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (surname.isEmpty) return '';
  return '$surname${year.trim()}';
}

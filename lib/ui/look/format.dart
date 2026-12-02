/// Display helpers: note labels, type icons and names, dates.
library;

import 'package:marksource/core/vault.dart';
import 'package:material_ui/material_ui.dart';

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

  /// For an untitled note: the text after the line [label] shows, as one
  /// plain line (empty when there is none). Lists show it under the label.
  String get afterLabel {
    if (title.isNotEmpty) return '';
    final lines = body
        .split('\n')
        .map(plainMarkdown)
        .where((l) => l.isNotEmpty)
        .toList();
    return lines.skip(1).join(' ');
  }
}

final _blockMarker = RegExp(r'^\s*(#{1,6}\s+|>\s?|[-*+]\s+|\d+\.\s+)');
final _inlineMarker = RegExp(r'(\*\*|__|\*|`|~~)');
final _mdImage = RegExp(r'!\[([^\]]*)\]\([^)]*\)');
final _mdLink = RegExp(r'\[([^\]]*)\]\([^)]*\)');
final _displayMath = RegExp(r'\$\$(.+?)\$\$');
final _inlineMath = RegExp(r'\$([^$\n]+?)\$');

const _texSymbols = {
  r'\int': '∫',
  r'\sum': 'Σ',
  r'\to': '→',
  r'\infty': '∞',
  r'\cdot': '·',
  r'\times': '×',
  r'\pm': '±',
  r'\approx': '≈',
  r'\le': '≤',
  r'\ge': '≥',
  r'\ne': '≠',
  r'\implies': '⇒',
  r'\Longrightarrow': '⇒',
  r'\Rightarrow': '⇒',
  r'\partial': '∂',
  r'\sqrt': '√',
  r'\alpha': 'α',
  r'\beta': 'β',
  r'\gamma': 'γ',
  r'\theta': 'θ',
  r'\pi': 'π',
  r'\delta': 'δ',
  r'\Delta': 'Δ',
  r'\epsilon': 'ε',
  r'\varepsilon': 'ε',
  r'\lambda': 'λ',
  r'\mu': 'μ',
  r'\sigma': 'σ',
};

final _frac = RegExp(r'\\frac\{([^{}]*)\}\{([^{}]*)\}');
final _texCommand = RegExp(r'\\([A-Za-z]+)');

/// LaTeX in a one-line preview, made readable: `\frac{df}{dx}` -> df/dx,
/// `\int` -> ∫, Greek letters as letters; other commands lose their
/// backslash, braces and spacing commands go.
String plainTex(String tex) {
  var t = tex.replaceAllMapped(_frac, (m) => '${m[1]}/${m[2]}');
  t = t.replaceAllMapped(_texCommand, (m) {
    final cmd = '\\${m[1]}';
    if (_texSymbols.containsKey(cmd)) return _texSymbols[cmd]!;
    if (m[1] == 'quad' || m[1] == 'qquad') return ' ';
    if (m[1] == 'left' || m[1] == 'right') return '';
    return m[1]!;
  });
  return t
      .replaceAll(RegExp(r'\\[,;:! ]'), ' ')
      .replaceAll(RegExp(r'[{}]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Rough Markdown-to-plain-text for one line: drops heading, quote and list
/// markers, emphasis and code ticks, images, keeps link text, and turns
/// math into a readable short form. Underscores are left alone because they
/// appear in ordinary words.
String plainMarkdown(String line) => line
    .replaceAll('&nbsp;', ' ') // a blank line kept in the text
    .replaceFirst(_blockMarker, '')
    .replaceAll(_mdImage, '')
    .replaceAllMapped(_mdLink, (m) => m[1]!)
    .replaceAllMapped(_displayMath, (m) => plainTex(m[1]!))
    .replaceAllMapped(_inlineMath, (m) => plainTex(m[1]!))
    .replaceAll(_inlineMarker, '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// A note body as one line of plain text, for list previews.
String plainPreview(String body) =>
    body.split('\n').map(plainMarkdown).where((l) => l.isNotEmpty).join(' ');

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

/// How dates are written, chosen in Settings > Display. Applied by
/// `ZettelApp` like the theme. (id, example)
abstract final class Dates {
  static String format = defaultFormat;

  static const defaultFormat = 'day-month';

  static const choices = [
    ('day-month', '27 Nov 2026'),
    ('month-day', 'Nov 27, 2026'),
    ('dmy', '27/11/2026'),
    ('mdy', '11/27/2026'),
    ('iso', '2026-11-27'),
  ];

  static bool isValid(String id) => choices.any((c) => c.$1 == id);
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Numeric styles: the whole date, since "27/11" alone is ambiguous.
String? _numeric(DateTime d) => switch (Dates.format) {
  'dmy' => '${_two(d.day)}/${_two(d.month)}/${d.year}',
  'mdy' => '${_two(d.month)}/${_two(d.day)}/${d.year}',
  'iso' => '${d.year}-${_two(d.month)}-${_two(d.day)}',
  _ => null,
};

/// "27 Nov", or "27 Nov 2025" outside the current year (or in the chosen
/// date format).
String shortDate(DateTime d) {
  if (_numeric(d) case final n?) return n;
  final month = _months[d.month - 1].substring(0, 3);
  final thisYear = d.year == DateTime.now().year;
  if (Dates.format == 'month-day') {
    return thisYear ? '$month ${d.day}' : '$month ${d.day}, ${d.year}';
  }
  final base = '${d.day} $month';
  return thisYear ? base : '$base ${d.year}';
}

/// An inbox note waiting longer than this is flagged: the inbox is a queue
/// to empty, not a place to keep notes.
const staleInboxDays = 7;

/// How long a note has waited, short: "today", "1 day", "6 days",
/// "2 wk", "3 mo", "1 yr".
String waitedFor(DateTime created, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(created.year, created.month, created.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return '1 day';
  if (days < 14) return '$days days';
  if (days < 60) return '${days ~/ 7} wk';
  if (days < 365) return '${days ~/ 30} mo';
  return '${days ~/ 365} yr';
}

/// "27 November 2026" (or in the chosen date format).
String longDate(DateTime d) {
  if (_numeric(d) case final n?) return n;
  final month = _months[d.month - 1];
  return Dates.format == 'month-day'
      ? '$month ${d.day}, ${d.year}'
      : '${d.day} $month ${d.year}';
}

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
/// Windows drive letters and spaces survive the Markdown parser. A
/// [caption] goes in the image title (`"..."`), which the reader shows
/// under the image as a figure caption.
String imageMarkdown(String path, {String? caption}) {
  final c = caption?.trim().replaceAll('"', "'") ?? '';
  final title = c.isEmpty ? '' : ' "$c"';
  return '![${titleFromFileName(path)}](${Uri.file(path)}$title)';
}

/// Markdown link to a local file such as a PDF: `[PDF: name.pdf](...)`.
/// Clicking it in the reader opens the file in its system app.
String fileLinkMarkdown(String path) {
  final name = fileName(path);
  final dot = name.lastIndexOf('.');
  final kind = dot > 0 ? name.substring(dot + 1).toUpperCase() : 'File';
  return '[$kind: $name](${Uri.file(path)})';
}

/// "Sonke Ahrens" + "2017" -> "ahrens2017". Last word of the author, letters
/// only, lower case. Empty if there is no author yet.
String suggestCitationKey(String author, String year) {
  final words = author.trim().split(RegExp(r'\s+'));
  final surname = words.last.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (surname.isEmpty) return '';
  return '$surname${year.trim()}';
}

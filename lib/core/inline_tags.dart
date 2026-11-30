/// Keywords written in the text as `#word`, the way Obsidian tags work.
///
/// A tag starts at the beginning of a line, after a space, or after an
/// opening bracket, and may hold letters, digits, `_`, `-` and `/`
/// (`#exam/limits`). It needs at least one letter, so `#1` stays a number.
/// `# Heading` (with a space) is a heading, not a tag; `\#`, `&#38;` and
/// `example.com/#part` are not tags either.
final inlineTagRe = RegExp(
  r'(?<![^\s(\[])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)',
  unicode: true,
);

/// Code, math and link addresses, where a `#` is never a tag.
final _skip = RegExp(
  r'```[\s\S]*?(```|$)'
  r'|`[^`\n]*`'
  r'|\$\$[\s\S]+?\$\$'
  r'|(?<![\\$])\$(?=\S)[^$\n]*?\S\$(?![\d$])'
  r'|\]\([^)\n]*\)',
);

/// The tags in [text], lower-cased, first occurrence first, no repeats.
/// Trailing `-` and `/` are dropped (`#limits-` is `limits`).
List<String> inlineTags(String text) {
  final plain = text.replaceAllMapped(_skip, (m) => ' ' * m[0]!.length);
  final out = <String>[];
  for (final m in inlineTagRe.allMatches(plain)) {
    final tag = m[1]!.replaceFirst(RegExp(r'[-/]+$'), '').toLowerCase();
    if (tag.isNotEmpty && !out.contains(tag)) out.add(tag);
  }
  return out;
}

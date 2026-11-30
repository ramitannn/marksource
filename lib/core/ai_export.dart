// The AI vault on disk, laid out for an assistant that pays per token:
//
//   AI/INDEX.md                  the only file read first: one line per
//                                entry, grouped by folder
//   AI/entries/<folder>/*.md     one short file per entry, attachments
//                                summarised, related entries linked
//   AI/inbox/README.md           how the assistant suggests a new entry
//
// Pure Dart; platform/markdown_mirror.dart writes it.

import 'package:zettel_app/core/ai_vault.dart';
import 'package:zettel_app/core/markdown_export.dart';

const aiRoot = 'AI';

/// Rough token count (about four characters per token in English).
int estimateTokens(String text) => (text.length / 4).ceil();

String _slug(String title) =>
    safeFileName(title).toLowerCase().replaceAll(' ', '-');

String _yaml(String s) =>
    '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', ' ')}"';

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A relative path made safe for a Markdown link: folder names may hold
/// spaces, which would end the link early.
String _href(String path) => path.split('/').map(Uri.encodeComponent).join('/');

bool _isAbsolute(String path) =>
    path.startsWith('/') ||
    path.startsWith(r'\\') ||
    RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);

const indexHeader = '''# AI slipbox index

How to use this vault: read only this index first. Open an entry when its
line matches the task; entries are short and may link to related entries
(follow a link only when it helps). Attachments come with a text summary:
read it first and open the original (an image, or the listed PDF pages) only
if the summary is not enough. Video cannot be watched; its summary is the
content. Entries marked (stale) have not been checked for a while: verify
before relying on them. To suggest a new entry, write a Markdown file to
inbox/ as described in inbox/README.md; the owner reviews it. Do not edit
entries directly.
''';

const inboxReadme = '''# Suggesting an entry

Write one Markdown file per suggestion into this folder, for example
`inbox/vfx-compositing-basics.md`:

```
---
title: VFX compositing basics
kind: knowledge
when_to_use: Questions about layering, keying or matching plates in VFX
tags: [vfx, compositing]
folder: VFX
related: [Keying, Plate matching]
---
Short body in plain Markdown, one idea, under 300 words.
```

kind is one of: knowledge, rule, about-me, project, reference. A rule
should say why and how to apply it. folder and related are optional;
related lists titles of existing entries to link to. The owner accepts or
discards each suggestion in the app; accepted ones appear in INDEX.md.
''';

/// Everything under `AI/`. [now] decides which entries are stale.
MarkdownExport buildAiExport(AiVault vault, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final ordered = vault.entries.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  // Path under AI/entries/ (without .md), unique per folder.
  final paths = <String, String>{};
  final taken = <String>{};
  for (final e in ordered) {
    final dir = e.folder == null ? '' : '${e.folder}/';
    final base = _slug(e.title);
    var name = base;
    for (var i = 2; taken.contains('$dir$name'.toLowerCase()); i++) {
      name = '$base-$i';
    }
    taken.add('$dir$name'.toLowerCase());
    paths[e.id] = '$dir$name';
  }

  final files = <String, String>{};
  for (final e in ordered) {
    final path = paths[e.id]!;
    // From this entry's folder back up to AI/entries/.
    final up = '../' * (path.split('/').length - 1);
    final out = StringBuffer()
      ..writeln('---')
      ..writeln('title: ${_yaml(e.title)}')
      ..writeln('kind: ${e.kind.slug}')
      ..writeln('when_to_use: ${_yaml(e.hook)}');
    if (e.folder != null) out.writeln('folder: ${_yaml(e.folder!)}');
    if (e.tags.isNotEmpty) {
      out.writeln('tags: [${e.tags.map(_yaml).join(', ')}]');
    }
    out
      ..writeln('checked: ${_day(e.checked)}')
      ..writeln('---')
      ..writeln()
      ..writeln('# ${e.title}')
      ..writeln();
    if (e.isStale(today)) {
      out
        ..writeln(
          '> Last checked ${_day(e.checked)}. Verify before relying on it.',
        )
        ..writeln();
    }
    if (e.body.trim().isNotEmpty) {
      out
        ..writeln(e.body.trim())
        ..writeln();
    }
    if (e.attachments.isNotEmpty) {
      out
        ..writeln('## Attachments')
        ..writeln();
      for (final a in e.attachments) {
        final name = a.path.split(RegExp(r'[\\/]')).last;
        final link = _isAbsolute(a.path)
            ? Uri.file(a.path).toString()
            : '$up../../${Uri.file(a.path, windows: false)}';
        final where = switch (a.type) {
          AttachmentType.pdf when a.pages.trim().isNotEmpty =>
            ' (open pages ${a.pages.trim()} only)',
          AttachmentType.video =>
            ' (video: cannot be watched; the summary is the content)',
          _ => '',
        };
        out
          ..writeln('- ${a.type.label}: [$name]($link)$where')
          ..writeln('  Summary: ${a.summary.trim().replaceAll('\n', ' ')}');
      }
      out.writeln();
    }
    final related = [
      for (final l in e.links)
        if (vault.byId(l.to) case final t?) (t, l.reason),
    ];
    if (related.isNotEmpty) {
      out
        ..writeln('## Related')
        ..writeln();
      for (final (t, reason) in related) {
        final why = reason.isEmpty ? '' : ': $reason';
        out.writeln('- [${t.title}]($up${_href('${paths[t.id]}.md')})$why');
      }
      out.writeln();
    }
    files['$aiRoot/entries/$path.md'] = '${out.toString().trimRight()}\n';
  }

  // Index: grouped by folder (top level first), one line per entry.
  final index = StringBuffer(indexHeader);
  final byFolder = <String?, List<AiEntry>>{};
  for (final e in ordered) {
    (byFolder[e.folder] ??= []).add(e);
  }
  final groups = byFolder.keys.toList()
    ..sort((a, b) {
      if (a == null) return 1; // unfiled last
      if (b == null) return -1;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
  for (final folder in groups) {
    index
      ..writeln()
      ..writeln('## ${folder ?? 'No folder'}');
    for (final e in byFolder[folder]!) {
      final extras = [
        e.kind.slug,
        if (e.tags.isNotEmpty) e.tags.join(', '),
        if (e.attachments.isNotEmpty)
          e.attachments.map((a) => a.type.label.toLowerCase()).join(' + '),
        if (e.isStale(today)) 'stale',
      ];
      index.writeln(
        '- [${e.title}](entries/${_href('${paths[e.id]}.md')}): ${e.hook} '
        '(${extras.join('; ')})',
      );
    }
  }
  if (ordered.isEmpty) {
    index
      ..writeln()
      ..writeln('No entries yet.');
  }
  files['$aiRoot/INDEX.md'] = index.toString();
  files['$aiRoot/inbox/README.md'] = inboxReadme;

  return MarkdownExport(
    files: files,
    dirs: {
      aiRoot,
      '$aiRoot/entries',
      '$aiRoot/inbox',
      for (final f in vault.folders) '$aiRoot/entries/$f',
    },
  );
}

/// A Claude Code skill that knows where the vault is. Installed as
/// `~/.claude/skills/zettel-vault/SKILL.md`; used as
/// `/zettel-vault get info on VFX/SFX`. Only its description is loaded until
/// it is used, so it costs almost nothing in sessions that never need it.
String buildClaudeSkill(String aiFolder) {
  final f = aiFolder.replaceAll(r'\', '/');
  return '''---
name: zettel-vault
description: Look up the user's AI slipbox (their curated knowledge, rules, projects and references) when they ask what they know or saved about a topic, or call /zettel-vault.
---

# Zettel AI slipbox

The vault is at `$f`.

1. Read `$f/INDEX.md`. It is the only file to read first. Entries are
   grouped by folder (topic).
2. Pick the entries whose line fits the request (title, "when to use", kind,
   tags). Open only those, from `$f/entries/`. Usually two or three.
3. An entry may list related entries; open one only when it helps answer.
4. For attachments, use the text summary. Open the original only when the
   summary does not answer the question: an image directly, a PDF only at
   the pages listed. Video cannot be watched; its summary is the content.
5. Entries marked stale may be out of date: say so, or verify first.
6. Answer from the entries and name the ones you used.
7. If you learn something worth keeping, suggest it as a new file in
   `$f/inbox/` following `$f/inbox/README.md`. Never edit entries directly.

If the request names an entry ("open chain rule"), find its path in the
index and open it directly.
''';
}

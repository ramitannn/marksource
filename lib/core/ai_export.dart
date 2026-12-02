// The AI vault on disk, laid out for an assistant that pays per token:
//
//   AI/INDEX.md                  the only file read first: one line per
//                                entry, grouped by folder
//   AI/entries/<folder>/*.md     one short file per entry, attachments
//                                summarised, related entries linked
//   AI/inbox/README.md           how the assistant suggests a new entry
//
// Pure Dart; platform/markdown_mirror.dart writes it.

import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/markdown_export.dart';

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
/// `~/.claude/skills/marksource/SKILL.md`; used as
/// `/marksource get info on VFX/SFX`. Only its description is loaded until
/// it is used, so it costs almost nothing in sessions that never need it.
String buildClaudeSkill(String aiFolder) {
  final f = aiFolder.replaceAll(r'\', '/');
  return '''---
name: marksource
description: Look up the user's AI slipbox (their curated knowledge, rules, projects and references) when they ask what they know or saved about a topic, or call /marksource.
---

# Marksource AI slipbox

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

For the user's own notes use /marksource-fetch (gather a topic),
/marksource-explain (explain a note) or /marksource-add (add to the
slipbox).
''';
}

/// Every Claude Code skill the app installs, by name (also the slash
/// command): /marksource (AI slipbox lookup), /marksource-add,
/// /marksource-explain and /marksource-fetch. [slipboxFolder] is the
/// slipbox (its `Notes/` Markdown copy and `Capture/` drop folder);
/// [aiFolder] its AI slipbox.
Map<String, String> buildClaudeSkills(String slipboxFolder, String aiFolder) {
  final s = slipboxFolder.replaceAll(r'\', '/');
  final f = aiFolder.replaceAll(r'\', '/');
  const notesFormat = '''
Notes are kept as Markdown in `{s}/Notes/`: one .md per note, in the
user's folders (subfolders of Notes/). Each starts with front matter (id,
type: fleeting, literature, reference or permanent, created, keywords,
and citation for a reference), then `# title`, the body, and `## Links`:
lines like `[[path|title]]: reason`. These files are a copy the app
rewrites: never edit them.''';
  // Raw: the dollars and backslashes are Markdown and LaTeX, as typed.
  const writingGuide = r'''
How notes are written in Marksource (and how the app shows them):
- A single line break is a new line; a blank line starts a new paragraph.
  Extra empty space is a paragraph holding only `&nbsp;`.
- `# Heading` (a space after #) is a heading; `#word` (no space) is a
  keyword, added to the note when it is saved.
- Maths: `$x^2$` inline (no space just inside the dollars), `$$ ... $$` on
  lines of its own. Worked steps line up on `=`: `$$`, `\begin{aligned}`,
  one step a line (`a &= b \\`, `&= c \\`), `\end{aligned}`, `$$`.
- Code: a fenced block naming its language (```python ... ```).
- Tables: Markdown pipe tables (`| a | b |`, then `| --- | --- |`).
- Links to other notes: `[text](note:<id>)`, the id from the target's
  front matter. In a new fleeting note these are draft links: when the
  user promotes it, Marksource offers each one and asks for its reason. In
  the Notes/ copy they show as relative links to the target's .md file.
  `[[...]]` in a note's text is plain text, never a link.
- Images: `![alt](files/name.png "Caption")` on a line of its own, the
  file in `{s}/files/`; a PDF: `[PDF: name.pdf](files/name.pdf)`.
- Links with reasons (`## Links` in the Notes/ copy) are made only in the
  app; writing such a section into a note does nothing.''';
  final notes = notesFormat.replaceAll('{s}', s);
  final writing = writingGuide.replaceAll('{s}', s);
  return {
    'marksource': buildClaudeSkill(aiFolder),
    'marksource-add':
        '''---
name: marksource-add
description: Add to the user's Marksource slipbox when they call /marksource-add - new notes (as fleeting notes in their inbox), AI slipbox entries (as suggestions), or tidying existing notes (folders, keywords).
argument-hint: "[what to add]"
disable-model-invocation: true
---

# Add to the Marksource slipbox

If the user gave no request with the command, ask what they want to add
and wait for the answer. Do nothing else first.

$notes

$writing

Decide which of these the request is, then do it:

1. **A note for the user** (an idea, a summary, a worked example, a
   reminder): write one new file per idea into `$s/Capture/`, in the
   format in `$s/Capture/README.md`. Marksource turns it into a fleeting
   note in the user's Inbox (within a second if it is open, else at its
   next start). It is a draft: the user promotes it to a permanent note in
   their own words. Say so.
2. **Knowledge for Claude to recall later** (a rule, a fact about the
   user, a project detail): write a suggestion into `$f/inbox/` following
   `$f/inbox/README.md`. The user accepts or discards it in the app.
3. **Tidying existing notes**: find each note's id in the front matter of
   its file under Notes/, then write an organise file into `$s/Capture/`
   (action: organise) to move it to a folder and/or add keywords.

Rules:
- Never write literature or permanent notes, never change the text of an
  existing note, and never edit vault.json, Notes/ or `$f/entries/`. If the
  user wants a note's text changed, say they edit it in Marksource, and
  offer a new fleeting note instead.
- Check for duplicates first: search Notes/ (Grep) for the topic. If a note
  already covers it, say which and ask before adding.
- One idea per note, short, written in the Markdown above.
- Connections: where the idea builds on notes already in the slipbox, put
  draft links `[text](note:<id>)` to them in the text. The user gives the
  reasons when promoting; never invent reasons yourself.
- Images: only ones that exist (a file the user names) or that you make as
  code (an SVG diagram, a chart drawn by a script); you cannot draw a
  picture. Copy the file into `$s/files/` (png, jpg, gif, webp or svg),
  never over an existing file (add a number to the name), and put
  `![alt](files/name.png "Caption")` on its own line in the note.
- Keywords answer "when would I want to find this again?", not what the
  topic is: few, lower case.
- Folders: reuse the user's existing folders (subfolders of Notes/); make a
  new one only when asked.
- File names: short, kebab-case, .md; never overwrite a file.

Finish by listing what you added and where it will appear (Inbox, AI
slipbox suggestions, or which notes moved).
''',
    'marksource-explain':
        '''---
name: marksource-explain
description: Explain notes in the user's Marksource slipbox or entries in their AI slipbox when they call /marksource-explain - what a note says, how it connects, or what the slipbox holds.
argument-hint: "[note, topic or folder]"
disable-model-invocation: true
---

# Explain from the Marksource slipbox

Read only: never write or change anything.

$notes

$writing

The AI slipbox is at `$f`: read `$f/INDEX.md` first, then only the entries
in `$f/entries/` you need.

1. If the user named nothing, say what can be explained: how many notes of
   each type there are (count `type:` in the front matter), the top-level
   folders, and the AI slipbox's index sections. Then ask what to explain.
2. Find what they mean by title (file names are titles), keywords or text
   (Grep across Notes/). If several match, list them and ask.
3. Explain it plainly: what it claims and why, any maths step by step, and
   where it sits: what it links to and the reason given, what links to it
   (Grep other notes for its title inside [[...]]), and for a literature
   note the reference it cites.
4. Keep what the note says apart from what you add: mark your own additions
   ("Beyond the note: ..."). If a note looks wrong, say so and why.
5. Name the files you used.
''',
    'marksource-fetch':
        '''---
name: marksource-fetch
description: Gather what the user's Marksource slipbox and AI slipbox hold about a topic when they call /marksource-fetch, searching with keywords drawn from the request.
argument-hint: "[topic or question]"
disable-model-invocation: true
---

# Fetch a topic from the Marksource slipbox

Read only: never write or change anything.

If the user gave no topic with the command, ask what to fetch and wait for
the answer. Do nothing else first.

$notes

$writing

The AI slipbox is at `$f` (`INDEX.md`, then `entries/`).

1. **Search terms.** From the request, list 5 to 15 terms: its key words
   and phrases as written; other forms of them (integral, integrals,
   integration); synonyms and the field's own vocabulary (volume of
   revolution: disk method, washer, shell method); abbreviations both ways;
   for maths, the LaTeX too (\\int, \\sqrt). Show the list on one line.
2. **AI slipbox index.** Grep each term (case-insensitive) in
   `$f/INDEX.md`.
3. **Notes.** Grep each term (case-insensitive, files only) across
   `$s/Notes/`.
4. **Rank** the files by how many different terms they match; a match in
   the `# title` line or `keywords:` counts double. Open only the top 5 to
   8 (and matching AI entries).
5. **Follow links** one step (`## Links` in notes, `## Related` in AI
   entries) only when the link's reason shows it is on the topic.
6. **Report**: a short summary of what the slipbox says on the topic; then
   the sources (title, type, path), each with one line on what it gave;
   then the gaps: parts of the request nothing covers, and terms that found
   nothing. Offer /marksource-add for a gap.

Never present your own knowledge as if it came from the notes: mark it.
AI slipbox entries marked (stale) may be out of date: say so.
''',
  };
}

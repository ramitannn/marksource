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
The answer first, in one line. Then short bullets or sentences, most
useful first. One idea, usually 50 to 200 words.
```

kind is one of: knowledge, rule, about-me, project, reference. Entries are
read cold, without this conversation: name the subject in full (no "it"
or "this project"), date facts that change, and keep only what Claude
cannot know from general knowledge. when_to_use holds the words a future
request would contain. A rule gives the rule, then Why: and How to apply:
lines. folder and related are optional;
related lists titles of existing entries to link to. The owner accepts or
discards each suggestion in the app; accepted ones appear in INDEX.md.

# Changing an existing entry

Only after the owner approved the change. A file with an action line is
applied as soon as Marksource sees it, then moved to done/ (or failed/,
with a .reason.txt). The entry's id is in the front matter of its file in
entries/.

```
---
action: organise
entry: ai1764670000000000
folder: VFX/Keying
tags: [compositing]
kind: knowledge
remove_tags: [comp]
---
```

Moves it, adds or removes tags and/or changes its kind.

```
---
action: link
from: ai1764670000000000
to: ai1764670000000001
reason: The method this feature implements
---
```

Links two entries (reason optional, but say why when you can).

```
---
action: edit
entry: ai1764670000000000
title: Keying basics
when_to_use: Pulling a clean matte from green screen footage
---
The whole new body. Leave the body out to keep it.
```

Changes the title, the when-to-use line and/or the body.

```
---
action: folder
from: VFX/Key
to: VFX/Keying
---
```

Renames or moves a folder with everything in it (to: alone makes one).

```
---
action: delete
entries: [ai1764670000000000]
---
```

Deletes entries and their links. Organise, edit and delete keep each
entry as it was in done/ (`<file>.previous.md`).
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
      ..writeln('id: ${e.id}')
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

/// First line of every mode file of the skill (they have no front matter),
/// so an install knows which files it wrote.
const skillFileMarker = '<!-- Marksource /ms skill:';

/// The Claude Code skill `/ms`, as files in `~/.claude/skills/ms/` (the
/// names are `skillFiles`). SKILL.md routes on the first word of the
/// request and answers questions itself; each other mode is its own file,
/// read only when used, so a session pays for one mode at a time. Claude
/// may use the skill on its own, but writes nothing without the user's OK.
/// [slipboxFolder] is the slipbox (its `Notes/` Markdown copy and
/// `Capture/` drop folder); [aiFolder] its AI slipbox.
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
  // Shared by add and tidy: which files show and how to describe them.
  const filesGuide = '''
Files in notes. Copy the file into `{s}/files/` first, never over a file
already there (add a number to the name), then:
- Images show in the note: png, jpg, gif (animates), webp, bmp, svg.
  `![alt](files/name.svg "Caption")` on a line of its own. You cannot draw
  a picture, but you can make one as code (an SVG diagram, a chart from a
  script).
- PDFs: `[PDF: name.pdf](files/name.pdf)`; they open in Marksource's
  reader.
- Anything else (Word, PowerPoint, Excel, CSV, LaTeX .tex, BibTeX .bib,
  Jupyter .ipynb, EPUB, code, data): `[File: name.ext](files/name.ext)`;
  it opens in the system's app.
- Read the file first and write 2 to 5 lines under its link: what it is,
  its key points, and for a long PDF the pages worth opening. The note
  then stands on its own and a later reader (or Claude) need not open the
  file. PDFs, images, notebooks and text formats you can read directly;
  Word, PowerPoint and Excel through a converter if one is installed
  (pandoc, or Python). If you could not read it, say so in the note
  rather than guessing.
- A source's own PDF belongs on its reference note, attached in the app.''';
  // How each note is written: titles, text and a skeleton per type. From
  // Ahrens (How to Take Smart Notes), zettelkasten.de's anatomy of a
  // Zettel and Matuschak's evergreen notes. Shared by add and tidy.
  const craftGuide = '''
How to write each note (after Ahrens, How to Take Smart Notes;
zettelkasten.de; Matuschak's evergreen notes):

Titles
- Permanent: the idea itself as a short, complete, affirmative claim, so
  the title alone says what the note argues and reads well inside a
  sentence that links to it. "Washers subtract the hole from the disk",
  not "Washer method"; "A derivative needs more than continuity", not
  "Continuity is not differentiability?". About 4 to 12 words, no full
  stop.
- Literature: no title field; the first line is its label in lists, so
  open with what the source claims, in your words: "Stewart: shells suit
  strips parallel to the axis.", not "Stewart ch. 6 notes".
- Reference: the source's own title, as published.
- Fleeting: no title either; the first line is its label, so make it say the
  thought ("Why does the shell method need 2 pi r?"), not "Idea" or
  "Lecture 3".
- Tests: a title that needs "and" holds two ideas: split the note. If no
  claim will come, there is no idea yet: keep it fleeting. A topic name is
  a keyword or a folder, not a title.

Text
- Write for someone else, or for yourself in a year with the context
  forgotten: full sentences, every term defined or linked, no "this" or
  "as above" pointing at things the note does not contain.
- Own words. Quote only when the wording itself matters: short, in a `>`
  block, with the page.
- Permanent: one idea, usually 3 to 8 sentences (one or two paragraphs,
  under about 250 words). The first sentence states the claim in full;
  then why it holds; then an example, a worked step or the evidence; then,
  when there is one, where it stops holding. Links follow, each with its
  reason.
- Literature: short and selective: what one source says that you may use,
  with the page or timestamp (p. 34, 12:05). No opinions of your own:
  those are a fleeting note or a permanent draft.
- Reference: the record only, never a summary.
- Fleeting: anything quick; no rules beyond a useful first line.

Skeletons:

    ---
    action: promote
    from: <fleeting or literature id>
    title: Washers subtract the hole from the disk
    keywords: [volume, exam]
    ---
    A washer's area is the outer disk minus the hole: pi R^2 - pi r^2,
    not pi (R - r)^2. <why it holds> <an example or worked step> <where it
    stops holding, if anywhere>

    ## Links
    - <id>: Applies the disk method to a hollow solid

    ---
    action: literature
    reference: <citation key or id>
    keywords: [volume, exam]
    ---
    Stewart: washers suit strips perpendicular to the axis. <1 to 4 more
    sentences: what the source says, in your words> (p. 452)

    > <a short quote, only if the wording matters> (p. 453)
''';
  // Which note type to write, and how each reaches the slipbox. Add only.
  const typesGuide = '''
Note types, and how each reaches the slipbox:
- Fleeting (the default; no action line): a quick thought, a summary, a
  worked example, a file to process later. Goes to the Inbox.
- Reference (`action: reference`): a source the user reads or watches
  (book, paper, article, talk, web page). The bibliographic record only:
  author, source_title, year, source_type, locator (pages or URL),
  citation_key (surname + year when left out). No interpretation, no
  text. One source, one reference note: a citation_key in use is refused.
- Literature (`action: literature`, a draft): what one source says,
  briefly, in plain words, with `reference:` its id or citation_key. A
  reference added in the same go can be named by its citation_key:
  write the reference file first.
- Permanent (`action: promote`, a draft): one idea in full sentences that
  stands on its own. `from:` the fleeting or literature note it develops
  when there is one; without it the text first goes to the Inbox as its
  fleeting source. List links under a closing `## Links` heading, one a
  line, `- <id>: reason`: at least one to an existing note that is not
  fleeting, unless the slipbox has none yet. Never link the source note
  (the app adds "derived from").
Literature and permanent notes are drafts, never saved by you: each waits
at the top of the Inbox, and the user reviews it, makes it their own and
saves it in Marksource (permanent ones in Promote, where every link needs
its reason). Say so.''';
  final notes = notesFormat.replaceAll('{s}', s);
  final files = filesGuide.replaceAll('{s}', s);
  final writing = writingGuide.replaceAll('{s}', s);
  const types = typesGuide;
  const craft = craftGuide;
  // Mode files have no front matter: Claude reads them as plain Markdown.
  String mode(String name) =>
      '$skillFileMarker $name mode. Written by the Marksource app, replaced '
      'when it updates the skill. -->';
  return {
    'SKILL.md':
        '''---
name: ms
description: The user's Marksource slipbox (their Zettelkasten notes) and AI slipbox (knowledge, rules, projects and references kept for Claude). Use it when they ask what they know, noted or saved about a topic, to add, link, tidy or explain their notes, or when they call /ms.
argument-hint: "[add|remember|link|tidy|explain] request"
---

# Marksource

The slipbox is at `$s`; the AI slipbox at `$f`.

## Pick the mode

Take the first word after /ms. When you came here without /ms, pick the
mode from what the user asked.

| First word | Mode | Instructions |
| --- | --- | --- |
| none, or a question | ask: answer from notes and AI slipbox; read only | below |
| add | new notes: fleeting, reference, drafts of literature and permanent | [add.md](add.md) |
| remember | suggest AI slipbox entries | [remember.md](remember.md) |
| link | link notes or AI entries, each with a reason the user approved | [link.md](link.md) |
| tidy | change what exists: folders, keywords, colours, titles, text, reference details, deleting | [tidy.md](tidy.md) |
| explain | explain a note or entry; read only | [explain.md](explain.md) |

Old words still work: fetch is ask, ai-add is remember, connect is link,
organize or organise is tidy. Read only the file of the mode in use.
`/ms` with nothing after it: list the modes, one line each, and ask what
to do.

When a request belongs to another mode, switch to it and say so.

## Asking before writing

Reading is always fine. Every change goes through files in
`$s/Capture/` or `$f/inbox/`, and nothing is written without the user's
OK in this chat: say what you will write and wait. A request the user
typed as `/ms add ...` or `/ms remember ...` that says what to write is
that OK, for exactly that. link and tidy always show their plan first.
Never edit vault.json, Notes/, `$f/entries/` or `$f/INDEX.md`: the app
owns them and rewrites them.

## Ask

$notes

1. **Search terms.** From the request, list 5 to 15 terms: its key words
   and phrases as written; other forms of them (integral, integrals,
   integration); synonyms and the field's own vocabulary (volume of
   revolution: disk method, washer, shell method); abbreviations both ways;
   for maths, the LaTeX too (\\int, \\sqrt). Show the list on one line.
2. **AI slipbox.** Read `$f/INDEX.md`: entries grouped by folder, one line
   each (title, when to use, kind, tags). Pick the lines that fit, and
   Grep the terms there too. Open only those entries from `$f/entries/`,
   usually two or three. For an attachment use its text summary; open the
   original (an image, or a PDF at the listed pages) only when the summary
   does not answer. Video cannot be watched; its summary is the content.
3. **Notes.** Grep each term (case-insensitive, files only) across
   `$s/Notes/`.
4. **Rank** the files by how many different terms they match; a match in
   the `# title` line or `keywords:` counts double. Open only the top 5 to
   8.
5. **Follow links** one step (`## Links` in notes, `## Related` in AI
   entries) only when the link's reason shows it is on the topic.
6. **Report**: the answer, or a short summary of what the slipbox says;
   then the sources (title, type, path), each with one line on what it
   gave; then the gaps: parts of the request nothing covers, and terms
   that found nothing. Offer add for a gap, and remember when you learned
   something Claude should keep.

A question one entry or note answers needs no ranking: answer it and name
the file. A request naming an entry ("open chain rule") opens it directly
(its path is in the index). Never present your own knowledge as if it
came from the notes: mark it. Entries marked (stale) may be out of date:
say so, or verify first.
''',
    'add.md':
        '''${mode('add')}

# Add notes to the Marksource slipbox

If the user gave no request, ask what they want to add and wait for the
answer. Do nothing else first.

$notes

$writing

$files

Write one new file per note into `$s/Capture/`, in the formats in
`$s/Capture/README.md`. Marksource applies it within a second if it is
open, else at its next start, and puts a file it refuses in
`Capture/failed/` with the reason.

$types

$craft

Rules:
- Pick the type from the request; when it is unclear, add a fleeting note
  and say it can be promoted.
- Check for duplicates first: search Notes/ (Grep) for the topic, and for
  a reference its citation_key and title. If a note already covers it, say
  which and ask before adding.
- One idea per note, titled and written as above, in the Markdown above.
- Connections: where a note builds on notes already in the slipbox, link
  them: draft links `[text](note:<id>)` in a fleeting note's text, or the
  `## Links` list of a permanent draft. Each reason says how the ideas
  relate (builds on, is an example of, contradicts, applies); never "same
  topic".
- Keywords answer "when would I want to find this again?", not what the
  topic is: few, lower case, reusing spellings already in use.
- Folders: reuse the user's existing folders (subfolders of Notes/); make a
  new one only when asked.
- Never edit vault.json, Notes/ or the AI slipbox. Changing notes that
  exist is tidy.
- File names: short, kebab-case, .md; never overwrite a file.

Finish by listing what you added and where it waits: fleeting notes in
the Inbox, reference notes under Reference, drafts at the top of the
Inbox for the user to review and save.
''',
    'remember.md':
        '''${mode('remember')}

# Suggest an AI slipbox entry

If the user gave no request, ask what Claude should remember and wait for
the answer. Do nothing else first.

The AI slipbox is at `$f`. It is for Claude, not the user's notes: facts
to look up later, rules for how to work, facts about the user, project
details, references. A note the user wants to think with is add instead:
say so.

1. Read `$f/INDEX.md`. If an entry already covers it, name it and offer to
   update that entry instead (tidy edits entries).
2. Write one suggestion per idea into `$f/inbox/`, in the format in
   `$f/inbox/README.md`. Short (under 300 words), one idea.
3. `when_to_use` answers "when would Claude need this?" in one line, not
   the topic's name. It is what gets searched: use the words a future
   request would contain, with a synonym or two ("Pulling a matte from
   green or blue screen; keying, chroma key").
4. `folder`: reuse a folder from the index (its section headings); a new
   one only when nothing fits. Subfolders use "/" (VFX/Keying).
5. `related`: titles of existing entries this one belongs with.
6. Write the body to be read cold, in as few tokens as carry the message
   (Anthropic's context engineering: the smallest set of high-signal
   tokens):
   - Answer first: the first line is the fact, rule or decision itself.
     Detail, reasons and examples follow, most useful first.
   - Name things in full: the subject, product, version, person or
     project, never "it", "this" or "the project", since the entry is read
     without the conversation it came from. Date facts that change ("as
     of 2026-12").
   - Only what Claude cannot know: the user's own choices, setup, rules
     and projects, and facts newer or narrower than general knowledge.
     Leave out textbook explanations Claude already has.
   - Dense Markdown: short bullets or `key: value` lines for facts, a
     sentence or two of prose for reasoning, code fenced. No tables for a
     few items, no JSON, no greetings, no repeating the title.
   - A rule: the rule as an instruction, then `Why:` and `How to apply:`
     lines, so edge cases can be judged.
   - Usually 50 to 200 words; past about 300, split into entries that
     link each other.
7. Files cannot be attached through a suggestion. Put what matters from
   the file in the body, and tell the user to attach the file in the app
   (Attachments) with a summary.

Never edit `$f/entries/` or INDEX.md. Finish by listing the suggestions:
the user accepts or discards each in Marksource (AI slipbox, top of the
list).
''',
    'link.md':
        '''${mode('link')}

# Link notes in the Marksource slipbox

$notes

Every link in Marksource needs a reason: why following it helps. The user
approves every link and its reason; you never link on your own.

It works on the user's notes and on AI slipbox entries (`$f`, read
`$f/INDEX.md` first). Notes link only to notes, entries only to entries.

1. **Scope.** A named note, entry, folder or topic: work on that. If it is
   not clear whether the user means notes or the AI slipbox, ask. Nothing
   named:
   start with the weakest notes: permanent notes with one link or none
   (count the lines under `## Links`), notes no other file links to
   (Grep Notes/ for the note's file name inside `[[...]]`), and AI entries
   with no `## Related` section. Say which.
2. **Candidates.** For each note in scope, look for notes it should link
   to: shared keywords, the same terms in the text (word forms, synonyms,
   the field's vocabulary), the same folder. Read both notes before
   suggesting; skip pairs already linked (`## Links` of either).
3. **Propose** a numbered list, at most 10 at a time: from note -> to
   note (titles, and the id from each file's front matter), and one
   sentence of reason in plain words saying how the ideas relate: builds
   on, is an example of, contradicts, applies, is needed to understand.
   Not "same topic". Link from the note that uses the other.
4. **Ask** the user to approve, reword or drop each one, and wait. Use the
   user's wording when they reword.
5. **Link.** For each approved one, write one file into `$s/Capture/`
   (format in `$s/Capture/README.md`):

       ---
       action: link
       from: <id>
       to: <id>
       reason: <the approved reason>
       ---

   Name it `link-<short>.md`; never overwrite a file. Marksource makes the
   links within a second if it is open, else at its next start, and puts a
   file it refuses in `Capture/failed/` with the reason.

   For AI slipbox entries, write the file into `$f/inbox/` instead
   (format in `$f/inbox/README.md`), with the entry ids from the front
   matter of their files in `$f/entries/`:

       ---
       action: link
       from: <entry id>
       to: <entry id>
       reason: <the approved reason>
       ---

Never write "cites" or "derived from" as a reason: the app makes those.
Links cannot be removed from here: say the user removes one in the app
(hover the link, x). Finish with what was linked and what was dropped.
''',
    'tidy.md':
        '''${mode('tidy')}

# Tidy the Marksource slipbox

$notes

$writing

$files

Everything changes through files in `$s/Capture/` (formats in
`$s/Capture/README.md`), and only after the user approved it. On any
note:
- Folder (`action: organise`, folder: made as needed), keywords added
  (keywords:) or removed (remove_keywords:), colour.
- Text and title (`action: edit`): fix mistakes, make a note clearer,
  split or merge ideas, add a file. Fleeting notes have no title. A new
  title follows the title rules in add.md (a permanent note's title is
  its claim, not its topic).
  Literature and permanent notes are the user's own words: keep their
  voice and meaning, never add claims the note does not make, and show
  the new text in full for approval.
- A reference's details (`action: edit` with author, source_title, year,
  source_type, locator, citation_key; only the fields given change). It
  holds no interpretation: what a source says goes in a literature note.
- Folders (`action: folder`): create one, or rename or move one with
  everything in it.
- Deleting (`action: delete`): any notes, with their links. Before asking,
  say how many links go with them, flag permanent notes (deleting one
  returns its fleeting source to the Inbox), and warn when literature
  notes would lose their reference.
Marksource keeps each note as it was in `Capture/done/<file>.previous.md`,
so any change can be undone by hand. Say so when asking.

In the AI slipbox (`$f`, read `$f/INDEX.md` first), through files in
`$f/inbox/` (formats in `$f/inbox/README.md`, entry ids in the front
matter of `$f/entries/`):
- Folder, tags added or removed (remove_tags:), kind (`action: organise`).
- Title, when-to-use line and body (`action: edit`): sharpen a vague
  when-to-use line (it should answer "when would Claude need this?"),
  split an entry over about 1,000 tokens, fix what is out of date. Keep
  each entry to one idea.
- Folders (`action: folder`) and deleting entries (`action: delete`).
Ask whether the user means notes or the AI slipbox when it is not clear.

Making new notes (including a split's new half, which is a fleeting note
or a permanent draft) uses add's format ([add.md](add.md)), written the
same way. A note cannot change type here: promoting is the user's,
through a draft.

1. **Survey.** Read the folders under Notes/, keywords in use (front
   matter), and the notes in scope (named folder or topic, else all). For
   the AI slipbox: INDEX.md (folders are its sections), entries marked
   stale, vague when-to-use lines, entries that repeat each other.
2. **Plan.** List the changes as a table: note, change, why. Keywords
   answer "when would I want to find this?", one spelling each (merge
   "derivative"/"derivatives": add one, remove the other), few per note.
   Folders reuse what exists. For each text edit show the new text in
   full. Deletions list every note by title with its link count.
3. **Ask** the user to approve the plan, or parts of it, and wait.
4. **Apply.** One file per change into `$s/Capture/`, short kebab-case
   names, never over a file:

       ---
       action: organise
       note: <id>
       folder: Calculus/Limits
       keywords: [exam, epsilon-delta]
       remove_keywords: [exams]
       color: "#4f9dde"
       ---

       ---
       action: edit
       note: <id>
       title: <new title, not for fleeting notes>
       ---
       The whole new text (leave it out to change only the title).

       ---
       action: folder
       from: Calculus/Limit
       to: Calculus/Limits
       ---

       ---
       action: delete
       notes: [<id>, <id>]
       ---

   AI slipbox changes go to `$f/inbox/` the same way, with `entry: <id>`
   (or `entries:` to delete) instead of `note:`.

5. Finish with what changed. Marksource applies the files within a second
   if it is open, else at its next start; refused ones go to
   `Capture/failed/` with the reason.
''',
    'explain.md':
        '''${mode('explain')}

# Explain from the Marksource slipbox

Read only: never write or change anything. To act on what you find, name
the mode that does it.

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
   ("Beyond the note: ..."). If a note looks wrong, say so and why, and
   offer tidy to fix it.
5. Name the files you used.
''',
  };
}

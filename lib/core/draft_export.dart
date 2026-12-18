// A draft (an Outline) as one Markdown document: the method's last step,
// reassembling permanent notes into writing. Pure Dart, no I/O; the Drafts
// page copies the text or writes it to `Writing/` in the slipbox.

import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';

/// Folder in the slipbox that exported drafts go to.
const writingRoot = 'Writing';

/// File name for [o] under [writingRoot].
String draftFileName(Outline o) {
  final name = safeFileName(o.title);
  return '${name.isEmpty ? 'Draft' : name}.md';
}

/// [o] as Markdown: the title, then for each note its bridge (if any), its
/// title as a heading and its text, then the sources the notes rest on.
/// Links to other notes become plain text (they would point nowhere
/// outside the app), and `files/` paths are made to work from [writingRoot].
String buildDraftMarkdown(Vault vault, Outline o) {
  final out = StringBuffer('# ${o.title}\n');
  final notes = <Note>[];
  for (final p in o.parts) {
    final n = vault.byId(p.noteId);
    if (n == null) continue;
    notes.add(n);
    out.writeln();
    if (p.bridge.isNotEmpty) {
      out
        ..writeln(p.bridge)
        ..writeln();
    }
    out.writeln('## ${n.title.isEmpty ? 'Untitled' : n.title}');
    final body = unlinkNotes(
      n.body.trim(),
      (_) => true,
    ).replaceAll('](files/', '](../files/');
    if (body.isNotEmpty) {
      out
        ..writeln()
        ..writeln(body);
    }
  }
  final refs = draftSources(vault, notes);
  if (refs.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Sources')
      ..writeln();
    for (final r in refs) {
      out.writeln('- ${citationLine(r.citation!)}');
    }
  }
  return out.toString();
}

/// Reference notes behind [notes], first use first: those a note links to
/// directly, and those cited by literature notes it links to or derives
/// from.
List<Note> draftSources(Vault vault, List<Note> notes) {
  final seen = <String>{};
  final out = <Note>[];
  void add(Note? r) {
    if (r != null && r.type == NoteType.reference && seen.add(r.id)) {
      out.add(r);
    }
  }

  final byFrom = <String, List<Link>>{};
  for (final l in vault.links) {
    (byFrom[l.fromId] ??= []).add(l);
  }
  for (final n in notes) {
    for (final l in byFrom[n.id] ?? const <Link>[]) {
      final t = vault.byId(l.toId);
      if (t == null) continue;
      if (t.type == NoteType.reference) add(t);
      if (t.type == NoteType.literature) {
        for (final c in byFrom[t.id] ?? const <Link>[]) {
          if (c.reason == Vault.reasonCites) add(vault.byId(c.toId));
        }
      }
    }
  }
  return out;
}

/// "Author (year). Title. Locator."
String citationLine(Citation c) {
  final year = c.year == null ? '' : ' (${c.year})';
  final where = c.locator == null || c.locator!.trim().isEmpty
      ? ''
      : ' ${c.locator!.trim()}.';
  return '${c.author}$year. ${c.title}.$where';
}

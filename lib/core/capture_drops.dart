/// Notes and tidy-ups handed to the app as files in a slipbox's `Capture/`
/// folder, by Claude Code's /marksource-add or anything else. Pure Dart:
/// parsing and applying go through the [Vault] API, so every method rule
/// holds. The app reads the folder (platform/store.dart) and moves each
/// file to `Capture/done/` or `Capture/failed/`.
///
/// A new note (the default) becomes a fleeting note in the inbox: never a
/// literature or permanent note, which must be the owner's own words.
///
/// ```
/// ---
/// keywords: [integration, exam]
/// folder: Calculus/Integrals
/// ---
/// Body in Markdown. #tags in the text become keywords too.
/// ```
///
/// An organise file moves an existing note to a folder, adds keywords
/// and/or sets its colour. It never changes a note's text, title or type.
///
/// ```
/// ---
/// action: organise
/// note: 1764670000000000
/// folder: Calculus/Integrals
/// keywords: [exam]
/// color: "#4f9dde"
/// ---
/// ```
///
/// A link file links two notes with a reason (the owner approved it in
/// /marksource-connect); an edit file replaces a fleeting note's text.
/// Literature and permanent notes are never edited: they are the owner's
/// own words.
///
/// ```
/// ---
/// action: link
/// from: 1764670000000000
/// to: 1764670000000001
/// reason: Uses the limit definition to justify the derivative rule
/// ---
/// ```
library;

import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/vault.dart';

enum DropAction { add, organise, link, edit }

/// `Capture/README.md`, written once so the folder explains itself.
const captureReadme = '''# Capture

Drop Markdown files here and Marksource picks them up while it runs (or at
its next start). Each file is applied once, then moved to done/ (or to
failed/, with a .reason.txt beside it).

A new note goes to the Inbox as a fleeting note:

    ---
    keywords: [integration, exam]
    folder: Calculus/Integrals
    ---
    The note in Markdown. #tags in the text become keywords too.

In the note's text:

- Link other notes as [text](note:<id>), the id from the front matter of
  the target's file in Notes/. These are draft links: when you promote the
  note, Marksource offers each one and asks for its reason.
- Show an image with ![alt](files/name.png "Caption") on a line of its
  own, after copying the file into the slipbox's files/ folder (never over
  a file already there).

Organise an existing note (its id is in the front matter of its file in
Notes/). Only the folder, keywords and colour change, never the text:

    ---
    action: organise
    note: 1764670000000000
    folder: Calculus/Integrals
    keywords: [exam]
    color: "#4f9dde"
    ---

Link two notes. Every link needs a reason, in the owner's words or one
they approved:

    ---
    action: link
    from: 1764670000000000
    to: 1764670000000001
    reason: Uses the limit definition to justify the derivative rule
    ---

Replace a fleeting note's text (the body below is the whole new text).
Only fleeting notes: they are still drafts.

    ---
    action: edit
    note: 1764670000000000
    ---
    The new text.

Literature and permanent notes are never made here: they are written in your
own words, through the app.
''';

class CaptureDrop {
  const CaptureDrop({
    required this.action,
    required this.body,
    this.keywords = const [],
    this.folder,
    this.noteId,
    this.toId,
    this.reason,
    this.color,
  });

  final DropAction action;
  final String body;
  final List<String> keywords;
  final String? folder;

  /// For [DropAction.organise]: the note's id (as in its .md front matter).
  final String? noteId;

  /// For [DropAction.link]: the target note and the reason.
  final String? toId;
  final String? reason;

  /// For [DropAction.organise]: `0xRRGGBB`, from `#rrggbb`.
  final int? color;

  /// Reads a drop file. Unknown fields are ignored; an unknown action is an
  /// error rather than a guess, since organise changes existing notes.
  static CaptureDrop parse(String text) {
    final (:fields, :body) = parseFrontMatter(text);
    final action = switch ((fields['action'] ?? 'add').toLowerCase()) {
      'add' || 'note' || 'new' => DropAction.add,
      'organise' || 'organize' || 'move' => DropAction.organise,
      'link' || 'connect' => DropAction.link,
      'edit' || 'rewrite' => DropAction.edit,
      final other => throw FormatException('Unknown action "$other"'),
    };
    final folder = fields['folder'];
    final hex = (fields['color'] ?? fields['colour'] ?? '').replaceFirst(
      '#',
      '',
    );
    final color = hex.isEmpty ? null : int.tryParse(hex, radix: 16);
    if (hex.isNotEmpty && (hex.length != 6 || color == null)) {
      throw FormatException('Colour "$hex" is not #rrggbb');
    }
    return CaptureDrop(
      action: action,
      body: body.trim(),
      keywords: frontMatterList(fields['keywords'] ?? fields['tags']),
      folder: folder == null || folder.isEmpty ? null : folder,
      noteId: fields['note'] ?? fields['id'] ?? fields['from'],
      toId: fields['to'],
      reason: fields['reason'],
      color: color,
    );
  }

  /// Applies this drop to [vault]. Returns a one-line description of what
  /// changed; throws [VaultRuleError] or [FormatException] when it cannot be
  /// applied, leaving the vault as it was.
  String applyTo(Vault vault) {
    switch (action) {
      case DropAction.add:
        if (body.isEmpty) throw const FormatException('The note is empty');
        // Check the folder before anything is created.
        final folder = this.folder == null
            ? null
            : Vault.normaliseFolder(this.folder!);
        final note = vault.capture(body);
        final words = {...keywords, ...inlineTags(body)};
        if (words.isNotEmpty) vault.addKeywords(note.id, words);
        if (folder != null) vault.moveToFolder(note.id, folder);
        return 'a fleeting note';
      case DropAction.organise:
        final id = noteId;
        if (id == null || id.isEmpty) {
          throw const FormatException('An organise file needs note: <id>');
        }
        final note = vault.byId(id);
        if (note == null) throw FormatException('No note with id $id');
        if (folder == null && keywords.isEmpty && color == null) {
          throw const FormatException(
            'Nothing to change: no folder, keywords or colour',
          );
        }
        final target = folder == null ? null : Vault.normaliseFolder(folder!);
        if (target != null) vault.moveToFolder(id, target);
        if (keywords.isNotEmpty) vault.addKeywords(id, keywords);
        if (color != null) vault.setNoteColor(id, color);
        return 'organised "${note.title.isEmpty ? id : note.title}"';
      case DropAction.link:
        final from = _note(vault, noteId, 'from');
        final to = _note(vault, toId, 'to');
        final why = reason?.trim() ?? '';
        if (Vault.isInternalReason(why)) {
          throw FormatException('"$why" is reserved for links the app makes');
        }
        if (vault.outgoing(from.id).any((l) => l.toId == to.id)) {
          throw const FormatException('These notes are already linked');
        }
        vault.link(from.id, to.id, why); // refuses an empty reason
        return 'linked two notes';
      case DropAction.edit:
        final note = _note(vault, noteId, 'note');
        if (note.type != NoteType.fleeting) {
          throw const FormatException(
            'Only fleeting notes are edited from Capture: literature and '
            'permanent notes are your own words',
          );
        }
        vault.editNote(note.id, body: body); // refuses an empty body
        final words = inlineTags(body);
        if (words.isNotEmpty) vault.addKeywords(note.id, words);
        return 'edited a fleeting note';
    }
  }

  static Note _note(Vault vault, String? id, String field) {
    if (id == null || id.isEmpty) {
      throw FormatException('This file needs $field: <note id>');
    }
    return vault.byId(id) ?? (throw FormatException('No note with id $id'));
  }
}

/// A Markdown file's front matter (`key: value` lines between `---`, keys
/// lower-cased, values unquoted) and the text after it. Shared by Capture
/// drops and AI slipbox changes.
({Map<String, String> fields, String body}) parseFrontMatter(String text) {
  final fields = <String, String>{};
  var body = text.replaceAll('\r\n', '\n');
  final fm = RegExp(r'^---\n([\s\S]*?)\n---\n?').firstMatch(body);
  if (fm != null) {
    for (final line in fm[1]!.split('\n')) {
      final i = line.indexOf(':');
      if (i <= 0) continue;
      fields[line.substring(0, i).trim().toLowerCase()] = _unquote(
        line.substring(i + 1),
      );
    }
    body = body.substring(fm.end);
  }
  return (fields: fields, body: body);
}

/// A front-matter list (`[a, "b c", #d]` or `a, b`) as clean items.
List<String> frontMatterList(String? raw) => (raw ?? '')
    .replaceAll(RegExp(r'^\[|\]$'), '')
    .split(',')
    .map(_unquote)
    .map((t) => t.replaceFirst(RegExp('^#'), '').trim())
    .where((t) => t.isNotEmpty)
    .toList();

String _unquote(String s) {
  final t = s.trim();
  if (t.length >= 2 &&
      ((t.startsWith('"') && t.endsWith('"')) ||
          (t.startsWith("'") && t.endsWith("'")))) {
    return t.substring(1, t.length - 1);
  }
  return t;
}

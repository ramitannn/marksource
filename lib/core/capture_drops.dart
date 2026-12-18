/// Notes and changes handed to the app as files in a slipbox's `Capture/`
/// folder, by Claude Code's /ms skill or anything else. Pure
/// Dart: parsing and applying go through the [Vault] API, so every method
/// rule holds. The app reads the folder (platform/store.dart) and moves each
/// file to `Capture/done/` or `Capture/failed/`; a draft waits in
/// `Capture/drafts/` until the owner saves or drops it in the app.
///
/// What a file can do (the `action:` line; `captureReadme` is the full
/// format, written into the folder):
///
/// - add (the default): a new fleeting note in the inbox.
/// - reference: a new reference note (bibliographic record only; one source,
///   one reference note).
/// - promote, literature: a DRAFT of a permanent or literature note. Never
///   saved from here: the app opens it pre-filled in Promote (or the
///   literature dialog) and the owner saves it. A permanent note still needs
///   its source note, a derived-from link and at least one reasoned link.
/// - organise: folder, keywords added or removed, colour.
/// - edit: a note's text or title (any type), or a reference's details. The
///   previous text is kept beside the done file, so the edit can be undone.
/// - link: two notes, with a reason.
/// - folder: create, rename or move a folder.
/// - delete: notes, as the app's Delete does; a copy of each is kept.
library;

import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/vault.dart';

enum DropAction {
  add,
  reference,
  promote,
  literature,
  organise,
  edit,
  link,
  folder,
  delete,
}

/// `Capture/README.md`, written once so the folder explains itself (and
/// refreshed while it is still the app's own text).
const captureReadme = '''# Capture

Drop Markdown files here and Marksource picks them up while it runs (or at
its next start). Each file is applied once, then moved to done/ (or to
failed/, with a .reason.txt beside it). Note ids are in the front matter
of each note's file in Notes/.

## New notes

A new fleeting note for the Inbox (no action line needed):

    ---
    keywords: [integration, exam]
    folder: Calculus/Integrals
    ---
    The note in Markdown. #tags in the text become keywords too.

In a note's text, link other notes as [text](note:<id>): draft links that
Promote offers, asking for a reason. Show an image with
![alt](files/name.png "Caption") on a line of its own, after copying the
file into the slipbox's files/ folder (never over a file already there).

A reference note (the bibliographic record only, no interpretation; a
citation key already in use is refused):

    ---
    action: reference
    author: Sonke Ahrens
    title: How to Take Smart Notes
    year: 2017
    source_type: book
    locator: pp. 12-30
    citation_key: ahrens2017
    keywords: [method]
    folder: Sources
    ---

citation_key may be left out (surname + year). locator is a page range or
URL.

## Drafts for the owner to save

Permanent and literature notes are saved by the owner, in the app. A draft
waits in drafts/ and shows at the top of the Inbox; Review opens it filled
in, ready to change and save.

A permanent note, from a fleeting or literature note (from: its id). With
no from:, the text is first added to the Inbox as a fleeting note and the
draft grows from that:

    ---
    action: promote
    from: 1764670000000000
    title: Washers subtract the hole
    keywords: [volumes]
    ---
    One idea, in full sentences, standing on its own.

    ## Links
    - 1764670000000001: Applies the disk method to a hollow solid
    - [Disk method](note:1764670000000002): Needed to understand this

Every link needs a reason; one left empty is asked for in Promote.

A literature note on one reference (reference: its id or citation key):

    ---
    action: literature
    reference: ahrens2017
    keywords: [method]
    ---
    What the source says, briefly, in your own words (p. 38). The first
    line is the note's label in lists.

## Changing notes

Organise: folder, keywords added or removed, colour. Never the text.

    ---
    action: organise
    note: 1764670000000000
    folder: Calculus/Integrals
    keywords: [exam]
    remove_keywords: [exams]
    color: "#4f9dde"
    ---

Edit a note's text (the body below is the whole new text; left out, the
text stays) and/or its title (not fleeting notes, which have none). The
previous version is kept in done/ as <file>.previous.md.

    ---
    action: edit
    note: 1764670000000000
    title: A better title
    ---
    The whole new text.

Edit a reference's details (only the fields given change):

    ---
    action: edit
    note: 1764670000000000
    year: 2018
    locator: pp. 12-31
    ---

Link two notes. Every link needs a reason:

    ---
    action: link
    from: 1764670000000000
    to: 1764670000000001
    reason: Uses the limit definition to justify the derivative rule
    ---

Folders: create one (to: only), or rename or move one with everything in
it (from: and to:):

    ---
    action: folder
    from: Calculus/Limit
    to: Calculus/Limits
    ---

Delete notes, with their links. Deleting a permanent note returns the
fleeting note it came from to the Inbox. A copy of each is kept in done/:

    ---
    action: delete
    notes: [1764670000000000, 1764670000000001]
    ---
''';

/// What a drop did: one line for the notice, the earlier text of what it
/// changed (kept beside the done file), and for a draft the draft to park.
class DropResult {
  const DropResult(this.summary, {this.previous, this.draft});

  final String summary;
  final String? previous;
  final NoteDraft? draft;
}

class CaptureDrop {
  const CaptureDrop._(this.action, this.fields, this.body);

  final DropAction action;

  /// Front matter, keys lower-cased.
  final Map<String, String> fields;

  /// Everything after the front matter, trimmed.
  final String body;

  /// Keywords given in the front matter (`keywords` or `tags`).
  List<String> get keywords =>
      frontMatterList(fields['keywords'] ?? fields['tags']);

  String? _field(String key) {
    final v = fields[key]?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  String? get _noteId => _field('note') ?? _field('id');

  /// Reads a drop file. Unknown fields are ignored; an unknown action is an
  /// error rather than a guess, since most actions change existing notes.
  static CaptureDrop parse(String text) {
    final (:fields, :body) = parseFrontMatter(text);
    final action = switch ((fields['action'] ?? 'add').trim().toLowerCase()) {
      'add' || 'note' || 'new' || 'fleeting' => DropAction.add,
      'reference' || 'source' => DropAction.reference,
      'promote' || 'permanent' => DropAction.promote,
      'literature' => DropAction.literature,
      'organise' || 'organize' || 'move' => DropAction.organise,
      'edit' || 'rewrite' || 'retitle' => DropAction.edit,
      'link' || 'connect' => DropAction.link,
      'folder' || 'rename-folder' => DropAction.folder,
      'delete' || 'remove' => DropAction.delete,
      final other => throw FormatException('Unknown action "$other"'),
    };
    final drop = CaptureDrop._(action, fields, body.trim());
    drop._color; // a bad colour is refused before anything is applied
    return drop;
  }

  /// `0xRRGGBB` from `color: "#rrggbb"`, or null.
  int? get _color {
    final hex = (fields['color'] ?? fields['colour'] ?? '').trim().replaceFirst(
      '#',
      '',
    );
    if (hex.isEmpty) return null;
    final color = int.tryParse(hex, radix: 16);
    if (hex.length != 6 || color == null) {
      throw FormatException('Colour "$hex" is not #rrggbb');
    }
    return color;
  }

  /// Applies this drop to [vault]. Throws [VaultRuleError] or
  /// [FormatException] when it cannot be applied; everything is checked
  /// before the first change, so a refused file leaves the vault as it was.
  DropResult applyTo(Vault vault) => switch (action) {
    DropAction.add => _add(vault),
    DropAction.reference => _reference(vault),
    DropAction.promote => _promote(vault),
    DropAction.literature => _literature(vault),
    DropAction.organise => _organise(vault),
    DropAction.edit => _edit(vault),
    DropAction.link => _link(vault),
    DropAction.folder => _folder(vault),
    DropAction.delete => _delete(vault),
  };

  String? get _folderField {
    final f = _field('folder');
    return f == null ? null : Vault.normaliseFolder(f);
  }

  DropResult _add(Vault vault) {
    if (body.isEmpty) throw const FormatException('The note is empty');
    final folder = _folderField; // checked before anything is created
    final note = vault.capture(body);
    final words = {...keywords, ...inlineTags(body)};
    if (words.isNotEmpty) vault.addKeywords(note.id, words);
    if (folder != null) vault.moveToFolder(note.id, folder);
    return const DropResult('added a note to your inbox');
  }

  DropResult _reference(Vault vault) {
    if (body.isNotEmpty) {
      throw const FormatException(
        'A reference note holds the bibliographic record only: put what the '
        'source says in a literature note',
      );
    }
    final citation = _citation(null);
    final folder = _folderField;
    final note = vault.addReference(citation); // refuses a duplicate key
    if (keywords.isNotEmpty) vault.addKeywords(note.id, keywords);
    if (folder != null) vault.moveToFolder(note.id, folder);
    return DropResult('added the reference note ${citation.citationKey}');
  }

  /// A citation from the front matter, over [base] (null: a new one, so
  /// title is required and the key may be suggested).
  Citation _citation(Citation? base) {
    final author = _field('author') ?? base?.author ?? '';
    final title =
        _field('source_title') ?? _field('title') ?? base?.title ?? '';
    if (title.isEmpty) {
      throw const FormatException('A reference needs title: <source title>');
    }
    final rawYear = _field('year');
    final year = rawYear == null ? base?.year : int.tryParse(rawYear);
    if (rawYear != null && year == null) {
      throw FormatException('Year "$rawYear" is not a number');
    }
    final key =
        _field('citation_key') ??
        _field('citationkey') ??
        _field('key') ??
        base?.citationKey ??
        suggestCitationKey(author, year?.toString() ?? '');
    if (key.isEmpty) {
      throw const FormatException(
        'A reference needs citation_key: (or an author to suggest one)',
      );
    }
    return Citation(
      author: author,
      title: title,
      year: year,
      sourceType:
          _field('source_type') ??
          _field('sourcetype') ??
          _field('type') ??
          base?.sourceType ??
          'article',
      locator: _field('locator') ?? _field('pages') ?? base?.locator,
      citationKey: key,
    );
  }

  DropResult _promote(Vault vault) {
    final (:text, :links) = splitDraftLinks(body);
    if (text.isEmpty) {
      throw const FormatException('The permanent note has no text');
    }
    final from = _field('from') ?? _noteId;
    final source = from == null ? null : _note(vault, from, 'from');
    if (source != null &&
        source.type != NoteType.fleeting &&
        source.type != NoteType.literature) {
      throw const FormatException(
        'A permanent note grows from a fleeting or literature note',
      );
    }
    for (final MapEntry(key: id, value: reason) in links.entries) {
      _note(vault, id, 'a link');
      if (id == source?.id) {
        throw const FormatException(
          'The source note is linked by the app (derived from)',
        );
      }
      if (Vault.isInternalReason(reason)) {
        throw FormatException('"$reason" is reserved for links the app makes');
      }
    }
    final folder = _folderField;
    // No source given: the text goes to the Inbox first, and the draft
    // grows from it, as any permanent note does.
    final sourceId = source?.id ?? vault.capture(text).id;
    return DropResult(
      'drafted a permanent note',
      draft: NoteDraft(
        kind: DraftKind.permanent,
        sourceId: sourceId,
        title: _field('title') ?? '',
        body: text,
        links: links,
        keywords: keywords,
        folder: folder,
      ),
    );
  }

  DropResult _literature(Vault vault) {
    final (:text, links: _) = splitDraftLinks(body);
    if (text.isEmpty) {
      throw const FormatException('The literature note has no text');
    }
    final key = _field('reference') ?? _field('cites') ?? _noteId;
    if (key == null) {
      throw const FormatException(
        'A literature note needs reference: <id or citation key>',
      );
    }
    final ref = vault.byId(key) ?? vault.findReference(key);
    if (ref == null || ref.type != NoteType.reference) {
      throw FormatException('No reference note with id or key $key');
    }
    return DropResult(
      'drafted a literature note',
      draft: NoteDraft(
        kind: DraftKind.literature,
        sourceId: ref.id,
        body: text,
        keywords: keywords,
        folder: _folderField,
      ),
    );
  }

  DropResult _organise(Vault vault) {
    final id = _noteId;
    if (id == null) {
      throw const FormatException('An organise file needs note: <id>');
    }
    final note = _note(vault, id, 'note');
    final remove = frontMatterList(
      fields['remove_keywords'] ?? fields['remove_tags'],
    );
    final color = _color;
    final folder = _folderField;
    if (folder == null && keywords.isEmpty && remove.isEmpty && color == null) {
      throw const FormatException(
        'Nothing to change: no folder, keywords or colour',
      );
    }
    final previous = noteSnapshot(vault, note);
    if (folder != null) vault.moveToFolder(id, folder);
    for (final k in remove) {
      vault.removeKeyword(id, k);
    }
    if (keywords.isNotEmpty) vault.addKeywords(id, keywords);
    if (color != null) vault.setNoteColor(id, color);
    return DropResult('organised "${_label(note)}"', previous: previous);
  }

  DropResult _edit(Vault vault) {
    final note = _note(vault, _noteId, 'note');
    final previous = noteSnapshot(vault, note);
    if (note.type == NoteType.reference) {
      if (body.isNotEmpty) {
        throw const FormatException(
          'A reference note has no text: change its details '
          '(author, title, year, source_type, locator, citation_key)',
        );
      }
      const citationFields = {
        'author',
        'title',
        'source_title',
        'year',
        'source_type',
        'sourcetype',
        'type',
        'locator',
        'pages',
        'citation_key',
        'citationkey',
        'key',
      };
      if (!citationFields.any((f) => _field(f) != null)) {
        throw const FormatException('Nothing to change in the reference');
      }
      vault.editCitation(note.id, _citation(note.citation));
      return DropResult(
        'corrected the reference "${_label(note)}"',
        previous: previous,
      );
    }
    final title = fields.containsKey('title') ? fields['title']!.trim() : null;
    if (body.isEmpty && title == null) {
      throw const FormatException('Nothing to change: no title or text');
    }
    if (note.type == NoteType.fleeting && (title ?? '').isNotEmpty) {
      throw const FormatException('Fleeting notes have no title');
    }
    vault.editNote(
      note.id,
      title: note.type == NoteType.fleeting ? null : title,
      body: body.isEmpty ? note.body : body,
    );
    final words = inlineTags(body);
    if (words.isNotEmpty) vault.addKeywords(note.id, words);
    return DropResult(
      body.isEmpty ? 'retitled "${_label(note)}"' : 'edited "${_label(note)}"',
      previous: previous,
    );
  }

  DropResult _link(Vault vault) {
    final from = _note(vault, _field('from') ?? _noteId, 'from');
    final to = _note(vault, _field('to'), 'to');
    final why = _field('reason') ?? '';
    if (Vault.isInternalReason(why)) {
      throw FormatException('"$why" is reserved for links the app makes');
    }
    if (vault.outgoing(from.id).any((l) => l.toId == to.id)) {
      throw const FormatException('These notes are already linked');
    }
    vault.link(from.id, to.id, why); // refuses an empty reason
    return const DropResult('linked two notes');
  }

  DropResult _folder(Vault vault) {
    final from = _field('from');
    final to = _field('to') ?? _field('folder');
    if (to == null) {
      throw const FormatException('A folder file needs to: <folder>');
    }
    if (from == null) {
      final made = vault.createFolder(to);
      return DropResult('made the folder $made');
    }
    final source = Vault.normaliseFolder(from);
    if (source == null ||
        !vault.folders.any((f) => f.toLowerCase() == source.toLowerCase())) {
      throw FormatException('No folder $from');
    }
    vault.renameFolder(source, to);
    return DropResult(
      'moved the folder $source to ${Vault.normaliseFolder(to)}',
    );
  }

  DropResult _delete(Vault vault) {
    final ids = {...frontMatterList(fields['notes']), ?_noteId};
    if (ids.isEmpty) {
      throw const FormatException('A delete file needs notes: [<id>, ...]');
    }
    final notes = [for (final id in ids) _note(vault, id, 'notes')];
    final previous = notes
        .map((n) => noteSnapshot(vault, n))
        .join('\n<!-- next note -->\n\n');
    final links = vault.linksTouching(ids);
    vault.deleteNotes(ids);
    final what = notes.length == 1
        ? '"${_label(notes.single)}"'
        : '${notes.length} notes';
    final linked = links == 0
        ? ''
        : ' and ${links == 1 ? 'a link' : '$links links'}';
    return DropResult('deleted $what$linked', previous: previous);
  }

  static String _label(Note n) {
    final t = n.title.trim();
    if (t.isNotEmpty) return t;
    final line = n.body.trim().split('\n').first;
    return line.length > 40 ? '${line.substring(0, 40)}...' : line;
  }

  static Note _note(Vault vault, String? id, String field) {
    if (id == null || id.isEmpty) {
      throw FormatException('This file needs $field: <note id>');
    }
    return vault.byId(id) ?? (throw FormatException('No note with id $id'));
  }
}

enum DraftKind { permanent, literature }

/// A permanent or literature note Claude drafted, waiting for the owner to
/// review and save it in the app (`Capture/drafts/`). Nothing in the vault
/// changes until they do.
class NoteDraft {
  const NoteDraft({
    required this.kind,
    required this.sourceId,
    this.title = '',
    required this.body,
    this.links = const {},
    this.keywords = const [],
    this.folder,
  });

  final DraftKind kind;

  /// Permanent: the fleeting or literature note it grows from. Literature:
  /// the reference note it cites.
  final String sourceId;
  final String title;
  final String body;

  /// Target id -> reason (may be empty: asked for in Promote).
  final Map<String, String> links;
  final List<String> keywords;
  final String? folder;

  /// The draft as a drop file, ids resolved, for `Capture/drafts/`.
  String toText() {
    String q(String s) => '"${s.replaceAll('"', "'")}"';
    final out = StringBuffer('---\n');
    if (kind == DraftKind.permanent) {
      out.writeln('action: promote');
      out.writeln('from: $sourceId');
      if (title.isNotEmpty) out.writeln('title: ${q(title)}');
    } else {
      out
        ..writeln('action: literature')
        ..writeln('reference: $sourceId');
    }
    if (keywords.isNotEmpty) {
      out.writeln('keywords: [${keywords.map(q).join(', ')}]');
    }
    if (folder != null) out.writeln('folder: ${q(folder!)}');
    out
      ..writeln('---')
      ..writeln(body);
    if (links.isNotEmpty) {
      out
        ..writeln()
        ..writeln('## Links');
      for (final MapEntry(key: id, value: reason) in links.entries) {
        out.writeln(reason.isEmpty ? '- $id' : '- $id: $reason');
      }
    }
    return out.toString();
  }

  /// Reads a parked draft (see [toText]); null if it is not one.
  static NoteDraft? parse(String text) {
    final (:fields, :body) = parseFrontMatter(text);
    final kind = switch ((fields['action'] ?? '').toLowerCase()) {
      'promote' => DraftKind.permanent,
      'literature' => DraftKind.literature,
      _ => null,
    };
    final source = kind == DraftKind.permanent
        ? fields['from']
        : fields['reference'];
    if (kind == null || source == null || source.isEmpty) return null;
    final (text: t, :links) = splitDraftLinks(body.trim());
    final folder = fields['folder'];
    return NoteDraft(
      kind: kind,
      sourceId: source,
      title: fields['title'] ?? '',
      body: t,
      links: links,
      keywords: frontMatterList(fields['keywords']),
      folder: folder == null || folder.isEmpty ? null : folder,
    );
  }
}

/// A draft's text and the links listed under a closing `## Links` heading,
/// one a line: `- <id>: reason` or `- [text](note:<id>): reason`.
({String text, Map<String, String> links}) splitDraftLinks(String body) {
  final lines = body.replaceAll('\r\n', '\n').split('\n');
  final at = lines.lastIndexWhere(
    (l) => RegExp(r'^##\s+links\s*$', caseSensitive: false).hasMatch(l),
  );
  if (at < 0) return (text: body.trim(), links: const {});
  final item = RegExp(
    r'^\s*[-*]\s*(?:\[[^\]]*\]\(note:([^)\s]+)\)|([A-Za-z0-9_-]+))\s*(?:[:\-]\s*)?(.*)$',
  );
  final links = <String, String>{};
  for (final line in lines.skip(at + 1)) {
    if (line.trim().isEmpty) continue;
    final m = item.firstMatch(line);
    if (m == null) {
      throw FormatException('Cannot read the link line "${line.trim()}"');
    }
    links[m[1] ?? m[2]!] = m[3]!.trim();
  }
  return (text: lines.take(at).join('\n').trim(), links: links);
}

/// A note as Markdown, links both ways included: what an edit or delete
/// keeps beside its done file, so the change can be undone by hand.
String noteSnapshot(Vault vault, Note n) {
  String q(String s) => '"${s.replaceAll('"', "'")}"';
  final out = StringBuffer('---\n')
    ..writeln('id: ${n.id}')
    ..writeln('type: ${n.type.name}');
  if (n.title.isNotEmpty) out.writeln('title: ${q(n.title)}');
  if (n.keywords.isNotEmpty) {
    out.writeln('keywords: [${n.keywords.map(q).join(', ')}]');
  }
  if (n.folder != null) out.writeln('folder: ${q(n.folder!)}');
  if (n.color != null) {
    out.writeln('color: "#${n.color!.toRadixString(16).padLeft(6, '0')}"');
  }
  final c = n.citation;
  if (c != null) {
    out
      ..writeln('author: ${q(c.author)}')
      ..writeln('year: ${c.year ?? ''}')
      ..writeln('source_type: ${c.sourceType}')
      ..writeln('locator: ${q(c.locator ?? '')}')
      ..writeln('citation_key: ${c.citationKey}');
  }
  out
    ..writeln('---')
    ..writeln(n.body);
  final outgoing = vault.outgoing(n.id);
  final incoming = vault.links.where((l) => l.toId == n.id).toList();
  if (outgoing.isNotEmpty || incoming.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Links');
    for (final l in outgoing) {
      out.writeln('- to ${l.toId}: ${l.reason}');
    }
    for (final l in incoming) {
      out.writeln('- from ${l.fromId}: ${l.reason}');
    }
  }
  return out.toString();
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

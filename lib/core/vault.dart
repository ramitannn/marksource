// Core data model and method rules. Pure Dart: no Flutter imports, so this
// file can be exercised headless with `dart run bin/try_vault.dart`.

import 'dart:async';

enum NoteType { fleeting, literature, reference, permanent }

/// Bibliographic record carried only by reference notes. No interpretation.
class Citation {
  final String author;
  final String title;
  final int? year;
  final String sourceType; // book, article, web, talk, ...
  final String? locator; // page range or URL
  final String citationKey;

  const Citation({
    required this.author,
    required this.title,
    this.year,
    required this.sourceType,
    this.locator,
    required this.citationKey,
  });
}

class Note {
  final String id;
  final NoteType type;
  final DateTime created;
  final Citation? citation;
  final Set<String> _keywords = {};

  // Title and body change only through Vault.editNote. Body is Markdown.
  String _title;
  String _body;
  DateTime? _updated;

  Note._({
    required this.id,
    required this.type,
    this._title = '',
    this._body = '',
    required this.created,
    this.citation,
  });

  String get title => _title;
  String get body => _body;

  /// Last edit time; null if never edited.
  DateTime? get updated => _updated;

  // Path to the source PDF; reference notes only. Points at the original
  // file for now; once persistence exists the file is copied into the vault.
  String? _pdfPath;
  String? get pdfPath => _pdfPath;

  List<String> get keywords => List.unmodifiable(_keywords);

  @override
  String toString() => '${type.name}($id): ${title.isNotEmpty ? title : body}';
}

class Link {
  final String fromId;
  final String toId;
  final String reason;

  const Link(this.fromId, this.toId, this.reason);
}

/// Thrown when an action would break a Zettelkasten method rule.
class VaultRuleError implements Exception {
  final String message;
  VaultRuleError(this.message);

  @override
  String toString() => 'VaultRuleError: $message';
}

/// The single "brain": owns all notes and links and enforces every rule.
/// Callers read through the unmodifiable getters and change state only via
/// the action methods.
class Vault {
  static const reasonCites = 'cites';
  static const reasonDerivedFrom = 'derived from';

  final List<Note> _notes = [];
  final List<Link> _links = [];
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _lastIdMicros = 0;

  List<Note> get notes => List.unmodifiable(_notes);
  List<Link> get links => List.unmodifiable(_links);

  /// Fires after every successful change. The UI layer wraps this in a
  /// ChangeNotifier so Vault stays free of Flutter.
  Stream<void> get changes => _changes.stream;

  // Ids are timestamp-based and never change. Bumped by one microsecond on
  // collision so rapid captures stay unique.
  String _newId() {
    var micros = DateTime.now().microsecondsSinceEpoch;
    if (micros <= _lastIdMicros) micros = _lastIdMicros + 1;
    _lastIdMicros = micros;
    return micros.toString();
  }

  void _changed() => _changes.add(null);

  Note? byId(String id) {
    for (final n in _notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Note _require(String id) =>
      byId(id) ?? (throw VaultRuleError('No note with id $id'));

  // Capture and inbox

  Note capture(String body) {
    final note = Note._(
      id: _newId(),
      type: NoteType.fleeting,
      body: body,
      created: DateTime.now(),
    );
    _notes.add(note);
    _changed();
    return note;
  }

  /// Unprocessed fleeting notes, oldest first. A fleeting note leaves the
  /// inbox when it is promoted (gains a derived-from backlink) or discarded.
  List<Note> inbox() {
    final promoted = {
      for (final l in _links)
        if (l.reason == reasonDerivedFrom) l.toId,
    };
    return _notes
        .where((n) => n.type == NoteType.fleeting && !promoted.contains(n.id))
        .toList()
      ..sort((a, b) => a.created.compareTo(b.created));
  }

  /// Deletes a fleeting note. Only fleeting notes are disposable.
  void discard(String id) {
    final note = _require(id);
    if (note.type != NoteType.fleeting) {
      throw VaultRuleError('Only fleeting notes can be discarded');
    }
    _notes.remove(note);
    _links.removeWhere((l) => l.fromId == id || l.toId == id);
    _changed();
  }

  // Sources

  /// Returns an existing reference with the same citation key, if any.
  Note? findReference(String citationKey) {
    for (final n in _notes) {
      if (n.type == NoteType.reference &&
          n.citation!.citationKey == citationKey) {
        return n;
      }
    }
    return null;
  }

  Note addReference(Citation citation) {
    if (findReference(citation.citationKey) != null) {
      throw VaultRuleError(
        'Reference ${citation.citationKey} already exists; one source, one reference note',
      );
    }
    final note = Note._(
      id: _newId(),
      type: NoteType.reference,
      title: citation.title,
      created: DateTime.now(),
      citation: citation,
    );
    _notes.add(note);
    _changed();
    return note;
  }

  /// A literature note cannot exist without a link to its reference note.
  Note addLiterature(String body, {required String referenceId}) {
    final ref = _require(referenceId);
    if (ref.type != NoteType.reference) {
      throw VaultRuleError('Literature notes must cite a reference note');
    }
    if (body.trim().isEmpty) {
      throw VaultRuleError('Literature note body is empty');
    }
    final note = Note._(
      id: _newId(),
      type: NoteType.literature,
      body: body,
      created: DateTime.now(),
    );
    _notes.add(note);
    _links.add(Link(note.id, ref.id, reasonCites));
    _changed();
    return note;
  }

  /// Literature notes written from one reference.
  List<Note> literatureFor(String referenceId) =>
      backlinks(referenceId)
          .where((n) => n.type == NoteType.literature)
          .toList();

  // Promotion

  /// Creates a NEW permanent note from a fleeting or literature note. The
  /// original is never edited. Requires at least one link, with a reason, to
  /// an existing note other than the source; the derived-from link does not
  /// count towards that.
  Note promote(
    String sourceId, {
    required String title,
    required String body,
    required Map<String, String> linksTo, // toId -> reason
  }) {
    final source = _require(sourceId);
    if (source.type != NoteType.fleeting &&
        source.type != NoteType.literature) {
      throw VaultRuleError('Only fleeting or literature notes can be promoted');
    }
    if (body.trim().isEmpty) {
      throw VaultRuleError('Permanent note body is empty');
    }
    if (linksTo.isEmpty) {
      throw VaultRuleError('A permanent note needs at least one link');
    }
    for (final entry in linksTo.entries) {
      _require(entry.key);
      if (entry.key == sourceId) {
        throw VaultRuleError('The source note does not count as a link');
      }
      if (entry.value.trim().isEmpty) {
        throw VaultRuleError('Every link needs a reason');
      }
    }
    final note = Note._(
      id: _newId(),
      type: NoteType.permanent,
      title: title,
      body: body,
      created: DateTime.now(),
    );
    _notes.add(note);
    _links.add(Link(note.id, sourceId, reasonDerivedFrom));
    for (final entry in linksTo.entries) {
      _links.add(Link(note.id, entry.key, entry.value.trim()));
    }
    _changed();
    return note;
  }

  /// Adds a reasoned link between two existing notes.
  void link(String fromId, String toId, String reason) {
    _require(fromId);
    _require(toId);
    if (fromId == toId) throw VaultRuleError('A note cannot link to itself');
    if (reason.trim().isEmpty) {
      throw VaultRuleError('Every link needs a reason');
    }
    _links.add(Link(fromId, toId, reason.trim()));
    _changed();
  }

  // Source files

  /// Attaches (or replaces) the PDF of a reference note. The PDF is the
  /// source itself, so it belongs to the one reference note for that source.
  /// Stores the path only; checking the file exists is the caller's job, so
  /// this file stays free of dart:io.
  void attachPdf(String referenceId, String path) {
    final note = _require(referenceId);
    if (note.type != NoteType.reference) {
      throw VaultRuleError('Only reference notes can hold a source PDF');
    }
    if (!path.toLowerCase().endsWith('.pdf')) {
      throw VaultRuleError('Not a PDF: $path');
    }
    note._pdfPath = path;
    _changed();
  }

  void detachPdf(String referenceId) {
    final note = _require(referenceId);
    if (note._pdfPath == null) return;
    note._pdfPath = null;
    _changed();
  }

  // Editing

  /// Whether [note] may be edited in place. Reference notes hold
  /// bibliographic data, not prose, so they are excluded.
  static bool isEditable(Note note) => note.type != NoteType.reference;

  /// Edits a note in place. Promotion is separate and always creates a new
  /// note; this is for refining a note's own text. Fleeting notes have no
  /// title (body and timestamp only).
  void editNote(String id, {String? title, required String body}) {
    final note = _require(id);
    if (!isEditable(note)) {
      throw VaultRuleError('Reference notes cannot be edited as text');
    }
    if (body.trim().isEmpty) {
      throw VaultRuleError('Body is empty; discard the note instead');
    }
    if (note.type == NoteType.fleeting && (title ?? '').trim().isNotEmpty) {
      throw VaultRuleError('Fleeting notes have no title');
    }
    note._body = body;
    if (title != null) note._title = title.trim();
    note._updated = DateTime.now();
    _changed();
  }

  // Keywords and lookup

  static String _normalise(String keyword) => keyword.trim().toLowerCase();

  void addKeywords(String id, Iterable<String> keywords) {
    final note = _require(id);
    final cleaned = keywords.map(_normalise).where((k) => k.isNotEmpty);
    note._keywords.addAll(cleaned);
    _changed();
  }

  List<Note> byKeyword(String keyword) {
    final k = _normalise(keyword);
    return _notes.where((n) => n._keywords.contains(k)).toList();
  }

  /// Case-insensitive substring match on title and body.
  List<Note> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return _notes
        .where(
          (n) =>
              n.title.toLowerCase().contains(q) ||
              n.body.toLowerCase().contains(q),
        )
        .toList();
  }

  List<Link> outgoing(String id) =>
      _links.where((l) => l.fromId == id).toList();

  /// Notes that link to [id]. Computed from links, never stored.
  List<Note> backlinks(String id) => [
    for (final l in _links)
      if (l.toId == id) ?byId(l.fromId),
  ];

  // Reassembly

  /// Breadth-first gather of notes within [hops] links of [startId], following
  /// links in both directions. Start note first, then nearer before further.
  List<Note> gather(String startId, {int hops = 2}) {
    final start = _require(startId);
    final seen = <String>{start.id};
    final result = <Note>[start];
    var frontier = [start.id];
    for (var depth = 0; depth < hops && frontier.isNotEmpty; depth++) {
      final next = <String>[];
      for (final id in frontier) {
        for (final l in _links) {
          final other = l.fromId == id
              ? l.toId
              : (l.toId == id ? l.fromId : null);
          if (other != null && seen.add(other)) {
            next.add(other);
            result.add(_require(other));
          }
        }
      }
      frontier = next;
    }
    return result;
  }

  /// Joins bodies in the user's chosen order into a draft.
  String draft(List<String> orderedIds) =>
      orderedIds.map((id) => _require(id).body).join('\n\n');

  void dispose() => _changes.close();
}

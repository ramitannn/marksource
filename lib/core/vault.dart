// Core data model and method rules. Pure Dart: no Flutter imports, so this
// file can be exercised headless with `dart run bin/try_vault.dart`.

import 'dart:async';
import 'dart:collection';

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

  // Display colour as 0xRRGGBB, set through Vault.setNoteColor. Cosmetic
  // only: no rule depends on it.
  int? _color;
  int? get color => _color;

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

/// Thrown when a saved vault cannot be read. Loading stops; nothing partial.
class VaultFormatError implements Exception {
  final String message;
  VaultFormatError(this.message);

  @override
  String toString() => 'VaultFormatError: $message';
}

/// The single "brain": owns all notes and links and enforces every rule.
/// Callers read through the unmodifiable getters and change state only via
/// the action methods.
class Vault {
  static const reasonCites = 'cites';
  static const reasonDerivedFrom = 'derived from';

  final List<Note> _notes = [];
  final Map<String, Note> _byId = {}; // index over _notes, kept in step
  final List<Link> _links = [];
  final Map<String, int> _keywordColors = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _lastIdMicros = 0;

  // Read-only views, not copies: these are read on every rebuild.
  List<Note> get notes => UnmodifiableListView(_notes);
  List<Link> get links => UnmodifiableListView(_links);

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

  Note? byId(String id) => _byId[id];

  void _addNote(Note note) {
    _notes.add(note);
    _byId[note.id] = note;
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
    _addNote(note);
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
    _byId.remove(id);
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
    _addNote(note);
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
    _addNote(note);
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

  /// Whether a note promoted from [sourceId] has anything to link to: any
  /// note other than the source that is not fleeting (fleeting notes are
  /// never link targets).
  bool hasLinkTargets({String? excluding}) =>
      _notes.any((n) => n.type != NoteType.fleeting && n.id != excluding);

  /// Creates a NEW permanent note from a fleeting or literature note. The
  /// original is never edited. Requires at least one link, with a reason, to
  /// an existing note other than the source; the derived-from link does not
  /// count towards that.
  ///
  /// One exception: when the vault has nothing to link to yet (only
  /// fleeting notes), the first permanent note may have no links, or the
  /// vault could never get started. Every later note must link.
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
    if (linksTo.isEmpty && hasLinkTargets(excluding: sourceId)) {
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
    _addNote(note);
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

  void removeKeyword(String id, String keyword) {
    final note = _require(id);
    if (note._keywords.remove(_normalise(keyword))) _changed();
  }

  /// Every keyword in use, sorted.
  List<String> get allKeywords =>
      {for (final n in _notes) ...n._keywords}.toList()..sort();

  // Colours. Cosmetic metadata, allowed on every note type including
  // references, since it changes nothing about the note's content.

  static void _checkColor(int? rgb) {
    if (rgb != null && (rgb < 0 || rgb > 0xFFFFFF)) {
      throw VaultRuleError('Colour must be 0xRRGGBB');
    }
  }

  /// Sets or clears (null) a note's own colour.
  void setNoteColor(String id, int? rgb) {
    _checkColor(rgb);
    final note = _require(id);
    if (note._color == rgb) return;
    note._color = rgb;
    _changed();
  }

  /// Keyword colours, keyed by normalised keyword. Kept when no note uses
  /// the keyword any more, so re-adding it brings its colour back.
  Map<String, int> get keywordColors => Map.unmodifiable(_keywordColors);

  int? keywordColor(String keyword) => _keywordColors[_normalise(keyword)];

  /// Sets or clears (null) the colour of [keyword].
  void setKeywordColor(String keyword, int? rgb) {
    _checkColor(rgb);
    final k = _normalise(keyword);
    if (k.isEmpty) throw VaultRuleError('Keyword is empty');
    if (_keywordColors[k] == rgb) return;
    if (rgb == null) {
      _keywordColors.remove(k);
    } else {
      _keywordColors[k] = rgb;
    }
    _changed();
  }

  /// Colour to show for [note]: its own colour, else the colour of its first
  /// coloured keyword, else null (the UI falls back to a neutral grey).
  int? colorOf(Note note) {
    if (note._color != null) return note._color;
    for (final k in note._keywords) {
      final c = _keywordColors[k];
      if (c != null) return c;
    }
    return null;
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

  // Serialisation. Plain JSON maps; encoding and file I/O live in
  // platform/store.dart so this file stays free of dart:io.
  //
  // Format (documented, open on purpose):
  // {
  //   "format": "zettel-vault", "version": 1,
  //   "notes": [{ "id", "type", "title", "body", "created", "updated"?,
  //               "keywords": [...], "citation"?: {...}, "pdf"?,
  //               "color"? }],
  //   "links": [{ "from", "to", "reason" }],
  //   "keywordColors"?: { "keyword": "#rrggbb" }
  // }
  // Colours are "#rrggbb". They are optional and cosmetic, so a malformed
  // colour is dropped on load rather than refusing the vault.
  // Dates are ISO 8601. "pdf" is relative to the vault folder when the file
  // was imported, absolute otherwise.

  static const formatName = 'zettel-vault';
  static const formatVersion = 1;

  Map<String, Object?> toJson() => {
    'format': formatName,
    'version': formatVersion,
    'notes': [
      for (final n in _notes)
        {
          'id': n.id,
          'type': n.type.name,
          'title': n._title,
          'body': n._body,
          'created': n.created.toIso8601String(),
          if (n._updated != null) 'updated': n._updated!.toIso8601String(),
          'keywords': n._keywords.toList(),
          if (n.citation != null)
            'citation': {
              'author': n.citation!.author,
              'title': n.citation!.title,
              if (n.citation!.year != null) 'year': n.citation!.year,
              'sourceType': n.citation!.sourceType,
              if (n.citation!.locator != null) 'locator': n.citation!.locator,
              'citationKey': n.citation!.citationKey,
            },
          if (n._pdfPath != null) 'pdf': n._pdfPath,
          if (n._color != null) 'color': _hex(n._color!),
        },
    ],
    'links': [
      for (final l in _links)
        {'from': l.fromId, 'to': l.toId, 'reason': l.reason},
    ],
    if (_keywordColors.isNotEmpty)
      'keywordColors': {
        for (final e in _keywordColors.entries) e.key: _hex(e.value),
      },
  };

  static String _hex(int rgb) => '#${rgb.toRadixString(16).padLeft(6, '0')}';

  static int? _parseHex(Object? v) {
    if (v is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) {
      return null;
    }
    return int.parse(v.substring(1), radix: 16);
  }

  /// Rebuilds a vault from [toJson] output. Throws [VaultFormatError] on
  /// anything malformed rather than loading part of a vault.
  static Vault fromJson(Map<String, Object?> json) {
    T field<T>(Map<String, Object?> m, String key, String where) {
      final v = m[key];
      if (v is! T) {
        throw VaultFormatError('$where: "$key" missing or wrong type');
      }
      return v;
    }

    if (json['format'] != formatName) {
      throw VaultFormatError('Not a zettel vault file');
    }
    final version = json['version'];
    if (version is! int || version > formatVersion) {
      throw VaultFormatError(
        'Vault file version $version is newer than this app understands',
      );
    }

    final v = Vault();
    final ids = <String>{};
    for (final (i, raw) in field<List>(json, 'notes', 'vault').indexed) {
      if (raw is! Map<String, Object?>) {
        throw VaultFormatError('note $i: not an object');
      }
      final where = 'note $i';
      final id = field<String>(raw, 'id', where);
      if (!ids.add(id)) throw VaultFormatError('$where: duplicate id $id');
      final typeName = field<String>(raw, 'type', where);
      final type = NoteType.values.where((t) => t.name == typeName).firstOrNull;
      if (type == null) {
        throw VaultFormatError('$where: unknown type $typeName');
      }
      final created = DateTime.tryParse(field<String>(raw, 'created', where));
      if (created == null) throw VaultFormatError('$where: bad created date');

      Citation? citation;
      final c = raw['citation'];
      if (c is Map<String, Object?>) {
        citation = Citation(
          author: field<String>(c, 'author', '$where citation'),
          title: field<String>(c, 'title', '$where citation'),
          year: c['year'] is int ? c['year'] as int : null,
          sourceType: field<String>(c, 'sourceType', '$where citation'),
          locator: c['locator'] is String ? c['locator'] as String : null,
          citationKey: field<String>(c, 'citationKey', '$where citation'),
        );
      }
      if (type == NoteType.reference && citation == null) {
        throw VaultFormatError('$where: reference without citation');
      }

      final note = Note._(
        id: id,
        type: type,
        title: raw['title'] is String ? raw['title'] as String : '',
        body: raw['body'] is String ? raw['body'] as String : '',
        created: created,
        citation: citation,
      );
      final updated = raw['updated'];
      if (updated is String) note._updated = DateTime.tryParse(updated);
      final kws = raw['keywords'];
      if (kws is List) note._keywords.addAll(kws.whereType<String>());
      if (raw['pdf'] is String) note._pdfPath = raw['pdf'] as String;
      note._color = _parseHex(raw['color']);
      v._addNote(note);

      // Keep new ids increasing past every loaded one.
      final micros = int.tryParse(id);
      if (micros != null && micros > v._lastIdMicros) v._lastIdMicros = micros;
    }

    for (final (i, raw) in field<List>(json, 'links', 'vault').indexed) {
      if (raw is! Map<String, Object?>) {
        throw VaultFormatError('link $i: not an object');
      }
      final from = field<String>(raw, 'from', 'link $i');
      final to = field<String>(raw, 'to', 'link $i');
      if (!ids.contains(from) || !ids.contains(to)) {
        throw VaultFormatError('link $i: points at a missing note');
      }
      v._links.add(Link(from, to, field<String>(raw, 'reason', 'link $i')));
    }

    final kc = json['keywordColors'];
    if (kc is Map<String, Object?>) {
      for (final e in kc.entries) {
        final k = _normalise(e.key);
        final c = _parseHex(e.value);
        if (k.isNotEmpty && c != null) v._keywordColors[k] = c;
      }
    }
    return v;
  }
}

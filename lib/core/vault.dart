// Core data model and method rules. Pure Dart: no Flutter imports, so this
// file can be exercised headless with `dart run bin/try_vault.dart`.

import 'dart:async';
import 'dart:collection';

import 'package:marksource/core/note_links.dart';

enum NoteType { fleeting, literature, reference, permanent }

/// "Sonke Ahrens" + "2017" -> "ahrens2017". Last word of the author, letters
/// only, lower case. Empty if there is no author yet.
String suggestCitationKey(String author, String year) {
  final words = author.trim().split(RegExp(r'\s+'));
  final surname = words.last.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (surname.isEmpty) return '';
  return '$surname${year.trim()}';
}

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

  /// Bibliographic record; reference notes only. Changes only through
  /// [Vault.editCitation].
  Citation? get citation => _citation;
  Citation? _citation;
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
    this._citation,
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

  // Folder path ("Calculus/Limits"), set through Vault.moveToFolder. Null
  // means no folder. Organisation only: links and keywords still carry the
  // structure, and no method rule depends on folders.
  String? _folder;
  String? get folder => _folder;

  @override
  String toString() => '${type.name}($id): ${title.isNotEmpty ? title : body}';
}

class Link {
  final String fromId;
  final String toId;
  final String reason;

  const Link(this.fromId, this.toId, this.reason);
}

/// One step of an outline: a permanent note, and the bridge written before
/// it (how the text gets from the previous note to this one).
class OutlinePart {
  OutlinePart._(this.noteId, [this._bridge = '']);

  final String noteId;
  String _bridge;
  String get bridge => _bridge;
}

/// A draft in the making (Drafts page; the method's reassemble step):
/// permanent notes in the order the writing will follow. It points at the
/// notes and never changes them; the text is built on export.
class Outline {
  Outline._(this.id, this._title, this.created);

  final String id;
  final DateTime created;
  String _title;
  String get title => _title;
  final List<OutlinePart> _parts = [];
  List<OutlinePart> get parts => UnmodifiableListView(_parts);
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
/// A note's text as search compares it, with what it was folded from.
class _SearchText {
  _SearchText({
    required this.rawTitle,
    required this.rawBody,
    required this.rawCitation,
    required this.rawKeywords,
    required this.title,
    required this.body,
    required this.keywords,
    required this.keywordText,
    required this.cite,
  });

  final String rawTitle;
  final String rawBody;
  final Citation? rawCitation;
  final String rawKeywords;
  final String title;
  final String body;
  final List<String> keywords;
  final String keywordText;
  final String cite;
}

class Vault {
  static const reasonCites = 'cites';
  static const reasonDerivedFrom = 'derived from';

  final List<Note> _notes = [];
  final Map<String, Note> _byId = {}; // index over _notes, kept in step
  final List<Link> _links = [];
  final List<Outline> _outlines = [];
  final Map<String, int> _keywordColors = {};

  /// Every folder, parents included, so empty folders exist too.
  final Set<String> _folders = {};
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

  void _changed() {
    _inbox = null;
    _changes.add(null);
  }

  /// [inbox], kept until the next change: the sidebar, the list, the note
  /// pane and the tray all ask for it on every frame.
  List<Note>? _inbox;

  Note? byId(String id) => _byId[id];

  void _addNote(Note note) {
    _inbox = null;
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
      body: unlinkNotes(body, (id) => !_byId.containsKey(id)),
      created: DateTime.now(),
    );
    _addNote(note);
    _changed();
    return note;
  }

  /// Unprocessed fleeting notes, oldest first. A fleeting note leaves the
  /// inbox when it is promoted (gains a derived-from backlink) or discarded.
  List<Note> inbox() => _inbox ??= UnmodifiableListView(_buildInbox());

  List<Note> _buildInbox() {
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
    _unlinkGone();
    _changed();
  }

  /// Inline links (`[text](note:id)`) to notes that no longer exist become
  /// plain text in every body, so deleting a note leaves no dead link.
  void _unlinkGone() {
    bool gone(String id) => !_byId.containsKey(id);
    for (final n in _notes) {
      n._body = unlinkNotes(n._body, gone);
    }
  }

  /// Links that deleting [ids] would remove: every link to or from them.
  int linksTouching(Iterable<String> ids) {
    final set = ids.toSet();
    return _links
        .where((l) => set.contains(l.fromId) || set.contains(l.toId))
        .length;
  }

  /// Deletes any notes, of any type (user decision, November 2026; the UI
  /// confirms first), with every link to or from them. A deleted source
  /// leaves the literature notes that cited it without that link.
  /// Unknown ids are ignored. One change event for the whole batch.
  void deleteNotes(Iterable<String> ids) {
    final set = ids.where(_byId.containsKey).toSet();
    if (set.isEmpty) return;
    _notes.removeWhere((n) => set.contains(n.id));
    set.forEach(_byId.remove);
    _links.removeWhere((l) => set.contains(l.fromId) || set.contains(l.toId));
    for (final o in _outlines) {
      o._parts.removeWhere((p) => set.contains(p.noteId));
    }
    _unlinkGone();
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
      body: unlinkNotes(body, (id) => !_byId.containsKey(id)),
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
  /// note other than the source that is not fleeting. Fleeting notes can be
  /// linked to, but do not count here: they are temporary, and a first
  /// permanent note linked only to one would lose that link on discard.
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
      body: unlinkNotes(body, (id) => !_byId.containsKey(id)),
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

  /// Whether the link from [fromId] to [toId] may be removed: it exists, is
  /// not one the app made (cites, derived from), and is not the last
  /// reasoned link of a permanent note (a permanent note keeps at least
  /// one connection, as at promotion).
  String? whyKeepLink(String fromId, String toId) {
    final own = _links
        .where((l) => l.fromId == fromId && !isInternalReason(l.reason))
        .toList();
    if (!own.any((l) => l.toId == toId)) {
      return _links.any((l) => l.fromId == fromId && l.toId == toId)
          ? 'This link is made by the app and stays'
          : 'No such link';
    }
    if (byId(fromId)?.type == NoteType.permanent && own.length == 1) {
      return 'A permanent note keeps at least one link; add another first';
    }
    return null;
  }

  /// Removes the reasoned link from [fromId] to [toId]. Throws
  /// [VaultRuleError] when [whyKeepLink] says it stays.
  void unlink(String fromId, String toId) {
    final why = whyKeepLink(fromId, toId);
    if (why != null) throw VaultRuleError(why);
    _links.removeWhere(
      (l) =>
          l.fromId == fromId && l.toId == toId && !isInternalReason(l.reason),
    );
    _changed();
  }

  /// True for the links the vault makes itself ([reasonCites],
  /// [reasonDerivedFrom]): their reason carries meaning, so it is fixed.
  static bool isInternalReason(String reason) =>
      reason == reasonCites || reason == reasonDerivedFrom;

  /// Rewrites the reason of the link from [fromId] to [toId]. The reason
  /// is still required, and the vault's own links (cites, derived from)
  /// cannot be changed or imitated: the inbox and literatureFor rely on
  /// them.
  void setLinkReason(String fromId, String toId, String reason) {
    final i = _links.indexWhere(
      (l) =>
          l.fromId == fromId && l.toId == toId && !isInternalReason(l.reason),
    );
    if (i < 0) {
      throw VaultRuleError(
        _links.any((l) => l.fromId == fromId && l.toId == toId)
            ? 'This link is made by the app and keeps its reason'
            : 'No such link',
      );
    }
    final clean = reason.trim();
    if (clean.isEmpty) throw VaultRuleError('Every link needs a reason');
    if (isInternalReason(clean.toLowerCase())) {
      throw VaultRuleError('"$clean" is reserved for links the app makes');
    }
    if (_links[i].reason == clean) return;
    _links[i] = Link(fromId, toId, clean);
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
    // A link to a note deleted while this one was open for editing.
    note._body = unlinkNotes(body, (id) => !_byId.containsKey(id));
    if (title != null) note._title = title.trim();
    note._updated = DateTime.now();
    _changed();
  }

  /// Corrects a reference note's bibliographic record (author, title,
  /// year, pages). The citation key stays unique: one source, one
  /// reference note. The note's title follows the source's title.
  void editCitation(String id, Citation citation) {
    final note = _require(id);
    if (note.type != NoteType.reference) {
      throw VaultRuleError('Only reference notes have bibliographic details');
    }
    if (citation.title.trim().isEmpty) {
      throw VaultRuleError("A reference needs the source's title");
    }
    if (citation.citationKey.trim().isEmpty) {
      throw VaultRuleError('A reference needs a citation key');
    }
    final same = findReference(citation.citationKey);
    if (same != null && same.id != id) {
      throw VaultRuleError(
        'Reference ${citation.citationKey} already exists; one source, one reference note',
      );
    }
    note._citation = citation;
    note._title = citation.title.trim();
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

  // Folders. Each one becomes a real directory in the Markdown export, so
  // names follow Windows' rules (the strictest of the target platforms).

  static final _badFolderChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final _reservedNames = RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?$',
    caseSensitive: false,
  );

  /// Cleans a folder path typed by the user ("  Calculus / Limits ") into
  /// "Calculus/Limits". Throws [VaultRuleError] if a part cannot be a
  /// folder name on disk. Returns null for an empty path (no folder).
  static String? normaliseFolder(String path) {
    final parts = path
        .split(RegExp(r'[/\\]'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    for (final p in parts) {
      if (p == '.' || p == '..') {
        throw VaultRuleError('"$p" cannot be a folder name');
      }
      if (_badFolderChars.hasMatch(p)) {
        throw VaultRuleError(
          'Folder names cannot contain < > : " / \\ | ? or *',
        );
      }
      if (p.endsWith('.')) {
        throw VaultRuleError('Folder names cannot end with a full stop');
      }
      if (_reservedNames.hasMatch(p)) {
        throw VaultRuleError('"$p" is reserved by Windows');
      }
      if (p.length > 60) {
        throw VaultRuleError('Folder names are limited to 60 characters');
      }
    }
    return parts.join('/');
  }

  /// All folders, sorted, parents before children.
  List<String> get folders =>
      _folders.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  /// Folders directly inside [parent] (top level when null).
  List<String> subfolders(String? parent) => [
    for (final f in folders)
      if (_parentOf(f) == parent) f,
  ];

  static String? _parentOf(String folder) {
    final i = folder.lastIndexOf('/');
    return i < 0 ? null : folder.substring(0, i);
  }

  /// Same folder ignoring case (as on Windows), or null.
  String? _existing(String folder) {
    final lower = folder.toLowerCase();
    for (final f in _folders) {
      if (f.toLowerCase() == lower) return f;
    }
    return null;
  }

  static bool _inside(String folder, String parent) =>
      folder == parent || folder.startsWith('$parent/');

  /// Creates [path] and any missing parents. Returns the folder as stored;
  /// an existing folder differing only in case is reused.
  String createFolder(String path) {
    final clean = normaliseFolder(path);
    if (clean == null) throw VaultRuleError('Folder name is empty');
    final result = _ensureFolder(clean);
    _changed();
    return result;
  }

  String _ensureFolder(String clean) {
    var built = '';
    for (final part in clean.split('/')) {
      final next = built.isEmpty ? part : '$built/$part';
      built = _existing(next) ?? next;
      _folders.add(built);
    }
    return built;
  }

  /// Puts a note in [folder] (created if needed), or in no folder if null.
  void moveToFolder(String noteId, String? folder) {
    final note = _require(noteId);
    final clean = folder == null ? null : normaliseFolder(folder);
    final target = clean == null ? null : _ensureFolder(clean);
    if (note._folder == target) return;
    note._folder = target;
    _changed();
  }

  /// Renames or moves a folder, with everything inside it.
  void renameFolder(String from, String to) {
    final source = _existing(from) ?? (throw VaultRuleError('No folder $from'));
    final clean = normaliseFolder(to);
    if (clean == null) throw VaultRuleError('Folder name is empty');
    if (clean == source) return;
    if (_inside(clean, source)) {
      throw VaultRuleError('A folder cannot move inside itself');
    }
    final clash = _existing(clean);
    if (clash != null && clash.toLowerCase() != source.toLowerCase()) {
      throw VaultRuleError('A folder called $clean already exists');
    }
    final affected = _folders.where((f) => _inside(f, source)).toList();
    _folders.removeAll(affected);
    // Existing parents keep their spelling.
    final target = _ensureFolder(clean);
    String moved(String f) => target + f.substring(source.length);
    for (final f in affected) {
      _folders.add(moved(f));
    }
    for (final n in _notes) {
      final f = n._folder;
      if (f != null && _inside(f, source)) n._folder = moved(f);
    }
    _changed();
  }

  /// Deletes a folder and its subfolders. Notes inside move up to the
  /// folder's parent (or to no folder); no note is ever deleted.
  void deleteFolder(String path) {
    final source = _existing(path) ?? (throw VaultRuleError('No folder $path'));
    final parent = _parentOf(source);
    _folders.removeWhere((f) => _inside(f, source));
    for (final n in _notes) {
      final f = n._folder;
      if (f != null && _inside(f, source)) n._folder = parent;
    }
    _changed();
  }

  /// Notes in [folder] (no folder when null); with [recursive], also those
  /// in its subfolders.
  List<Note> notesIn(String? folder, {bool recursive = false}) => [
    for (final n in _notes)
      if (n._folder == folder ||
          (recursive &&
              folder != null &&
              n._folder != null &&
              _inside(n._folder!, folder)))
        n,
  ];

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

  /// Lower case with accents removed, so "Hôpital" matches "hopital".
  static String foldForSearch(String s) {
    final lower = s.toLowerCase();
    // Most text has nothing to fold: plain ASCII comes back as it is.
    var plain = true;
    for (final u in lower.codeUnits) {
      if (u > 0x7F) {
        plain = false;
        break;
      }
    }
    if (plain) return lower;
    final out = StringBuffer();
    for (final ch in lower.runes) {
      out.write(_accentFold[ch] ?? String.fromCharCode(ch));
    }
    return out.toString();
  }

  static final Map<int, String> _accentFold = {
    for (final (from, to) in const [
      ('àáâãäåā', 'a'),
      ('çćč', 'c'),
      ('èéêëēė', 'e'),
      ('ìíîïī', 'i'),
      ('ñń', 'n'),
      ('òóôõöøō', 'o'),
      ('ùúûüū', 'u'),
      ('ýÿ', 'y'),
      ('śš', 's'),
      ('źżž', 'z'),
      ('ß', 'ss'),
      ('æ', 'ae'),
      ('œ', 'oe'),
    ])
      for (final r in from.runes) r: to,
  };

  /// Every word of [query] must appear somewhere in the note, in any order
  /// and as part of a longer word ("deriv" finds "derivative"). Case and
  /// accents are ignored. Searches title, keywords, a source's citation
  /// (author, title, key, locator) and body. A word starting with `#` must
  /// be part of one of the note's keywords. Best matches first: words in
  /// the title count most, then keywords and citation, then body; a match
  /// at the start of a word beats one in the middle.
  List<Note> search(String query) {
    final words = foldForSearch(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && w != '#')
        .toList();
    if (words.isEmpty) return [];

    // One pattern per word, not one per field of every note.
    final starts = {
      for (final w in words)
        if (!w.startsWith('#')) w: RegExp(r'(^|[^a-z0-9])' + RegExp.escape(w)),
    };
    final scored = <(Note, int)>[];
    for (final n in _notes) {
      final f = _searchText(n);
      final title = f.title;
      final keywords = f.keywords;
      final keywordText = f.keywordText;
      final cite = f.cite;
      final body = f.body;
      var score = 0;
      var all = true;
      for (final w in words) {
        if (w.startsWith('#')) {
          final k = w.substring(1);
          final hit = keywords.where((kw) => kw.contains(k));
          if (hit.isEmpty) {
            all = false;
            break;
          }
          score += hit.any((kw) => kw.startsWith(k)) ? 6 : 4;
          continue;
        }
        final re = starts[w]!;
        final s =
            _fieldScore(title, w, re, 10) +
            _fieldScore(keywordText, w, re, 6) +
            _fieldScore(cite, w, re, 5) +
            _fieldScore(body, w, re, 2);
        if (s == 0) {
          all = false;
          break;
        }
        score += s;
      }
      if (all) scored.add((n, score));
    }
    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : b.$1.created.compareTo(a.$1.created);
    });
    return [for (final (n, _) in scored) n];
  }

  /// Notes with a keyword containing [partial] (`exam` finds "exam:
  /// limits"), case and accents ignored. Exact keyword matches first, then
  /// keywords starting with it, then the rest.
  List<Note> searchKeyword(String partial) {
    final k = foldForSearch(partial.trim());
    if (k.isEmpty) return [];
    int rank(Note n) {
      var best = 0;
      for (final kw in n._keywords.map(foldForSearch)) {
        final r = kw == k
            ? 3
            : kw.startsWith(k)
            ? 2
            : kw.contains(k)
            ? 1
            : 0;
        if (r > best) best = r;
      }
      return best;
    }

    final hits = [
      for (final n in _notes)
        if (rank(n) > 0) (n, rank(n)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (n, _) in hits) n];
  }

  /// [weight] if [word] is in [field], plus half again if it starts a word
  /// there; 0 if absent.
  static int _fieldScore(String field, String word, RegExp start, int weight) {
    final at = field.indexOf(word);
    if (at < 0) return 0;
    return start.hasMatch(field) ? weight + weight ~/ 2 : weight;
  }

  /// Each note's text folded for search (lower case, accents off), kept
  /// between searches and refreshed when the note's text changes: folding
  /// 5,000 notes on every keystroke was most of a search.
  final Map<String, _SearchText> _folded = {};

  _SearchText _searchText(Note n) {
    final keywordsRaw = n._keywords.join('\n');
    final cached = _folded[n.id];
    if (cached != null &&
        identical(cached.rawTitle, n.title) &&
        identical(cached.rawBody, n.body) &&
        identical(cached.rawCitation, n.citation) &&
        cached.rawKeywords == keywordsRaw) {
      return cached;
    }
    // Drop entries of deleted notes now and then.
    if (_folded.length > _notes.length * 2 + 64) {
      _folded.removeWhere((id, _) => !_byId.containsKey(id));
    }
    final c = n.citation;
    final keywords = n._keywords.map(foldForSearch).toList();
    return _folded[n.id] = _SearchText(
      rawTitle: n.title,
      rawBody: n.body,
      rawCitation: c,
      rawKeywords: keywordsRaw,
      title: foldForSearch(n.title),
      body: foldForSearch(n.body),
      keywords: keywords,
      keywordText: keywords.join(' '),
      cite: c == null
          ? ''
          : foldForSearch(
              '${c.author} ${c.title} ${c.citationKey} ${c.locator ?? ''}',
            ),
    );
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

  // Outlines (drafts). Only permanent notes go in: writing is reassembled
  // from finished ideas, not from inbox scraps or summaries of one source.

  List<Outline> get outlines => UnmodifiableListView(_outlines);

  Outline? outlineById(String id) =>
      _outlines.where((o) => o.id == id).firstOrNull;

  Outline _requireOutline(String id) =>
      outlineById(id) ?? (throw VaultRuleError('No draft with id $id'));

  Note _requirePermanent(String id) {
    final n = _require(id);
    if (n.type != NoteType.permanent) {
      throw VaultRuleError(
        'Only permanent notes go into a draft; promote this note first',
      );
    }
    return n;
  }

  /// A new outline starting from [startId], titled after it unless [title]
  /// is given.
  Outline newOutline(String startId, {String? title}) {
    final start = _requirePermanent(startId);
    final name = (title ?? '').trim();
    final o = Outline._(
      _newId(),
      name.isEmpty ? start.title : name,
      DateTime.now(),
    ).._parts.add(OutlinePart._(start.id));
    _outlines.add(o);
    _changed();
    return o;
  }

  void renameOutline(String id, String title) {
    final t = title.trim();
    if (t.isEmpty) throw VaultRuleError('A draft needs a title');
    final o = _requireOutline(id);
    if (o._title == t) return;
    o._title = t;
    _changed();
  }

  /// Adds [noteId] at [at] (default: the end). A note goes in once.
  void addToOutline(String id, String noteId, {int? at}) {
    final o = _requireOutline(id);
    _requirePermanent(noteId);
    if (o._parts.any((p) => p.noteId == noteId)) {
      throw VaultRuleError('That note is already in this draft');
    }
    final i = (at ?? o._parts.length).clamp(0, o._parts.length);
    o._parts.insert(i, OutlinePart._(noteId));
    _changed();
  }

  void removeFromOutline(String id, int index) {
    final o = _requireOutline(id);
    if (index < 0 || index >= o._parts.length) return;
    o._parts.removeAt(index);
    _changed();
  }

  /// Moves the part at [from] so it ends up at [to] (both in the list as it
  /// is before the move).
  void moveInOutline(String id, int from, int to) {
    final o = _requireOutline(id);
    if (from < 0 || from >= o._parts.length) return;
    final part = o._parts.removeAt(from);
    o._parts.insert(to.clamp(0, o._parts.length), part);
    _changed();
  }

  void setBridge(String id, int index, String bridge) {
    final o = _requireOutline(id);
    if (index < 0 || index >= o._parts.length) return;
    final b = bridge.trim();
    if (o._parts[index]._bridge == b) return;
    o._parts[index]._bridge = b;
    _changed();
  }

  void deleteOutline(String id) {
    final before = _outlines.length;
    _outlines.removeWhere((o) => o.id == id);
    if (_outlines.length != before) _changed();
  }

  void dispose() => _changes.close();

  // Serialisation. Plain JSON maps; encoding and file I/O live in
  // platform/store.dart so this file stays free of dart:io.
  //
  // Format (documented, open on purpose):
  // {
  //   "format": "zettel-vault", "version": 1,
  //   "notes": [{ "id", "type", "title", "body", "created", "updated"?,
  //               "keywords": [...], "citation"?: {...}, "pdf"?,
  //               "color"?, "folder"? }],
  //   "links": [{ "from", "to", "reason" }],
  //   "keywordColors"?: { "keyword": "#rrggbb" },
  //   "folders"?: ["Calculus", "Calculus/Limits"],
  //   "outlines"?: [{ "id", "title", "created",
  //                   "parts": [{ "note", "bridge"? }] }]
  // }
  // Outlines (drafts) are optional; a part whose note is gone is dropped.
  // Folders are "/"-separated paths. Like colours they are optional; a
  // folder name that is not valid on disk is dropped on load.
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
          if (n._folder != null) 'folder': n._folder,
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
    if (_folders.isNotEmpty) 'folders': folders,
    if (_outlines.isNotEmpty)
      'outlines': [
        for (final o in _outlines)
          {
            'id': o.id,
            'title': o._title,
            'created': o.created.toIso8601String(),
            'parts': [
              for (final p in o._parts)
                {
                  'note': p.noteId,
                  if (p._bridge.isNotEmpty) 'bridge': p._bridge,
                },
            ],
          },
      ],
  };

  static String? _tryFolder(Object? raw) {
    if (raw is! String) return null;
    try {
      return normaliseFolder(raw);
    } on VaultRuleError {
      return null;
    }
  }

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
      throw VaultFormatError('Not a Marksource slipbox file');
    }
    final version = json['version'];
    if (version is! int || version > formatVersion) {
      throw VaultFormatError(
        'Slipbox file version $version is newer than this app understands',
      );
    }

    final v = Vault();
    final ids = <String>{};
    for (final (i, raw) in field<List>(json, 'notes', 'slipbox').indexed) {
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
      final folder = _tryFolder(raw['folder']);
      if (folder != null) note._folder = v._ensureFolder(folder);
      v._addNote(note);

      // Keep new ids increasing past every loaded one.
      final micros = int.tryParse(id);
      if (micros != null && micros > v._lastIdMicros) v._lastIdMicros = micros;
    }

    for (final (i, raw) in field<List>(json, 'links', 'slipbox').indexed) {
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

    final fs = json['folders'];
    if (fs is List) {
      for (final f in fs.map(_tryFolder).nonNulls) {
        v._ensureFolder(f);
      }
    }
    final os = json['outlines'];
    if (os is List) {
      for (final (i, raw) in os.indexed) {
        if (raw is! Map<String, Object?>) {
          throw VaultFormatError('draft $i: not an object');
        }
        final where = 'draft $i';
        final id = field<String>(raw, 'id', where);
        final created = DateTime.tryParse(field<String>(raw, 'created', where));
        if (created == null) throw VaultFormatError('$where: bad created date');
        final o = Outline._(id, field<String>(raw, 'title', where), created);
        for (final p in field<List>(raw, 'parts', where)) {
          if (p is! Map<String, Object?>) {
            throw VaultFormatError('$where: part not an object');
          }
          final note = p['note'];
          if (note is! String || !ids.contains(note)) continue;
          final bridge = p['bridge'];
          o._parts.add(OutlinePart._(note, bridge is String ? bridge : ''));
        }
        v._outlines.add(o);
        final micros = int.tryParse(id);
        if (micros != null && micros > v._lastIdMicros) {
          v._lastIdMicros = micros;
        }
      }
    }
    // Dead inline links left by deletions before they were cleaned up.
    v._unlinkGone();
    return v;
  }
}

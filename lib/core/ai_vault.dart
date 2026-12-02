// The AI vault: knowledge kept for an AI assistant (Claude) rather than for
// thinking with. Separate from the Zettelkasten vault and free of its method
// rules: entries are short cards that can be edited and deleted at will.
//
// Built for low token use: every entry carries a one-line "when to use"
// hook that becomes its line in AI/INDEX.md, the only file the assistant
// reads first; images, PDFs and videos are attached with a required text
// summary, read before (and usually instead of) the original.
//
// Pure Dart, like vault.dart. Export to disk: core/ai_export.dart.

import 'dart:async';
import 'dart:collection';

import 'package:marksource/core/vault.dart' show Vault, VaultRuleError;

/// What kind of knowledge an entry is. Mirrors how an assistant sorts what
/// it should remember.
enum AiKind {
  knowledge('Knowledge', 'Facts and explanations about a topic'),
  rule('Rule', 'How the assistant should work, with why and how to apply'),
  aboutMe('About me', 'Who you are, your setup and preferences'),
  project('Project', 'Ongoing work, goals and decisions, with dates'),
  reference('Reference', 'Where to find something: links, files, tools');

  const AiKind(this.label, this.help);
  final String label;
  final String help;

  /// Stable name used in files ("about-me").
  String get slug => this == AiKind.aboutMe ? 'about-me' : name;

  static AiKind fromSlug(String? s) => AiKind.values.firstWhere(
    (k) => k.slug == s?.trim().toLowerCase() || k.name == s?.trim(),
    orElse: () => AiKind.knowledge,
  );
}

enum AttachmentType {
  image('Image'),
  pdf('PDF'),
  video('Video');

  const AttachmentType(this.label);
  final String label;

  static AttachmentType? fromPath(String path) {
    final ext = path.toLowerCase().split('.').last;
    if (const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'].contains(ext)) {
      return AttachmentType.image;
    }
    if (ext == 'pdf') return AttachmentType.pdf;
    if (const ['mp4', 'mov', 'mkv', 'webm', 'avi', 'm4v'].contains(ext)) {
      return AttachmentType.video;
    }
    return null;
  }
}

/// A file attached to an entry, with the text the assistant reads first.
class AiAttachment {
  const AiAttachment({
    required this.path,
    required this.type,
    required this.summary,
    this.pages = '',
  });

  /// Vault-relative (`files/x.pdf`) or absolute.
  final String path;
  final AttachmentType type;

  /// What the file shows or says, in text. Required: it is what keeps the
  /// assistant from loading the original. For video it is the only thing
  /// the assistant gets (it cannot watch video).
  final String summary;

  /// PDFs: the pages worth opening ("4-9, 12"), so a long PDF is not read
  /// whole.
  final String pages;

  AiAttachment copyWith({String? summary, String? pages}) => AiAttachment(
    path: path,
    type: type,
    summary: summary ?? this.summary,
    pages: pages ?? this.pages,
  );

  Map<String, Object?> toJson() => {
    'path': path,
    'type': type.name,
    'summary': summary,
    if (pages.isNotEmpty) 'pages': pages,
  };

  static AiAttachment? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final path = raw['path'];
    final type = AttachmentType.values
        .where((t) => t.name == raw['type'])
        .firstOrNull;
    if (path is! String || type == null) return null;
    return AiAttachment(
      path: path,
      type: type,
      summary: raw['summary'] is String ? raw['summary'] as String : '',
      pages: raw['pages'] is String ? raw['pages'] as String : '',
    );
  }
}

/// A link from one entry to another ("see also"), with an optional reason.
/// Stored on the entry it starts from; the other end shows it as a backlink.
class AiLink {
  const AiLink(this.to, [this.reason = '']);

  final String to;
  final String reason;

  Map<String, Object?> toJson() => {
    'to': to,
    if (reason.isNotEmpty) 'reason': reason,
  };

  static AiLink? fromJson(Object? raw) {
    if (raw is! Map<String, Object?> || raw['to'] is! String) return null;
    return AiLink(
      raw['to'] as String,
      raw['reason'] is String ? raw['reason'] as String : '',
    );
  }
}

const _keep = Object();

class AiEntry {
  AiEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.hook,
    this.body = '',
    List<String> tags = const [],
    List<AiAttachment> attachments = const [],
    required this.created,
    DateTime? updated,
    DateTime? checked,
    this.fromAssistant = false,
    this.folder,
    List<AiLink> links = const [],
  }) : tags = List.unmodifiable(tags),
       attachments = List.unmodifiable(attachments),
       links = List.unmodifiable(links),
       updated = updated ?? created,
       checked = checked ?? created;

  final String id;
  final AiKind kind;
  final String title;

  /// When the assistant should open this entry: one line, the index row.
  final String hook;

  /// Short Markdown. Long bodies cost tokens every time the entry is read.
  final String body;
  final List<String> tags;
  final List<AiAttachment> attachments;
  final DateTime created;
  final DateTime updated;

  /// Last time someone confirmed it is still true.
  final DateTime checked;

  /// Accepted from a suggestion the assistant wrote to the inbox.
  final bool fromAssistant;

  /// Folder path ("Zettel app/Code"), null for none. Groups the index and
  /// the files in AI/entries/ by topic.
  final String? folder;

  /// Links to related entries.
  final List<AiLink> links;

  /// Stale after this long without a check: the index tells the assistant
  /// to verify before relying on it.
  static const staleAfter = Duration(days: 90);

  bool isStale(DateTime now) => now.difference(checked) > staleAfter;

  int get bodyWords =>
      body.trim().isEmpty ? 0 : body.trim().split(RegExp(r'\s+')).length;

  /// Above this the entry is flagged as long (it is read whole).
  static const wordBudget = 300;

  AiEntry copyWith({
    AiKind? kind,
    String? title,
    String? hook,
    String? body,
    List<String>? tags,
    List<AiAttachment>? attachments,
    DateTime? updated,
    DateTime? checked,
    Object? folder = _keep,
    List<AiLink>? links,
  }) => AiEntry(
    id: id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    hook: hook ?? this.hook,
    body: body ?? this.body,
    tags: tags ?? this.tags,
    attachments: attachments ?? this.attachments,
    created: created,
    updated: updated ?? this.updated,
    checked: checked ?? this.checked,
    fromAssistant: fromAssistant,
    folder: identical(folder, _keep) ? this.folder : folder as String?,
    links: links ?? this.links,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.slug,
    'title': title,
    'hook': hook,
    'body': body,
    'tags': tags,
    'attachments': [for (final a in attachments) a.toJson()],
    'created': created.toIso8601String(),
    'updated': updated.toIso8601String(),
    'checked': checked.toIso8601String(),
    if (fromAssistant) 'fromAssistant': true,
    if (folder != null) 'folder': folder,
    if (links.isNotEmpty) 'links': [for (final l in links) l.toJson()],
  };

  static AiEntry? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'];
    final title = raw['title'];
    final created = DateTime.tryParse('${raw['created']}');
    if (id is! String || title is! String || created == null) return null;
    DateTime? date(String k) => DateTime.tryParse('${raw[k]}');
    return AiEntry(
      id: id,
      kind: AiKind.fromSlug(raw['kind'] as String?),
      title: title,
      hook: raw['hook'] is String ? raw['hook'] as String : '',
      body: raw['body'] is String ? raw['body'] as String : '',
      tags: [...?(raw['tags'] as List?)?.whereType<String>()],
      attachments: [
        ...?(raw['attachments'] as List?)?.map(AiAttachment.fromJson).nonNulls,
      ],
      created: created,
      updated: date('updated'),
      checked: date('checked'),
      fromAssistant: raw['fromAssistant'] == true,
      folder: _folderOrNull(raw['folder']),
      links: [...?(raw['links'] as List?)?.map(AiLink.fromJson).nonNulls],
    );
  }

  static String? _folderOrNull(Object? raw) {
    if (raw is! String) return null;
    try {
      return Vault.normaliseFolder(raw);
    } on VaultRuleError {
      return null;
    }
  }
}

/// Thrown when an entry would be unusable for the assistant.
class AiVaultError implements Exception {
  AiVaultError(this.message);
  final String message;

  @override
  String toString() => 'AiVaultError: $message';
}

/// The AI vault's entries and their rules. Emits on [changes] after every
/// successful change, like [Vault].
class AiVault {
  static const formatName = 'zettel-ai-vault';
  static const formatVersion = 1;

  /// The index line must stay one short line.
  static const hookMax = 140;

  final List<AiEntry> _entries = [];
  final Map<String, int> _tagColors = {};

  /// Every folder, parents included, so empty folders exist too.
  final Set<String> _folders = {};
  final _changes = StreamController<void>.broadcast();
  int _lastId = 0;

  List<AiEntry> get entries => UnmodifiableListView(_entries);

  // Folders: same rules and names as the note vault's folders.

  List<String> get folders =>
      _folders.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  String? _existingFolder(String folder) {
    final lower = folder.toLowerCase();
    for (final f in _folders) {
      if (f.toLowerCase() == lower) return f;
    }
    return null;
  }

  String _ensureFolder(String clean) {
    var built = '';
    for (final part in clean.split('/')) {
      final next = built.isEmpty ? part : '$built/$part';
      built = _existingFolder(next) ?? next;
      _folders.add(built);
    }
    return built;
  }

  static bool _inside(String folder, String parent) =>
      folder == parent || folder.startsWith('$parent/');

  /// Creates [path] and missing parents. Throws [AiVaultError] for a name
  /// that cannot be a folder on disk.
  String createFolder(String path) {
    final clean = _cleanFolder(path);
    if (clean == null) throw AiVaultError('Folder name is empty');
    final f = _ensureFolder(clean);
    _changes.add(null);
    return f;
  }

  static String? _cleanFolder(String path) {
    try {
      return Vault.normaliseFolder(path);
    } on VaultRuleError catch (e) {
      throw AiVaultError(e.message);
    }
  }

  /// Puts an entry in [folder] (created if needed), or in none if null.
  void moveToFolder(String id, String? folder) {
    final i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final clean = folder == null ? null : _cleanFolder(folder);
    final target = clean == null ? null : _ensureFolder(clean);
    if (_entries[i].folder == target) return;
    _entries[i] = _entries[i].copyWith(folder: target);
    _changes.add(null);
  }

  /// Renames or moves a folder with its subfolders and entries.
  void renameFolder(String from, String to) {
    final source =
        _existingFolder(from) ?? (throw AiVaultError('No folder $from'));
    final clean = _cleanFolder(to);
    if (clean == null) throw AiVaultError('Folder name is empty');
    if (clean == source) return;
    if (_inside(clean, source)) {
      throw AiVaultError('A folder cannot move inside itself');
    }
    final clash = _existingFolder(clean);
    if (clash != null && clash.toLowerCase() != source.toLowerCase()) {
      throw AiVaultError('A folder called $clean already exists');
    }
    final affected = _folders.where((f) => _inside(f, source)).toList();
    _folders.removeAll(affected);
    final target = _ensureFolder(clean);
    String moved(String f) => target + f.substring(source.length);
    for (final f in affected) {
      _folders.add(moved(f));
    }
    for (var i = 0; i < _entries.length; i++) {
      final f = _entries[i].folder;
      if (f != null && _inside(f, source)) {
        _entries[i] = _entries[i].copyWith(folder: moved(f));
      }
    }
    _changes.add(null);
  }

  /// Deletes a folder and its subfolders; entries move up a level.
  void deleteFolder(String path) {
    final source =
        _existingFolder(path) ?? (throw AiVaultError('No folder $path'));
    final i = source.lastIndexOf('/');
    final parent = i < 0 ? null : source.substring(0, i);
    _folders.removeWhere((f) => _inside(f, source));
    for (var k = 0; k < _entries.length; k++) {
      final f = _entries[k].folder;
      if (f != null && _inside(f, source)) {
        _entries[k] = _entries[k].copyWith(folder: parent);
      }
    }
    _changes.add(null);
  }

  /// Entries in [folder] or any folder inside it.
  int countIn(String folder) => _entries
      .where((e) => e.folder != null && _inside(e.folder!, folder))
      .length;

  // Links: "see also" between entries. Backlinks are computed, never stored.

  /// Links [fromId] to [toId] (replacing the reason if already linked).
  void link(String fromId, String toId, [String reason = '']) {
    if (fromId == toId) throw AiVaultError('An entry cannot link to itself');
    final i = _entries.indexWhere((e) => e.id == fromId);
    if (i < 0 || byId(toId) == null) throw AiVaultError('No such entry');
    final links = [
      for (final l in _entries[i].links)
        if (l.to != toId) l,
      AiLink(toId, reason.trim().replaceAll('\n', ' ')),
    ];
    _entries[i] = _entries[i].copyWith(links: links);
    _changes.add(null);
  }

  void unlink(String fromId, String toId) {
    final i = _entries.indexWhere((e) => e.id == fromId);
    if (i < 0) return;
    final links = _entries[i].links.where((l) => l.to != toId).toList();
    if (links.length == _entries[i].links.length) return;
    _entries[i] = _entries[i].copyWith(links: links);
    _changes.add(null);
  }

  /// Entries linking to [id], with the link's reason.
  List<(AiEntry, String)> backlinks(String id) => [
    for (final e in _entries)
      for (final l in e.links)
        if (l.to == id) (e, l.reason),
  ];

  // Tags: like keywords in the note vault, with optional colours.

  /// Every tag with how many entries carry it, sorted by name.
  Map<String, int> get tagCounts {
    final counts = <String, int>{};
    for (final e in _entries) {
      for (final t in e.tags) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    return Map.fromEntries(
      counts.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  int? tagColor(String tag) => _tagColors[tag.trim().toLowerCase()];

  /// Sets or clears (null) a tag's colour, as 0xRRGGBB.
  void setTagColor(String tag, int? rgb) {
    final t = tag.trim().toLowerCase();
    if (t.isEmpty) return;
    if (rgb != null && (rgb < 0 || rgb > 0xFFFFFF)) {
      throw AiVaultError('Colour must be 0xRRGGBB');
    }
    if (_tagColors[t] == rgb) return;
    if (rgb == null) {
      _tagColors.remove(t);
    } else {
      _tagColors[t] = rgb;
    }
    _changes.add(null);
  }

  /// First coloured tag of [e], or null.
  int? colorOf(AiEntry e) {
    for (final t in e.tags) {
      final c = _tagColors[t];
      if (c != null) return c;
    }
    return null;
  }

  /// Advice when a "when to use" line will not help an assistant decide
  /// (a bare name like "zettelkasten_app_flutter"), else null.
  static String? hookAdvice(String hook) {
    final h = hook.trim();
    if (h.isEmpty) return null;
    final words = h.split(RegExp(r'[\s_]+')).where((w) => w.isNotEmpty);
    if (!h.contains(' ') || words.length < 3) {
      return 'Write it as a situation, e.g. "Working on the Marksource Flutter '
          'app", so Claude knows when to open it.';
    }
    return null;
  }

  Stream<void> get changes => _changes.stream;

  AiEntry? byId(String id) {
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  String _newId() {
    var micros = DateTime.now().microsecondsSinceEpoch;
    if (micros <= _lastId) micros = _lastId + 1;
    _lastId = micros;
    return 'ai$micros';
  }

  static List<String> cleanTags(Iterable<String> tags) => {
    for (final t in tags)
      if (t.trim().isNotEmpty) t.trim().toLowerCase(),
  }.toList();

  /// Checks what makes an entry usable: a title, a one-line hook, and a
  /// summary for every attachment.
  static void validate({
    required String title,
    required String hook,
    required List<AiAttachment> attachments,
  }) {
    if (title.trim().isEmpty) throw AiVaultError('Give the entry a title.');
    if (hook.trim().isEmpty) {
      throw AiVaultError(
        'Say when to use it: this line is all the assistant sees in the index.',
      );
    }
    if (hook.contains('\n')) {
      throw AiVaultError('"When to use" must be one line.');
    }
    if (hook.trim().length > hookMax) {
      throw AiVaultError(
        '"When to use" is ${hook.trim().length} characters; keep it under '
        '$hookMax so the index stays small.',
      );
    }
    for (final a in attachments) {
      if (a.summary.trim().isEmpty) {
        throw AiVaultError(
          'Every attachment needs a summary: the assistant reads it instead '
          'of the ${a.type.label.toLowerCase()} itself.',
        );
      }
    }
  }

  AiEntry add({
    required AiKind kind,
    required String title,
    required String hook,
    String body = '',
    Iterable<String> tags = const [],
    List<AiAttachment> attachments = const [],
    bool fromAssistant = false,
    String? folder,
  }) {
    validate(title: title, hook: hook, attachments: attachments);
    final clean = folder == null ? null : _cleanFolder(folder);
    final now = DateTime.now();
    final e = AiEntry(
      id: _newId(),
      kind: kind,
      title: title.trim(),
      hook: hook.trim(),
      body: normaliseLines(body).trim(),
      tags: cleanTags(tags),
      attachments: attachments,
      created: now,
      fromAssistant: fromAssistant,
      folder: clean == null ? null : _ensureFolder(clean),
    );
    _entries.add(e);
    _changes.add(null);
    return e;
  }

  /// Saving an edit counts as a check: you just looked at it.
  AiEntry update(
    String id, {
    required AiKind kind,
    required String title,
    required String hook,
    required String body,
    required Iterable<String> tags,
    required List<AiAttachment> attachments,
  }) {
    final i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) throw AiVaultError('No entry $id');
    validate(title: title, hook: hook, attachments: attachments);
    final now = DateTime.now();
    final e = _entries[i].copyWith(
      kind: kind,
      title: title.trim(),
      hook: hook.trim(),
      body: normaliseLines(body).trim(),
      tags: cleanTags(tags),
      attachments: attachments,
      updated: now,
      checked: now,
    );
    _entries[i] = e;
    _changes.add(null);
    return e;
  }

  /// Confirms an entry is still true without changing it.
  void markChecked(String id) {
    final i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _entries[i] = _entries[i].copyWith(checked: DateTime.now());
    _changes.add(null);
  }

  /// Windows ("\r\n") and old Mac ("\r") line endings to "\n".
  static String normaliseLines(String s) =>
      s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  /// Sections of [body] at level-two headings ("## Name"), outside code
  /// fences: (heading, text). Text before the first heading is the intro.
  static ({String intro, List<(String, String)> sections}) sectionsOf(
    String body,
  ) {
    final intro = StringBuffer();
    final sections = <(String, StringBuffer)>[];
    var fence = false;
    // Text pasted on Windows ends lines with "\r\n"; a stray "\r" stops
    // the heading pattern matching, so normalise first.
    for (final line in normaliseLines(body).split('\n')) {
      if (line.trimLeft().startsWith('```')) fence = !fence;
      final h = fence ? null : RegExp(r'^##\s+(.+)$').firstMatch(line);
      if (h != null) {
        sections.add((h[1]!.trim(), StringBuffer()));
      } else if (sections.isEmpty) {
        // A leading "# Title" repeats the entry title: drop it.
        if (!RegExp(r'^#\s').hasMatch(line)) intro.writeln(line);
      } else {
        sections.last.$2.writeln(line);
      }
    }
    return (
      intro: intro.toString().trim(),
      sections: [for (final (t, b) in sections) (t, b.toString().trim())],
    );
  }

  /// Splits a long entry into one entry per "## " section, so the assistant
  /// opens only the part it needs. Each new entry keeps the kind and tags;
  /// its hook is the section's first sentence. The original keeps its
  /// intro plus the list of the new titles. Returns the new entries.
  List<AiEntry> splitByHeadings(String id) {
    final i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) throw AiVaultError('No entry $id');
    final parent = _entries[i];
    final parts = sectionsOf(parent.body);
    if (parts.sections.length < 2) {
      throw AiVaultError(
        'Splitting needs at least two "## " headings in the body.',
      );
    }
    final created = <AiEntry>[];
    final now = DateTime.now();
    for (final (title, text) in parts.sections) {
      final plain = text
          .replaceAll(RegExp(r'[#*_`>\[\]]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      var hook = plain.split(RegExp(r'(?<=[.!?])\s')).first.trim();
      if (hook.isEmpty) hook = '$title, from ${parent.title}';
      if (hook.length > hookMax) hook = '${hook.substring(0, hookMax - 3)}...';
      final e = AiEntry(
        id: _newId(),
        kind: parent.kind,
        title: title,
        hook: hook,
        body: text,
        tags: parent.tags,
        created: now,
        folder: parent.folder,
        links: [AiLink(parent.id, 'part of')],
      );
      _entries.add(e);
      created.add(e);
    }
    final list = [for (final e in created) '- ${e.title}'].join('\n');
    _entries[i] = parent.copyWith(
      body: [
        if (parts.intro.isNotEmpty) parts.intro,
        'Split into separate entries:\n$list',
      ].join('\n\n'),
      updated: now,
      checked: now,
    );
    _changes.add(null);
    return created;
  }

  void delete(String id) {
    final before = _entries.length;
    _entries.removeWhere((e) => e.id == id);
    for (var i = 0; i < _entries.length; i++) {
      if (_entries[i].links.any((l) => l.to == id)) {
        _entries[i] = _entries[i].copyWith(
          links: _entries[i].links.where((l) => l.to != id).toList(),
        );
      }
    }
    if (_entries.length != before) _changes.add(null);
  }

  /// Every word must appear in title, hook, tags or body (any order, part
  /// of a word is enough, case ignored). Hook and title hits first.
  List<AiEntry> search(String query) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return entries.toList();
    final scored = <(AiEntry, int)>[];
    for (final e in _entries) {
      // "#vfx" must be part of a tag, like keyword search in the notes.
      final tagWords = words.where((w) => w.startsWith('#') && w.length > 1);
      if (!tagWords.every(
        (w) => e.tags.any((t) => t.contains(w.substring(1))),
      )) {
        continue;
      }
      final head = '${e.title} ${e.hook} ${e.tags.join(' ')}'.toLowerCase();
      final rest = [
        e.body,
        for (final a in e.attachments) a.summary,
      ].join(' ').toLowerCase();
      var score = 0;
      var all = true;
      for (final w in words) {
        if (w.startsWith('#')) {
          score += 3;
          continue;
        }
        if (head.contains(w)) {
          score += 3;
        } else if (rest.contains(w)) {
          score += 1;
        } else {
          all = false;
          break;
        }
      }
      if (all) scored.add((e, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (e, _) in scored) e];
  }

  void dispose() => _changes.close();

  Map<String, Object?> toJson() => {
    'format': formatName,
    'version': formatVersion,
    'entries': [for (final e in _entries) e.toJson()],
    if (_folders.isNotEmpty) 'folders': folders,
    if (_tagColors.isNotEmpty)
      'tagColors': {
        for (final MapEntry(:key, :value) in _tagColors.entries)
          key: '#${value.toRadixString(16).padLeft(6, '0')}',
      },
  };

  /// Lenient: unreadable entries are skipped rather than losing the rest.
  /// Returns an empty vault for anything that is not an AI vault file.
  static AiVault fromJson(Object? json) {
    final v = AiVault();
    if (json is! Map<String, Object?> || json['format'] != formatName) {
      return v;
    }
    for (final e in [
      ...?(json['entries'] as List?)?.map(AiEntry.fromJson).nonNulls,
    ]) {
      v._entries.add(e);
      final micros = int.tryParse(e.id.replaceFirst('ai', ''));
      if (micros != null && micros > v._lastId) v._lastId = micros;
    }
    for (final e in v._entries) {
      if (e.folder != null) v._ensureFolder(e.folder!);
    }
    for (final f in [...?(json['folders'] as List?)?.whereType<String>()]) {
      final clean = AiEntry._folderOrNull(f);
      if (clean != null) v._ensureFolder(clean);
    }
    final colors = json['tagColors'];
    if (colors is Map<String, Object?>) {
      for (final MapEntry(:key, :value) in colors.entries) {
        if (value is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
          v._tagColors[key.trim().toLowerCase()] = int.parse(
            value.substring(1),
            radix: 16,
          );
        }
      }
    }
    return v;
  }
}

/// A suggestion the assistant wrote to `AI/inbox/` as a Markdown file with
/// a small front-matter header. Waits for the owner to accept or discard.
class AiProposal {
  const AiProposal({
    this.folder,
    this.related = const [],
    required this.fileName,
    required this.kind,
    required this.title,
    required this.hook,
    required this.body,
    required this.tags,
  });

  final String fileName;
  final AiKind kind;
  final String title;
  final String hook;
  final String body;
  final List<String> tags;

  /// Suggested folder, if any.
  final String? folder;

  /// Titles of existing entries to link to; unknown titles are ignored.
  final List<String> related;

  /// Tolerant parser: missing fields are filled in (title from the file
  /// name, hook from the first sentence), unknown kinds become knowledge.
  static AiProposal parse(String fileName, String text) {
    final fields = <String, String>{};
    var body = text.replaceAll('\r\n', '\n');
    final fm = RegExp(r'^---\n([\s\S]*?)\n---\n?').firstMatch(body);
    if (fm != null) {
      for (final line in fm[1]!.split('\n')) {
        final i = line.indexOf(':');
        if (i <= 0) continue;
        fields[line.substring(0, i).trim().toLowerCase()] = _unquote(
          line.substring(i + 1).trim(),
        );
      }
      body = body.substring(fm.end);
    }
    body = body.trim();
    final stem = fileName.replaceAll(
      RegExp(r'\.md$', caseSensitive: false),
      '',
    );
    final title = (fields['title'] ?? '').isNotEmpty
        ? fields['title']!
        : stem.replaceAll(RegExp(r'[-_]+'), ' ').trim();
    var hook = fields['when_to_use'] ?? fields['hook'] ?? '';
    if (hook.isEmpty) {
      final first = body.split(RegExp(r'(?<=[.!?])\s|\n')).first.trim();
      hook = first.length > AiVault.hookMax
          ? '${first.substring(0, AiVault.hookMax - 3)}...'
          : first;
    }
    final rawTags = fields['tags'] ?? '';
    final tags = rawTags
        .replaceAll(RegExp(r'^\[|\]$'), '')
        .split(',')
        .map(_unquote)
        .where((t) => t.trim().isNotEmpty)
        .toList();
    List<String> list(String? raw) => (raw ?? '')
        .replaceAll(RegExp(r'^\[|\]$'), '')
        .split(',')
        .map(_unquote)
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    return AiProposal(
      folder: AiEntry._folderOrNull(fields['folder']),
      related: list(fields['related']),
      fileName: fileName,
      kind: AiKind.fromSlug(fields['kind']),
      title: title,
      hook: hook.replaceAll('\n', ' '),
      body: body,
      tags: AiVault.cleanTags(tags),
    );
  }

  static String _unquote(String s) {
    final t = s.trim();
    if (t.length >= 2 &&
        ((t.startsWith('"') && t.endsWith('"')) ||
            (t.startsWith("'") && t.endsWith("'")))) {
      return t.substring(1, t.length - 1);
    }
    return t;
  }
}

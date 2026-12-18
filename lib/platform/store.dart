import 'dart:convert';
import 'dart:io';

import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/capture_drops.dart'
    show captureReadme, parseFrontMatter;
import 'package:marksource/core/draft_export.dart';
import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/markdown_mirror.dart';

/// A vault on disk: one folder holding `vault.json` plus a `files/` folder
/// for imported PDFs and images.
///
/// Writes are atomic (temp file, then rename) and the previous version is
/// kept as `vault.json.bak`, so a crash mid-save cannot leave a half-written
/// vault. A file that fails to load is never overwritten.
class VaultStore {
  VaultStore(this.dir);

  final Directory dir;

  File get vaultFile => File(_join(dir.path, 'vault.json'));
  File get _tempFile => File(_join(dir.path, 'vault.json.tmp'));
  File get backupFile => File(_join(dir.path, 'vault.json.bak'));
  Directory get filesDir => Directory(_join(dir.path, 'files'));

  /// `Capture/`: notes and tidy-ups dropped in as Markdown files (Claude
  /// Code's /ms add writes here); see core/capture_drops.dart.
  Directory get captureDir => Directory(_join(dir.path, 'Capture'));

  /// Makes [captureDir] with a README explaining the format, if missing.
  void ensureCaptureDir() {
    captureDir.createSync(recursive: true);
    final readme = File(_join(captureDir.path, 'README.md'));
    if (!readme.existsSync()) {
      readme.writeAsStringSync(captureReadme);
      return;
    }
    // An older README the app wrote is brought up to date; one the user
    // changed (not starting as ours) is left alone.
    final text = readme.readAsStringSync();
    if (text != captureReadme &&
        text.startsWith(
          '# Capture\n\nDrop Markdown files here and Marksource',
        )) {
      readme.writeAsStringSync(captureReadme);
    }
  }

  /// The `.md` files waiting in [captureDir], oldest first.
  List<File> pendingDrops({Directory? from}) {
    final dir = from ?? captureDir;
    try {
      if (!dir.existsSync()) return const [];
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.toLowerCase().endsWith('.md'))
              .where((f) => !f.path.toLowerCase().endsWith('readme.md'))
              .toList()
            ..sort(
              (a, b) => a.statSync().modified.compareTo(b.statSync().modified),
            );
      return files;
    } on FileSystemException {
      return const [];
    }
  }

  /// Moves a handled drop into `done/` (or `failed/`, with [reason] written
  /// beside it), so it is never applied twice. A name already taken gets a
  /// number. [previous], the text of what the drop changed, is kept beside
  /// it as `<name>.previous.md` so the change can be undone by hand.
  void finishDrop(
    File file, {
    String? reason,
    Directory? into,
    String? previous,
  }) {
    final sub = Directory(
      _join((into ?? captureDir).path, reason == null ? 'done' : 'failed'),
    );
    try {
      sub.createSync(recursive: true);
      final target = _freeName(sub, file.uri.pathSegments.last);
      file.renameSync(target.path);
      final stem = target.path.replaceAll(RegExp(r'\.md$'), '');
      if (reason != null) {
        File('$stem.reason.txt').writeAsStringSync('$reason\n');
      }
      if (previous != null) {
        File('$stem.previous.md').writeAsStringSync(previous);
      }
    } on FileSystemException {
      // Left where it is; the next look tries again.
    }
  }

  /// [name] in [dir], with a number added while that name is taken.
  static File _freeName(Directory dir, String name) {
    final stem = name.replaceAll(RegExp(r'\.md$', caseSensitive: false), '');
    var target = File(_join(dir.path, name));
    for (var n = 2; target.existsSync(); n++) {
      target = File(_join(dir.path, '$stem $n.md'));
    }
    return target;
  }

  /// `Writing/`: drafts exported from the Drafts page.
  Directory get writingDir => Directory(_join(dir.path, writingRoot));

  /// Writes [text] as [name] in [writingDir], never over a file already
  /// there (the user may have rewritten an earlier export). Returns it.
  File exportDraft(String name, String text) {
    writingDir.createSync(recursive: true);
    final target = _freeName(writingDir, name);
    target.writeAsStringSync(text);
    return target;
  }

  /// `Capture/drafts/`: permanent and literature notes Claude drafted,
  /// waiting for the owner to review and save them in the app.
  Directory get draftsDir => Directory(_join(captureDir.path, 'drafts'));

  /// Replaces the drop [file] with a draft holding [text] (its ids
  /// resolved) in [draftsDir]. Returns the draft file.
  File parkDraft(File file, String text) {
    draftsDir.createSync(recursive: true);
    final target = _freeName(draftsDir, file.uri.pathSegments.last);
    target.writeAsStringSync(text);
    file.deleteSync();
    return target;
  }

  /// The drafts waiting, oldest first.
  List<File> pendingDrafts() => pendingDrops(from: draftsDir);

  /// Files a draft away in `done/` once it was saved or dropped.
  void finishDraft(File file) => finishDrop(file);

  /// Folder name, shown as the vault's name.
  String get name =>
      dir.path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).last;

  /// `Documents` in the user's home folder. iOS needs a different answer
  /// (app sandbox) when that platform is built.
  static Directory documentsDir() {
    final home = Platform.isWindows
        ? Platform.environment['USERPROFILE']
        : Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw StateError('Cannot find the home folder to place the slipbox in');
    }
    return Directory(_join(home, 'Documents'));
  }

  /// `Documents/_marksource`, where every slipbox goes by default.
  static Directory slipboxesDir() =>
      Directory(_join(documentsDir().path, slipboxesFolder));

  /// `Documents/_marksourcebackups`, beside [slipboxesDir], where Back up
  /// puts its copies.
  static Directory backupsDir() =>
      Directory(_join(documentsDir().path, backupsFolder));

  static const slipboxesFolder = '_marksource';
  static const backupsFolder = '_marksourcebackups';

  /// The slipbox opened when none was chosen: `Documents/_marksource/Slipbox`
  /// (`Demo` for `--demo`), beside the ones made with New slipbox.
  static Directory defaultDir({bool demo = false}) =>
      Directory(_join(slipboxesDir().path, demo ? 'Demo' : 'Slipbox'));

  /// Where [defaultDir] was in 1.0: `Documents/Zettel` (and
  /// `Documents/Zettel Demo`).
  static Directory legacyDefaultDir({bool demo = false}) =>
      Directory(_join(documentsDir().path, demo ? 'Zettel Demo' : 'Zettel'));

  /// Where [slipboxesDir] was before 1.1: `Documents/Slipboxes`.
  static Directory legacySlipboxesDir() =>
      Directory(_join(documentsDir().path, 'Slipboxes'));

  /// Moves the slipbox in [from] (the old default) to [to], once: only when
  /// [from] holds a slipbox and nothing is at [to] yet. Returns the folder
  /// to use: [to] after a move or when there was nothing to move, [from]
  /// when the move failed (a file in it open elsewhere), so the slipbox
  /// still opens where it is.
  static ({Directory dir, bool moved, String? error}) moveLegacyDefault(
    Directory from,
    Directory to,
  ) {
    final hasOld = File(_join(from.path, 'vault.json')).existsSync();
    if (!hasOld) return (dir: to, moved: false, error: null);
    return moveOnce(from, to);
  }

  /// Renames [from] to [to] when [from] exists and [to] does not (or is an
  /// empty folder). One rename on the same drive, so nothing is copied and
  /// nothing can be half moved. Returns [from] with the reason when the
  /// rename fails (a file in it open elsewhere).
  static ({Directory dir, bool moved, String? error}) moveOnce(
    Directory from,
    Directory to,
  ) {
    if (!from.existsSync()) return (dir: to, moved: false, error: null);
    if (to.existsSync()) {
      if (to.listSync().isNotEmpty) return (dir: to, moved: false, error: null);
      try {
        to.deleteSync();
      } on FileSystemException {
        return (dir: to, moved: false, error: null);
      }
    }
    try {
      to.parent.createSync(recursive: true);
      from.renameSync(to.path);
      return (dir: to, moved: true, error: null);
    } on FileSystemException catch (e) {
      return (dir: from, moved: false, error: e.osError?.message ?? e.message);
    }
  }

  /// Loads the vault, or an empty one if the folder has no vault yet.
  /// Throws [VaultFormatError] if the file exists but cannot be read.
  Vault load() {
    if (!vaultFile.existsSync()) return Vault();
    final Object? json;
    try {
      final text = vaultFile.readAsStringSync();
      _known = text;
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw VaultFormatError('vault.json is not valid JSON (${e.message})');
    }
    if (json is! Map<String, Object?>) {
      throw VaultFormatError('vault.json does not hold a vault');
    }
    return Vault.fromJson(json);
  }

  void save(Vault vault) {
    dir.createSync(recursive: true);
    final text = const JsonEncoder.withIndent('  ').convert(vault.toJson());
    _tempFile.writeAsStringSync(text, flush: true);
    if (vaultFile.existsSync()) vaultFile.copySync(backupFile.path);
    _tempFile.renameSync(vaultFile.path);
    _known = text;
  }

  /// vault.json as this store last read or wrote it.
  String? _known;

  /// The text of vault.json as last read or saved, for the background
  /// Markdown copy (null before the first save of a new slipbox).
  String? get savedText => _known;

  /// True when vault.json on disk differs from what this store last read
  /// or wrote: something outside the app (a script, a sync tool, a restore
  /// from backup) changed it. The app's own saves never count. A missing
  /// file, or one that cannot be read right now (mid-write elsewhere), is
  /// not a change; the next file event checks again.
  bool changedOnDisk() {
    try {
      if (!vaultFile.existsSync()) return false;
      return vaultFile.readAsStringSync() != _known;
    } on FileSystemException {
      return false;
    } on FormatException {
      return false; // half-written, not yet valid UTF-8
    }
  }

  // Markdown copy

  late final MarkdownMirror _mirror = MarkdownMirror(dir);

  /// `Notes/`: every note as a .md file, in the app's folders.
  Directory get notesDir => Directory(_join(dir.path, exportRoot));

  /// Brings `Notes/` in step with [vault]. Returns files skipped because a
  /// file the app did not write has the same name.
  List<String> exportMarkdown(Vault vault) =>
      _mirror.write(buildMarkdownExport(vault));

  // AI vault: its own data file, written for an assistant to AI/.

  File get aiFile => File(_join(dir.path, 'ai_vault.json'));
  File get _aiTemp => File(_join(dir.path, 'ai_vault.json.tmp'));
  Directory get aiDir => Directory(_join(dir.path, aiRoot));
  Directory get aiInbox => Directory(_join(aiDir.path, 'inbox'));

  late final MarkdownMirror _aiMirror = MarkdownMirror(dir, root: aiRoot);

  /// Missing or unreadable means empty: the AI vault is rebuilt by hand
  /// more easily than the notes, and must never block the app starting.
  AiVault loadAi() {
    try {
      if (!aiFile.existsSync()) return AiVault();
      return AiVault.fromJson(jsonDecode(aiFile.readAsStringSync()));
    } on Object {
      return AiVault();
    }
  }

  void saveAi(AiVault ai) {
    dir.createSync(recursive: true);
    _aiTemp.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(ai.toJson()),
      flush: true,
    );
    _aiTemp.renameSync(aiFile.path);
  }

  /// Writes a built AI export ([AppState.aiExport]) to `AI/`.
  List<String> exportAi(MarkdownExport export) => _aiMirror.write(export);

  /// Suggestions the assistant left in `AI/inbox/` (README excluded).
  List<AiProposal> readProposals() {
    if (!aiInbox.existsSync()) return [];
    final out = <AiProposal>[];
    for (final f in aiInbox.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.toLowerCase().endsWith('.md') || name == 'README.md') continue;
      try {
        final text = f.readAsStringSync();
        // A change to an existing entry, not a suggestion: applied
        // elsewhere (AppState.refreshProposals).
        if (parseFrontMatter(text).fields['action'] != null) continue;
        out.add(AiProposal.parse(name, text));
      } on FileSystemException {
        // Being written right now; picked up next time.
      }
    }
    out.sort((a, b) => a.fileName.compareTo(b.fileName));
    return out;
  }

  /// Moves a handled suggestion to `AI/inbox/done/` (kept, not deleted).
  void finishProposal(String fileName) {
    final f = File(_join(aiInbox.path, fileName));
    if (!f.existsSync()) return;
    final done = Directory(_join(aiInbox.path, 'done'))
      ..createSync(recursive: true);
    var target = File(_join(done.path, fileName));
    for (var i = 2; target.existsSync(); i++) {
      target = File(_join(done.path, fileName.replaceFirst('.md', '-$i.md')));
    }
    f.renameSync(target.path);
  }

  // Moving a vault

  /// Everything that belongs to a vault folder.
  static const entries = [
    'vault.json',
    'ai_vault.json',
    aiRoot,
    'vault.json.bak',
    'settings.json',
    'files',
    exportRoot,
  ];

  /// Copies the vault in [from] into [to] (created if needed). Refuses, and
  /// copies nothing, if [to] already holds any vault entry. The original
  /// stays where it is. Returns an error message, or null on success.
  static String? copyVault(Directory from, Directory to) {
    for (final e in entries) {
      if (FileSystemEntity.typeSync(_join(to.path, e)) !=
          FileSystemEntityType.notFound) {
        return '${to.path} already has $e. Pick an empty folder, or one '
            'that already holds a slipbox to switch to it.';
      }
    }
    try {
      to.createSync(recursive: true);
      for (final e in entries) {
        final src = _join(from.path, e);
        switch (FileSystemEntity.typeSync(src)) {
          case FileSystemEntityType.file:
            File(src).copySync(_join(to.path, e));
          case FileSystemEntityType.directory:
            _copyDir(Directory(src), Directory(_join(to.path, e)));
          default:
            break;
        }
      }
    } on FileSystemException catch (e) {
      return 'Could not copy the slipbox: ${e.message} (${e.path})';
    }
    return null;
  }

  /// The daily automatic backup: copies the slipbox in [from] (folder
  /// [name]) to `[backups]/[name] auto yyyy-mm-dd`, once a day, and keeps
  /// the newest [keep] of those. Only folders of exactly that form are
  /// deleted, never a manual backup. Copies to `.part` first, so a failed
  /// copy never counts as today's. Returns an error message, or null (also
  /// when today's copy exists). Pure `dart:io`, so it can run on an isolate.
  static String? autoBackup(
    Directory from,
    String name,
    DateTime now, {
    Directory? backups,
    int keep = 7,
  }) {
    String two(int n) => n.toString().padLeft(2, '0');
    final root = backups ?? backupsDir();
    final today = Directory(
      _join(
        root.path,
        '$name auto ${now.year}-${two(now.month)}-${two(now.day)}',
      ),
    );
    if (today.existsSync()) return null;
    final part = Directory('${today.path}.part');
    try {
      if (part.existsSync()) part.deleteSync(recursive: true);
      final error = copyVault(from, part);
      if (error != null) {
        if (part.existsSync()) part.deleteSync(recursive: true);
        return error;
      }
      part.renameSync(today.path);
      final mine = RegExp(
        '^${RegExp.escape(name)} auto \\d{4}-\\d\\d-\\d\\d\$',
      );
      final autos =
          root
              .listSync()
              .whereType<Directory>()
              .where(
                (d) => mine.hasMatch(
                  d.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
                ),
              )
              .toList()
            ..sort((a, b) => b.path.compareTo(a.path));
      for (final old in autos.skip(keep)) {
        old.deleteSync(recursive: true);
      }
    } on FileSystemException catch (e) {
      return 'Automatic backup failed: ${e.message} (${e.path})';
    }
    return null;
  }

  static void _copyDir(Directory from, Directory to) {
    to.createSync(recursive: true);
    for (final entity in from.listSync()) {
      final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (entity is Directory) {
        _copyDir(entity, Directory(_join(to.path, name)));
      } else if (entity is File) {
        entity.copySync(_join(to.path, name));
      }
    }
  }

  /// Copies [sourcePath] into `files/` and returns its path relative to the
  /// vault folder (`files/name.pdf`), so the vault keeps working when the
  /// original moves and the folder can be synced or backed up as a whole.
  /// A clash with an existing name gets a numeric suffix.
  String importFile(String sourcePath) {
    final source = File(sourcePath);
    if (!source.existsSync()) {
      throw FileSystemException('File not found', sourcePath);
    }
    filesDir.createSync(recursive: true);
    final original = sourcePath.split(RegExp(r'[\\/]')).last;
    final dot = original.lastIndexOf('.');
    final stem = dot > 0 ? original.substring(0, dot) : original;
    final ext = dot > 0 ? original.substring(dot) : '';
    var name = original;
    for (var i = 2; File(_join(filesDir.path, name)).existsSync(); i++) {
      name = '$stem-$i$ext';
    }
    source.copySync(_join(filesDir.path, name));
    return 'files/$name';
  }

  // App settings (layout, favourites, reading size). Kept out of vault.json:
  // they are preferences, not notes, so losing them must never cost data.

  File get settingsFile => File(_join(dir.path, 'settings.json'));
  File get _settingsTemp => File(_join(dir.path, 'settings.json.tmp'));

  /// Saved settings, or an empty map if there are none or they are
  /// unreadable. Never throws: bad settings mean defaults, not a dead app.
  Map<String, Object?> loadSettings() {
    try {
      if (!settingsFile.existsSync()) return {};
      final json = jsonDecode(settingsFile.readAsStringSync());
      return json is Map<String, Object?> ? json : {};
    } on Object {
      return {};
    }
  }

  /// Atomic write, like [save].
  void saveSettings(Map<String, Object?> settings) {
    dir.createSync(recursive: true);
    _settingsTemp.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(settings),
      flush: true,
    );
    _settingsTemp.renameSync(settingsFile.path);
  }

  /// Absolute path for a stored path: relative ones are inside the vault.
  String resolve(String path) =>
      isAbsolutePath(path) ? path : _join(dir.path, path);
}

String _join(String a, String b) {
  final sep = Platform.pathSeparator;
  final cleanB = b.replaceAll('/', sep);
  return a.endsWith(sep) ? '$a$cleanB' : '$a$sep$cleanB';
}

/// `C:\x`, `\\server\x` or `/x` count as absolute.
bool isAbsolutePath(String p) =>
    p.startsWith('/') ||
    p.startsWith(r'\\') ||
    RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);

/// A backup folder for the slipbox called [name]:
/// `[backups]/[name] yyyy-mm-dd hhmm` ([VaultStore.backupsDir] unless given),
/// with -2, -3... when that exists already.
Directory backupFolder(String name, DateTime now, {Directory? backups}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final sep = Platform.pathSeparator;
  final stamp =
      '${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}${two(now.minute)}';
  final root = (backups ?? VaultStore.backupsDir()).path;
  final base = '$root$sep$name $stamp';
  var candidate = Directory(base);
  for (var i = 2; candidate.existsSync(); i++) {
    candidate = Directory('$base-$i');
  }
  return candidate;
}

import 'dart:convert';
import 'dart:io';

import 'package:zettel_app/core/vault.dart';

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

  /// Folder name, shown as the vault's name.
  String get name =>
      dir.path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).last;

  /// `Documents/Zettel` in the user's home folder. iOS needs a different
  /// answer (app sandbox) when that platform is built.
  static Directory defaultDir() {
    final home = Platform.isWindows
        ? Platform.environment['USERPROFILE']
        : Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw StateError('Cannot find the home folder to place the vault in');
    }
    return Directory(_join(_join(home, 'Documents'), 'Zettel'));
  }

  /// Loads the vault, or an empty one if the folder has no vault yet.
  /// Throws [VaultFormatError] if the file exists but cannot be read.
  Vault load() {
    if (!vaultFile.existsSync()) return Vault();
    final Object? json;
    try {
      json = jsonDecode(vaultFile.readAsStringSync());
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

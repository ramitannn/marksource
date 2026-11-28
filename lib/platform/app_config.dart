import 'dart:convert';
import 'dart:io';

/// Where the vault lives, remembered outside the vault itself so it
/// survives moving the vault: `%APPDATA%\Zettel\config.json` on Windows,
/// `~/.config/zettel/config.json` elsewhere. Broken or missing config means
/// the default location; it never stops the app starting.
class AppConfig {
  AppConfig(this.file);

  final File file;

  /// The platform's config file, or null if no home folder is known.
  static AppConfig? system() {
    final env = Platform.environment;
    final String? base;
    if (Platform.isWindows) {
      final appData = env['APPDATA'];
      base = appData == null ? null : '$appData\\Zettel';
    } else {
      final home = env['HOME'];
      base = home == null ? null : '$home/.config/zettel';
    }
    if (base == null || base.isEmpty) return null;
    return AppConfig(File('$base${Platform.pathSeparator}config.json'));
  }

  Map<String, Object?> _read() {
    try {
      final json = jsonDecode(file.readAsStringSync());
      return json is Map<String, Object?> ? json : {};
    } on Object {
      return {};
    }
  }

  /// The chosen vault folder, if one was chosen.
  String? get vaultPath {
    final p = _read()['vaultPath'];
    return p is String && p.isNotEmpty ? p : null;
  }

  set vaultPath(String? path) {
    final json = _read();
    if (path == null) {
      json.remove('vaultPath');
    } else {
      json['vaultPath'] = path;
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(json));
  }
}

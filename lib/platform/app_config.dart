import 'dart:convert';
import 'dart:io';

/// Where the slipbox lives, and every slipbox the app knows, remembered
/// outside the slipboxes themselves so it survives moving one: `%APPDATA%\Zettel\config.json` on Windows,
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
    _write(json);
  }

  void _write(Map<String, Object?> json) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(json));
  }

  /// Settings shared by every slipbox (theme, accent, layout; see
  /// `AppState.sharedSettingKeys`). Empty when none were saved yet.
  Map<String, Object?> get preferences {
    final p = _read()['preferences'];
    return p is Map<String, Object?> ? p : {};
  }

  set preferences(Map<String, Object?> value) =>
      _write(_read()..['preferences'] = value);

  /// Every slipbox the app knows (folders), in the order they were added.
  List<String> get slipboxes {
    final l = _read()['slipboxes'];
    return l is List ? l.whereType<String>().toList() : [];
  }

  static bool _same(String a, String b) =>
      a.replaceAll(r'\', '/').toLowerCase() ==
      b.replaceAll(r'\', '/').toLowerCase();

  /// Adds [path] to [slipboxes] unless it is there already.
  void rememberSlipbox(String path) {
    final list = slipboxes;
    if (list.any((p) => _same(p, path))) return;
    _write(_read()..['slipboxes'] = [...list, path]);
  }

  /// Points every mention of [from] (the open folder, the slipbox list) at
  /// [to], after that slipbox's folder moved.
  void replacePath(String from, String to) {
    final json = _read();
    final open = json['vaultPath'];
    if (open is String && _same(open, from)) json['vaultPath'] = to;
    final list = json['slipboxes'];
    if (list is List) {
      json['slipboxes'] = [
        for (final p in list.whereType<String>()) _same(p, from) ? to : p,
      ];
    }
    _write(json);
  }

  /// Points every path inside [from] (the open folder, the slipbox list) at
  /// the same place inside [to], after the whole folder moved.
  void replacePrefix(String from, String to) {
    String? moved(String p) {
      final a = p.replaceAll(r'\', '/').toLowerCase();
      final b = from.replaceAll(r'\', '/').toLowerCase();
      if (a == b) return to;
      if (!a.startsWith(b.endsWith('/') ? b : '$b/')) return null;
      final rest = p.substring(from.length).replaceFirst(RegExp(r'^[\\/]'), '');
      return '$to${Platform.pathSeparator}$rest';
    }

    final json = _read();
    final open = json['vaultPath'];
    if (open is String) json['vaultPath'] = moved(open) ?? open;
    final list = json['slipboxes'];
    if (list is List) {
      json['slipboxes'] = [
        for (final p in list.whereType<String>()) moved(p) ?? p,
      ];
    }
    _write(json);
  }

  /// Takes [path] off [slipboxes]. Its folder is left alone.
  void forgetSlipbox(String path) {
    _write(
      _read()
        ..['slipboxes'] = [
          for (final p in slipboxes)
            if (!_same(p, path)) p,
        ],
    );
  }
}

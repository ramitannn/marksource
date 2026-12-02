import 'dart:io';

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/app/tray.dart';
import 'package:material_ui/material_ui.dart';

/// Holds the open slipbox and swaps in another (the sidebar's slipbox
/// switcher, or Settings > Slipbox > Change folder) without
/// restarting the app. Each slipbox is a folder of its own, so its notes,
/// folders, graph and settings are its own.
class VaultRoot extends StatefulWidget {
  const VaultRoot({
    super.key,
    required this.initial,
    this.config,
    this.customTitleBar = false,
    this.files = const SystemFileActions(),
    this.defaultParent,
    this.tray = false,
  });

  final AppState initial;

  /// Where the open folder and the list of slipboxes are remembered. Null
  /// in demo mode and tests, where the list lasts for the session only.
  final AppConfig? config;
  final bool customTitleBar;
  final FileActions files;

  /// Where new slipboxes go; `Documents/_marksource` when null.
  final String? defaultParent;

  /// Shows the notification-area icon (Windows; off in tests).
  final bool tray;

  @override
  State<VaultRoot> createState() => _VaultRootState();
}

class _VaultRootState extends State<VaultRoot> implements SlipboxHub {
  late AppState _state = _wire(widget.initial);

  /// Slipboxes known this session when there is no config (demo, tests).
  final _session = <String>[];

  AppTray? _tray;

  @override
  void initState() {
    super.initState();
    final cur = current;
    if (cur != null) _remember(cur);
    if (widget.tray) {
      AppTray.start(() => _state).then((t) {
        if (mounted) {
          _tray = t;
        } else {
          t?.dispose();
        }
      });
    }
  }

  @override
  void dispose() {
    _tray?.dispose();
    super.dispose();
  }

  /// The tray menu's inbox count follows every change.
  void _onState() => _tray?.refresh();

  AppState _wire(AppState s) => s
    ..addListener(_onState)
    ..openVaultAt = _openAt
    ..slipboxes = this
    ..customTitleBar = widget.customTitleBar
    // Theme, layout and the like are app-wide, not per slipbox.
    ..onSharedSettings = switch (widget.config) {
      final config? => (shared) => config.preferences = shared,
      null => null,
    };

  static bool _same(String a, String b) =>
      Directory(a).absolute.path.replaceAll(r'\', '/').toLowerCase() ==
      Directory(b).absolute.path.replaceAll(r'\', '/').toLowerCase();

  void _remember(String path) {
    final config = widget.config;
    if (config != null) {
      try {
        config.rememberSlipbox(path);
      } on FileSystemException {
        // Not remembered for next time; the slipbox still opens.
      }
    } else if (!_session.any((p) => _same(p, path))) {
      _session.add(path);
    }
  }

  @override
  List<String> get paths {
    final known = [...?widget.config?.slipboxes, ..._session];
    final out = <String>[];
    for (final p in known) {
      if (!out.any((o) => _same(o, p))) out.add(p);
    }
    final cur = current;
    if (cur != null && !out.any((o) => _same(o, cur))) out.insert(0, cur);
    return out;
  }

  @override
  String? get current => _state.store?.dir.absolute.path;

  @override
  String get defaultParent =>
      widget.defaultParent ?? VaultStore.slipboxesDir().path;

  @override
  Future<String?> open(String path) async {
    final cur = current;
    if (cur != null && _same(cur, path)) return null;
    final dir = Directory(path);
    final hasSlipbox = VaultStore(dir).vaultFile.existsSync();
    // Never turn a folder of the user's into a slipbox by accident.
    if (!hasSlipbox && dir.existsSync() && dir.listSync().isNotEmpty) {
      return '$path holds other files and no slipbox. Choose an empty '
          'folder, or one that already holds a slipbox.';
    }
    return _openAt(path, copy: false);
  }

  @override
  Future<String?> create(String name, {String? parent}) async {
    final String clean;
    try {
      final n = Vault.normaliseFolder(name);
      if (n == null) return 'Give the slipbox a name.';
      if (n.contains('/')) return 'A slipbox name cannot contain / or \\.';
      clean = n;
    } on VaultRuleError catch (e) {
      return e.message;
    }
    final dir = Directory(
      '${parent ?? defaultParent}${Platform.pathSeparator}$clean',
    );
    if (dir.existsSync() && dir.listSync().isNotEmpty) {
      return '${dir.path} already exists. Pick another name, or open it '
          'with Open folder as slipbox.';
    }
    try {
      dir.createSync(recursive: true);
    } on FileSystemException catch (e) {
      return 'Could not create ${dir.path}: ${e.message}';
    }
    return _openAt(dir.path, copy: false);
  }

  @override
  void forget(String path) {
    final cur = current;
    if (cur != null && _same(cur, path)) return;
    try {
      widget.config?.forgetSlipbox(path);
    } on FileSystemException {
      // Stays on the list; nothing else to do.
    }
    _session.removeWhere((p) => _same(p, path));
    _state.notifyListeners();
  }

  /// Copies the current slipbox to [path] first when [copy]; then opens
  /// the slipbox there. The old folder is never changed or deleted.
  Future<String?> _openAt(String path, {required bool copy}) async {
    final to = Directory(path);
    final current = _state.store;
    if (current != null &&
        to.absolute.path.toLowerCase() ==
            current.dir.absolute.path.toLowerCase()) {
      return 'That is already the open slipbox.';
    }
    _state.flushSaves();
    if (copy && current != null) {
      final error = VaultStore.copyVault(current.dir, to);
      if (error != null) return error;
    }
    final store = VaultStore(to);
    final Vault vault;
    try {
      vault = store.load();
    } on VaultFormatError catch (e) {
      return 'The slipbox in $path could not be opened: ${e.message}';
    }
    final next =
        _wire(
            AppState(vault, store: store, files: widget.files)
              // This slipbox's favourites and recent, with the open
              // one's theme and layout, so switching changes neither.
              ..applySettings({
                ...store.loadSettings(),
                ..._state.sharedSettings(),
              }),
          )
          ..exportMarkdown()
          ..exportAi();
    // Save at once, so a new slipbox exists on disk before its first note.
    if (!store.vaultFile.existsSync()) {
      try {
        store.save(vault);
      } on FileSystemException {
        // The first change saves it, or shows the save banner.
      }
    }
    try {
      widget.config?.vaultPath = to.absolute.path;
    } on FileSystemException {
      next.notice =
          'The slipbox is open, but the app could not remember this folder '
          'for next time.';
    }
    _remember(to.absolute.path);
    final old = _state;
    setState(() => _state = next);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return null;
  }

  @override
  Widget build(BuildContext context) =>
      ZettelApp(key: ObjectKey(_state), state: _state);
}

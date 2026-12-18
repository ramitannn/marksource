import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/shell/tray.dart';
import 'package:marksource/ui/theme/brand.dart';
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
    this.watchDisk = false,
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

  /// Watches the open slipbox's vault.json and reloads when something
  /// outside the app changes it (on in the app; off in tests, which call
  /// [VaultRootState.reloadIfChanged] themselves).
  final bool watchDisk;

  @override
  State<VaultRoot> createState() => VaultRootState();
}

class VaultRootState extends State<VaultRoot> implements SlipboxHub {
  late AppState _state = _wire(widget.initial);

  /// Slipboxes known this session when there is no config (demo, tests).
  final _session = <String>[];

  AppTray? _tray;

  StreamSubscription<FileSystemEvent>? _watch;
  Timer? _settle;
  StreamSubscription<FileSystemEvent>? _captureWatch;
  Timer? _captureSettle;
  StreamSubscription<FileSystemEvent>? _aiWatch;
  Timer? _aiSettle;

  @override
  void initState() {
    super.initState();
    final cur = current;
    if (cur != null) _remember(cur);
    _watchDisk();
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
    _watch?.cancel();
    _settle?.cancel();
    _captureWatch?.cancel();
    _captureSettle?.cancel();
    _aiWatch?.cancel();
    _aiSettle?.cancel();
    _tray?.dispose();
    super.dispose();
  }

  // Outside changes to vault.json

  /// Watches the open slipbox's folder (not the file: saves replace
  /// vault.json by renaming a temp file over it). Events come in bursts,
  /// so the check waits for them to settle.
  void _watchDisk() {
    _watch?.cancel();
    _settle?.cancel();
    final store = _state.store;
    if (!widget.watchDisk || store == null || !store.dir.existsSync()) return;
    try {
      _watch = store.dir.watch().listen((e) {
        final paths = [e.path, if (e is FileSystemMoveEvent) e.destination];
        if (!paths.any(_isVaultFile)) return;
        _settle?.cancel();
        _settle = Timer(const Duration(milliseconds: 300), reloadIfChanged);
      }, onError: (Object _) {});
    } on FileSystemException {
      // No watching; the slipbox works as before.
    }
    _watchCapture();
    _watchAiInbox();
    _autoBackup();
  }

  /// Today's automatic backup of the open slipbox, on an isolate so a large
  /// one never blocks the window. Off in demo mode and tests (no config).
  void _autoBackup() {
    final store = _state.store;
    if (!widget.watchDisk || widget.config == null || store == null) return;
    final state = _state;
    _backUpOff(store.dir, store.name, DateTime.now()).then((error) {
      if (error != null && mounted && identical(state, _state)) {
        state.showNotice(error);
      }
    }, onError: (Object _) {});
  }

  // Static, so the isolate's closure captures only these arguments.
  static Future<String?> _backUpOff(Directory dir, String name, DateTime now) =>
      Isolate.run(() => VaultStore.autoBackup(dir, name, now));

  /// Watches `AI/inbox/`, where /ms remember writes suggestions, so
  /// they appear without opening the AI slipbox page first.
  void _watchAiInbox() {
    _aiWatch?.cancel();
    _aiSettle?.cancel();
    final store = _state.store;
    if (!widget.watchDisk || store == null) return;
    try {
      store.aiInbox.createSync(recursive: true);
      _aiWatch = store.aiInbox.watch().listen((e) {
        if (!_touchesMd(e)) return;
        _aiSettle?.cancel();
        _aiSettle = Timer(
          const Duration(milliseconds: 400),
          () => mounted ? _state.refreshProposals() : null,
        );
      }, onError: (Object _) {});
    } on FileSystemException {
      // No folder to watch; suggestions show when the page opens.
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state.refreshProposals();
    });
  }

  /// Watches `Capture/`, where /ms add drops notes and tidy-ups,
  /// and applies what is already waiting. Made (with a README) if missing.
  void _watchCapture() {
    _captureWatch?.cancel();
    _captureSettle?.cancel();
    final store = _state.store;
    if (!widget.watchDisk || store == null) return;
    try {
      store.ensureCaptureDir();
      _captureWatch = store.captureDir.watch().listen((e) {
        if (!_touchesMd(e)) return;
        _captureSettle?.cancel();
        _captureSettle = Timer(
          const Duration(milliseconds: 400),
          () => mounted ? _state.importDrops() : null,
        );
      }, onError: (Object _) {});
    } on FileSystemException {
      // No folder to watch; drops wait for the next start.
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state.importDrops();
    });
  }

  /// A Markdown file appeared or changed, counting a temp file renamed to
  /// `.md` (how the CLI writes; Windows reports it as a move).
  static bool _touchesMd(FileSystemEvent e) => [
    e.path,
    if (e is FileSystemMoveEvent) e.destination,
  ].any((p) => p != null && p.toLowerCase().endsWith('.md'));

  static bool _isVaultFile(String? path) =>
      path != null &&
      path.split(RegExp(r'[\\/]')).last.toLowerCase() == 'vault.json';

  /// Reloads the slipbox when vault.json on disk is not what the app last
  /// read or wrote (a script, a sync tool, a restored backup). With
  /// unsaved text open it asks first, since reloading closes the editor.
  void reloadIfChanged() {
    if (!mounted) return;
    final store = _state.store;
    if (store == null || !store.changedOnDisk()) return;
    if (_state.hasUnsavedText) {
      if (_state.pendingDiscard != null) return; // already asking
      _state
        ..notice =
            'vault.json was changed outside $appName. Discard loads the new '
            'version. Keep editing keeps yours, and your next save writes '
            'over the outside change.'
        ..runGuarded(_reload);
      return;
    }
    _reload();
  }

  void _reload() {
    final store = _state.store;
    if (store == null || !mounted) return;
    final old = _state;
    final Vault vault;
    try {
      vault = store.load();
    } on VaultFormatError catch (e) {
      // Never save over a file the app cannot read. Fixing or restoring
      // it triggers another reload, which clears this.
      final reason =
          'vault.json was changed outside $appName and cannot be read '
          '(${e.message}), so nothing is being saved. Fix the file or '
          'restore vault.json.bak.';
      old
        ..holdSaves = reason
        ..saveError = reason
        ..notifyListeners();
      return;
    } on FileSystemException {
      return; // locked mid-write; the next event checks again
    }
    old.dropPendingSaves();
    final openId = old.openNoteId;
    final next =
        _wire(
            AppState(vault, store: store, files: widget.files)
              ..applySettings({
                ...old.settingsToJson(),
                ...old.sharedSettings(),
              })
              ..section = old.section
              ..openNoteId = openId != null && vault.byId(openId) != null
                  ? openId
                  : null,
          )
          ..exportMarkdown()
          ..exportAi();
    setState(() => _state = next);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// The tray menu's inbox count follows every change.
  void _onState() => _tray?.refresh();

  AppState _wire(AppState s) => s
    ..addListener(_onState)
    ..openVaultAt = _openAt
    ..slipboxes = this
    ..customTitleBar = widget.customTitleBar
    // The Markdown copy is built off the UI thread in the app, not in tests.
    ..backgroundExport = widget.watchDisk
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
    _watchDisk();
    return null;
  }

  @override
  Widget build(BuildContext context) =>
      MarksourceApp(key: ObjectKey(_state), state: _state);
}

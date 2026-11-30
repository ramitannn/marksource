import 'dart:io' show Directory, Platform;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show SizeToNative, TitleBarStyle, WindowManager;

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/sample_vault.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/app_config.dart';
import 'package:zettel_app/platform/store.dart';
import 'package:zettel_app/ui/app_shortcuts.dart';
import 'package:zettel_app/ui/shell.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/vault_root.dart';

/// `--demo` opens a separate vault, `Documents/Zettel Demo`, filled with a
/// Calculus 1 sample on first run. The real vault is never touched; delete
/// the demo folder to start the demo over.
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final demo = args.contains('--demo');
  // The vault folder chosen in Settings, else Documents/Zettel. A chosen
  // folder that has gone missing (an unplugged drive) is not silently
  // replaced by a new empty vault there: the default opens with a notice.
  final config = demo ? null : AppConfig.system();
  final chosen = config?.vaultPath;
  String? notice;
  var dir = VaultStore.defaultDir(name: demo ? 'Zettel Demo' : 'Zettel');
  if (chosen != null) {
    if (Directory(chosen).existsSync()) {
      dir = Directory(chosen);
    } else {
      notice =
          'Your slipbox folder $chosen was not found, so ${dir.path} is open. '
          'Reconnect the drive and restart, or choose a folder in Settings.';
    }
  }
  final store = VaultStore(dir);
  final Vault vault;
  try {
    final fresh = !store.vaultFile.existsSync();
    vault = store.load();
    if (demo && fresh) {
      addCalculusSample(vault);
      store.save(vault);
    }
  } on VaultFormatError catch (e) {
    // Never start with an empty vault over an unreadable file: the next
    // save would overwrite it.
    runApp(LoadErrorApp(path: store.vaultFile.path, message: e.message));
    return;
  }
  final state = AppState(vault, store: store)
    ..applySettings(store.loadSettings())
    ..notice = notice
    ..exportMarkdown()
    ..exportAi();
  runApp(
    VaultRoot(
      initial: state,
      config: config,
      customTitleBar: _hideNativeTitleBar(),
    ),
  );
}

/// Hides the system title bar so the app draws its own (see
/// `ui/title_bar.dart`). Windows only for now; Linux keeps its native bar
/// until tested there. Returns false, leaving the native bar, if the
/// window library is unavailable.
bool _hideNativeTitleBar() {
  if (!Platform.isWindows) return false;
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return false;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.minimumSize = const Size(900, 560).toNative();
    return true;
  } catch (_) {
    return false;
  }
}

class ZettelApp extends StatefulWidget {
  const ZettelApp({super.key, required this.state});

  final AppState state;

  @override
  State<ZettelApp> createState() => _ZettelAppState();
}

class _ZettelAppState extends State<ZettelApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _applyTheme();
    widget.state.addListener(_onState);
  }

  @override
  void didUpdateWidget(ZettelApp old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      old.state.removeListener(_onState);
      widget.state.addListener(_onState);
      _onState();
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    super.dispose();
  }

  /// Sets [Palette] from the state's theme and accent. True if it changed.
  bool _applyTheme() {
    final before = Palette.version;
    final rgb = widget.state.accent;
    Palette.apply(
      AppTheme.byId(widget.state.themeId),
      accent: rgb == null ? null : Color(0xFF000000 | rgb),
    );
    return Palette.version != before;
  }

  /// A theme change rebuilds every widget: colours are read at build time,
  /// and const widgets would otherwise keep the old ones. State (open
  /// notes, typed text, scroll) is kept.
  void _onState() {
    if (!_applyTheme() || !mounted) return;
    setState(() {});
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zettel',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: _navigator,
      builder: (context, child) => AppShortcuts(
        state: widget.state,
        navigator: _navigator,
        child: child!,
      ),
      home: Shell(state: widget.state),
    );
  }
}

/// Shown instead of the app when the vault file exists but cannot be read.
/// The file is left untouched.
class LoadErrorApp extends StatelessWidget {
  const LoadErrorApp({super.key, required this.path, required this.message});

  final String path;
  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zettel',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your slipbox could not be opened',
                    style: TextStyles.pageTitle,
                  ),
                  const SizedBox(height: 12),
                  SelectableText(message, style: TextStyles.body),
                  const SizedBox(height: 12),
                  SelectableText(
                    'The file has not been changed:\n$path\n\n'
                    'A previous version may be in vault.json.bak in the same '
                    'folder. Fix or replace the file, then restart the app.',
                    style: TextStyles.body,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, Platform;
import 'dart:math' as math;

import 'package:marksource/app_state.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/shell/app_shortcuts.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/shell/shell.dart';
import 'package:marksource/ui/shell/vault_root.dart';
import 'package:marksource/ui/editor/math.dart' show MathLook;
import 'package:marksource/ui/theme/brand.dart';
import 'package:marksource/ui/theme/format.dart' show Dates;
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show SizeToNative, TitleBarStyle, WindowManager;

/// `--demo` opens a separate vault, `Documents/_marksource/Demo`, filled with a
/// Calculus 1 sample on first run. The real vault is never touched; delete
/// the demo folder to start the demo over.
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final demo = args.contains('--demo');
  // The vault folder chosen in Settings, else Documents/_marksource/Slipbox.
  // A chosen folder that has gone missing (an unplugged drive) is not
  // silently replaced by a new empty vault there: the default opens with a
  // notice.
  final config = demo ? null : AppConfig.system();
  String? notice;
  // 1.1 keeps slipboxes in Documents/_marksource; they used to be in
  // Documents/Slipboxes. Move the folder once, with one rename, and point
  // the remembered paths at it. Done in demo mode too (the demo lives in
  // there), so the real config is used here whatever the mode.
  final oldBoxes = VaultStore.legacySlipboxesDir();
  final boxes = VaultStore.moveOnce(oldBoxes, VaultStore.slipboxesDir());
  if (boxes.error != null) {
    notice =
        'Your slipboxes could not be moved from ${oldBoxes.path} to '
        '${VaultStore.slipboxesDir().path} (${boxes.error}), so they stay '
        'where they are for now. Close anything using that folder and '
        'restart to move them.';
  } else if (boxes.moved) {
    try {
      AppConfig.system()?.replacePrefix(oldBoxes.path, boxes.dir.path);
    } on Object {
      // The folders moved but the list did not follow: each slipbox is
      // still there to open with Open folder as slipbox.
    }
  }
  // Before that, the default was Documents/Zettel: move it once, and point
  // the config at the new place.
  final legacy = VaultStore.legacyDefaultDir(demo: demo);
  final moved = VaultStore.moveLegacyDefault(
    legacy,
    VaultStore.defaultDir(demo: demo),
  );
  var dir = moved.dir;
  if (moved.error != null) {
    notice =
        'Your slipbox could not be moved from ${legacy.path} to its new '
        'place (${moved.error}), so it stays there for now. Close anything '
        'using that folder and restart to move it.';
  } else if (moved.moved) {
    config?.replacePath(legacy.path, dir.path);
  }
  final chosen = config?.vaultPath;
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
    // App-wide preferences (theme, layout) win over the slipbox's own
    // copy; the demo reads them too but never writes them.
    ..applySettings({
      ...store.loadSettings(),
      ...?(config ?? (demo ? AppConfig.system() : null))?.preferences,
    })
    ..notice = notice
    ..backgroundExport = true
    ..exportMarkdown()
    ..exportAi();
  runApp(
    VaultRoot(
      initial: state,
      config: config,
      customTitleBar: _hideNativeTitleBar(),
      tray: Platform.isWindows,
      watchDisk: true,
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

class MarksourceApp extends StatefulWidget {
  const MarksourceApp({super.key, required this.state});

  final AppState state;

  @override
  State<MarksourceApp> createState() => _MarksourceAppState();
}

class _MarksourceAppState extends State<MarksourceApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _applyTheme();
    widget.state.addListener(_onState);
  }

  @override
  void didUpdateWidget(MarksourceApp old) {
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

  String? _look;

  /// Sets [Palette], [Fonts] and [Dates] from the state. True if anything
  /// that is drawn changed (theme, accent, fonts, date format, zoom).
  bool _applyTheme() {
    final state = widget.state;
    final look = [
      state.themeId,
      state.accent,
      state.interfaceFont,
      state.textFont,
      state.codeFont,
      state.dateFormat,
      state.zoom,
      state.boxFormulas,
      state.animations,
      jsonEncode(state.hotkeys),
    ].join('|');
    if (look == _look) return false;
    _look = look;
    final rgb = state.accent;
    final before = Palette.version;
    Palette.apply(
      AppTheme.byId(state.themeId),
      accent: rgb == null ? null : Color(0xFF000000 | rgb),
    );
    Fonts.interface = state.interfaceFont;
    Fonts.text = state.textFont.isEmpty ? Fonts.defaultText : state.textFont;
    Fonts.code = state.codeFont.isEmpty ? Fonts.defaultCode : state.codeFont;
    Hotkeys.apply(state.hotkeys);
    MathLook.boxed = state.boxFormulas;
    Dates.format = Dates.isValid(state.dateFormat)
        ? state.dateFormat
        : Dates.defaultFormat;
    // Cached styles (Markdown sheet, graph labels) key on the version.
    if (Palette.version == before) Palette.version++;
    return true;
  }

  /// A theme change rebuilds every widget: colors are read at build time,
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
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeAnimationDuration: widget.state.animations
          ? kThemeAnimationDuration
          : Duration.zero,
      navigatorKey: _navigator,
      builder: (context, child) {
        final app = _Zoom(
          zoom: widget.state.zoom,
          child: AppShortcuts(
            state: widget.state,
            navigator: _navigator,
            child: child!,
          ),
        );
        if (widget.state.animations) return app;
        // Animations off: widgets that honour the system's reduce-motion
        // flag (and `motion`) skip their transitions.
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: app,
        );
      },
      home: Shell(state: widget.state),
    );
  }
}

/// Scales the whole interface (Settings > Display > Zoom), dialogs and menus
/// included, since it sits above the navigator. Lays the app out at the
/// window size divided by the zoom, then scales it up to fill the window,
/// so layout code sees a smaller (or larger) screen and hit testing stays
/// exact. Zooming in never shrinks the layout below the app's minimum
/// window (900 x 600); a small window gets less zoom instead of overflow.
class _Zoom extends StatelessWidget {
  const _Zoom({required this.zoom, required this.child});

  final double zoom;
  final Widget child;

  static const minLayout = Size(900, 600);

  @override
  Widget build(BuildContext context) {
    if (zoom == 1.0) return child;
    final mq = MediaQuery.of(context);
    final size = mq.size;
    var z = zoom;
    if (z > 1) {
      final room = math.min(
        size.width / minLayout.width,
        size.height / minLayout.height,
      );
      z = math.min(z, math.max(1.0, room));
    }
    if (z == 1.0) return child;
    final inner = Size(size.width / z, size.height / z);
    return MediaQuery(
      data: mq.copyWith(
        size: inner,
        padding: mq.padding / z,
        viewPadding: mq.viewPadding / z,
        viewInsets: mq.viewInsets / z,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: inner, child: child),
      ),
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
      title: appName,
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

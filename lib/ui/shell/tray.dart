import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/theme/brand.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:window_manager/window_manager.dart' show WindowManager;

/// The icon in the Windows notification area (system tray). Click it for
/// Quick capture; double-click to bring the window up; right-click for the
/// menu: Quick capture, Process inbox (with its count), Recent notes,
/// Favourites, Slipbox (switch), Open, Launch at startup, Quit.
///
/// Icon and menu are drawn by the Windows runner (windows/runner/
/// themed_tray.cpp) in the app's theme: its colours, accent and interface
/// font, the icon recoloured to match. This side sends the menu, theme and
/// icon over the "marksource/tray" channel and runs what was clicked.
/// Starting with Windows still goes through nativeapi's LaunchAtLogin.
///
/// Lives as long as the app, across slipbox switches: every action asks
/// [current] for the open slipbox at the moment it runs. Where the channel
/// has no native side (tests, other platforms) [start] returns null.
class AppTray {
  AppTray._(this.current);

  static const _channel = MethodChannel('marksource/tray');

  final AppState Function() current;
  native.LaunchAtLogin? _login;

  /// What the menu, theme and icon last showed; each is sent only when it
  /// changes.
  String? _shownMenu;
  int? _shownLook;
  TrayMenuModel? _model;

  /// How many recent notes and favourites the submenus list.
  static const listLimit = 10;

  /// Tray icon size in pixels, drawn crisp for 200% scaling.
  static const _iconPx = 32;

  /// Shows the tray icon, or returns null where the tray is unavailable.
  static Future<AppTray?> start(AppState Function() current) async {
    if (!Platform.isWindows) return null;
    final tray = AppTray._(current);
    try {
      tray._login = _launchAtLogin();
      tray._keepStartupCurrent();
      _channel.setMethodCallHandler(tray._onNative);
      await tray._sendLook();
      await _channel.invokeMethod<void>('show', {
        'tooltip': '$appName: click to capture a thought',
        'size': _iconPx,
        'rgba': await themedIconRgba(_iconPx),
      });
      await tray.refresh();
      return tray;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static native.LaunchAtLogin? _launchAtLogin() {
    try {
      if (!native.LaunchAtLogin.isSupported()) return null;
      return native.LaunchAtLogin.createWithIdAndDisplayName(appName, appName);
    } on Object {
      return null; // native library missing
    }
  }

  Future<void> _onNative(MethodCall call) async {
    switch (call.method) {
      case 'clicked':
        capture();
      case 'doubleClicked':
        show();
      case 'menu':
        final id = call.arguments;
        if (id is int) _run(id);
    }
  }

  void _run(int id) {
    final model = _model;
    if (model == null) return;
    switch (id) {
      case TrayMenuModel.captureId:
        capture();
      case TrayMenuModel.inboxId:
        processInbox();
      case TrayMenuModel.openId:
        show();
      case TrayMenuModel.startupId:
        toggleStartup();
      case TrayMenuModel.quitId:
        quit();
      default:
        if (model.noteFor(id) case final noteId?) {
          openNote(noteId);
        } else if (model.slipboxFor(id) case final path?) {
          openSlipbox(path);
        }
    }
  }

  /// A startup entry made by an older copy (the folder was moved, or a
  /// new release unzipped elsewhere) is pointed at this one.
  void _keepStartupCurrent() {
    final login = _login;
    if (login == null) return;
    try {
      if (!login.isEnabled) return;
      final exe = Platform.resolvedExecutable;
      if (login.executablePath?.toLowerCase() != exe.toLowerCase()) {
        login
          ..setProgram(exe, const [])
          ..enable();
      }
    } on Object {
      // Registry not readable; left as it is.
    }
  }

  bool get _startupOn {
    try {
      return _login?.isEnabled ?? false;
    } on Object {
      return false;
    }
  }

  /// Brings the window to the front, restoring it if minimised.
  void show() {
    try {
      final w = WindowManager.instance.getCurrent();
      if (w == null) return;
      if (w.isMinimized) w.restore();
      w
        ..show()
        ..focus();
    } on Object {
      // No native window (tests); nothing to bring forward.
    }
  }

  /// The window, with Quick capture open over it.
  void capture() {
    show();
    current().openQuickCapture();
  }

  /// The inbox, oldest note open, as the start screen's Process inbox.
  void processInbox() {
    show();
    final state = current();
    final inbox = state.vault.inbox();
    state.select(Section.inbox);
    if (inbox.isNotEmpty) state.open(inbox.first.id);
  }

  /// The window, with note [id] open (asking first about unsaved text, as
  /// any other way of opening a note does).
  void openNote(String id) {
    show();
    current().open(id);
  }

  /// Switches to the slipbox in [path]; a failure shows as the app's
  /// notice banner.
  void openSlipbox(String path) {
    show();
    final state = current();
    final hub = state.slipboxes;
    if (hub == null) return;
    state.runGuarded(() async {
      final error = await hub.open(path);
      if (error != null) current().showNotice(error);
    });
  }

  /// Turns starting with Windows on or off.
  void toggleStartup() {
    final login = _login;
    if (login == null) return;
    try {
      if (login.isEnabled) {
        login.disable();
      } else {
        login
          ..setProgram(Platform.resolvedExecutable, const [])
          ..enable();
      }
    } on Object {
      // Registry not writable; the tick shows the real state next time.
    }
    _shownMenu = null; // the tick changed
    refresh();
  }

  /// Closes the app, asking first when there is unsaved text (the window
  /// comes forward so the question can be seen).
  void quit() {
    show();
    current().runGuarded(() {
      try {
        WindowManager.instance.getCurrent()?.close();
      } on Object {
        // No native window (tests).
      }
    });
  }

  /// Keeps the tray current: menu (inbox count, shortcut, recent notes,
  /// favourites, slipboxes), and the theme and icon when the look changes.
  /// Cheap when nothing it shows has changed.
  Future<void> refresh() async {
    try {
      if (_shownLook != Palette.version) {
        _shownLook = Palette.version;
        await _sendLook();
        await _channel.invokeMethod<void>('setIcon', {
          'size': _iconPx,
          'rgba': await themedIconRgba(_iconPx),
        });
      }
      final model = TrayMenuModel.of(
        current(),
        startup: _login != null,
        startupOn: _startupOn,
      );
      final key = model.key;
      if (key == _shownMenu) return;
      _shownMenu = key;
      _model = model;
      await _channel.invokeMethod<void>('setMenu', {
        'items': [for (final i in model.items) i.toMap()],
      });
    } on MissingPluginException {
      // No native side (tests).
    } on PlatformException {
      _shownMenu = null; // the next change tries again
    }
  }

  Future<void> _sendLook() => _channel.invokeMethod<void>('setTheme', {
    'background': Palette.raised.toARGB32(),
    'text': Palette.text.toARGB32(),
    'muted': Palette.muted.toARGB32(),
    // An accent tint: the theme's own hover wash is too faint to find on a
    // small menu (it vanishes on Terminal's near-black).
    'hover': Color.alphaBlend(
      Palette.accent.withValues(alpha: 0.22),
      Palette.raised,
    ).toARGB32(),
    'accent': Palette.accent.toARGB32(),
    'border': Palette.border.toARGB32(),
    'font': Fonts.interface,
  });

  /// Removes the icon (the app is closing).
  void dispose() {
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod<void>('hide').catchError((Object _) {});
  }
}

/// One row of the tray menu, as the native side draws it.
class TrayItem {
  const TrayItem(
    this.label, {
    this.id = 0,
    this.shortcut = '',
    this.enabled = true,
    this.checked = false,
    this.radio = false,
    this.children = const [],
  }) : separator = false;

  const TrayItem.separator()
    : label = '',
      id = 0,
      shortcut = '',
      enabled = false,
      checked = false,
      radio = false,
      separator = true,
      children = const [];

  final String label;
  final int id;
  final String shortcut;
  final bool enabled;
  final bool checked;
  final bool radio;
  final bool separator;
  final List<TrayItem> children;

  Map<String, Object> toMap() => {
    'id': id,
    'label': label,
    'shortcut': shortcut,
    'enabled': enabled,
    'checked': checked,
    'radio': radio,
    'separator': separator,
    'children': [for (final c in children) c.toMap()],
  };

  /// For tests and the change key.
  @override
  String toString() => separator
      ? '---'
      : '$id:$label${shortcut.isEmpty ? '' : '[$shortcut]'}'
            '${checked ? '*' : ''}${enabled ? '' : '(off)'}'
            '${children.isEmpty ? '' : '{${children.join(',')}}'}';
}

/// What the tray menu shows, worked out from the app state without any
/// native calls, so it can be tested.
class TrayMenuModel {
  TrayMenuModel({
    required this.captureLabel,
    required this.captureShortcut,
    required this.inboxLabel,
    required this.recent,
    required this.favourites,
    required this.slipboxes,
    this.startup = false,
    this.startupOn = false,
  });

  factory TrayMenuModel.of(
    AppState state, {
    bool startup = false,
    bool startupOn = false,
  }) {
    final n = state.vault.inbox().length;
    final hub = state.slipboxes;
    final open = hub?.current;
    String same(String p) => p.replaceAll('\\', '/').toLowerCase();
    return TrayMenuModel(
      captureLabel: 'Quick capture',
      captureShortcut: Hotkeys.of(HotkeyAction.quickCapture).isEmpty
          ? ''
          : Hotkeys.label(HotkeyAction.quickCapture),
      inboxLabel: n == 0 ? 'Process inbox' : 'Process inbox ($n)',
      recent: [
        for (final note in state.recent.take(AppTray.listLimit))
          (note.id, menuLabel(note.label)),
      ],
      favourites: [
        for (final note in state.favourites.take(AppTray.listLimit))
          (note.id, menuLabel(note.label)),
      ],
      slipboxes: [
        if (hub != null && hub.paths.length > 1)
          for (final p in hub.paths)
            (p, menuLabel(fileName(p)), open != null && same(p) == same(open)),
      ],
      startup: startup,
      startupOn: startupOn,
    );
  }

  final String captureLabel;
  final String captureShortcut;
  final String inboxLabel;

  /// (note id, label), most recent first.
  final List<(String, String)> recent;

  /// (note id, label).
  final List<(String, String)> favourites;

  /// (folder, label, is the open one). Empty when only one is known, since
  /// there is nothing to switch to.
  final List<(String, String, bool)> slipboxes;

  /// Whether Launch at startup is offered, and whether it is on.
  final bool startup;
  final bool startupOn;

  // Menu ids: fixed commands, then a block per list (recent 100+, favourites
  // 200+, slipboxes 300+), so a click maps back without native state.
  static const captureId = 1;
  static const inboxId = 2;
  static const openId = 3;
  static const startupId = 4;
  static const quitId = 5;
  static const _recentBase = 100;
  static const _favouriteBase = 200;
  static const _slipboxBase = 300;

  /// The note a recent or favourite item opens.
  String? noteFor(int id) {
    if (id >= _recentBase && id < _recentBase + recent.length) {
      return recent[id - _recentBase].$1;
    }
    if (id >= _favouriteBase && id < _favouriteBase + favourites.length) {
      return favourites[id - _favouriteBase].$1;
    }
    return null;
  }

  /// The slipbox folder a Slipbox item switches to (not the open one).
  String? slipboxFor(int id) {
    final i = id - _slipboxBase;
    if (i < 0 || i >= slipboxes.length || slipboxes[i].$3) return null;
    return slipboxes[i].$1;
  }

  /// The whole menu, top to bottom.
  List<TrayItem> get items => [
    TrayItem(captureLabel, id: captureId, shortcut: captureShortcut),
    TrayItem(inboxLabel, id: inboxId),
    const TrayItem.separator(),
    TrayItem(
      'Recent notes',
      children: recent.isEmpty
          ? const [TrayItem('No notes opened yet', enabled: false)]
          : [
              for (var i = 0; i < recent.length; i++)
                TrayItem(recent[i].$2, id: _recentBase + i),
            ],
    ),
    TrayItem(
      'Favourites',
      children: favourites.isEmpty
          ? const [TrayItem('No favourites yet', enabled: false)]
          : [
              for (var i = 0; i < favourites.length; i++)
                TrayItem(favourites[i].$2, id: _favouriteBase + i),
            ],
    ),
    TrayItem(
      'Slipbox',
      children: slipboxes.isEmpty
          ? const [TrayItem('This slipbox only', enabled: false)]
          : [
              for (var i = 0; i < slipboxes.length; i++)
                TrayItem(
                  slipboxes[i].$2,
                  id: _slipboxBase + i,
                  checked: slipboxes[i].$3,
                  radio: true,
                ),
            ],
    ),
    const TrayItem.separator(),
    TrayItem('Open $appName', id: openId),
    if (startup)
      TrayItem('Launch at startup', id: startupId, checked: startupOn),
    const TrayItem.separator(),
    TrayItem('Quit $appName', id: quitId),
  ];

  /// Changes whenever anything shown changes.
  String get key => items.join('\n');

  /// A note title as a menu item: one line, at most [max] characters. The
  /// menu draws labels as plain text, so `&` needs no escaping.
  static String menuLabel(String text, {int max = 48}) {
    var s = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > max) s = '${s.substring(0, max - 1).trimRight()}...';
    return s;
  }
}

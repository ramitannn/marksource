import 'dart:convert' show base64Encode;
import 'dart:io' show Platform;

import 'package:marksource/app_state.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/look/brand.dart';
import 'package:marksource/ui/look/format.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:window_manager/window_manager.dart' show WindowManager;

/// The icon in the Windows notification area (system tray). Click it for
/// Quick capture; double-click to bring the window up; right-click for the
/// menu: Quick capture, Process inbox (with its count), Recent notes,
/// Favourites, Slipbox (switch), Open, Launch at startup, Quit.
///
/// Windows draws the menu, so it follows the system's dark or light look,
/// not the app theme. It cannot show item icons at a normal size (nativeapi
/// draws them 32 px) or shortcut keys, so shortcuts go in the label after a
/// tab, which Windows right-aligns.
///
/// Lives as long as the app, across slipbox switches: every action asks
/// [current] for the open slipbox at the moment it runs. Native calls are
/// guarded, since they throw where the native library is missing (tests).
class AppTray {
  AppTray._(this._icon, this.current);

  final native.TrayIcon _icon;
  final AppState Function() current;

  native.MenuItem? _capture;
  native.MenuItem? _inbox;
  native.MenuItem? _startup;
  native.Menu? _recentMenu;
  native.Menu? _favouritesMenu;
  native.Menu? _slipboxMenu;
  native.LaunchAtLogin? _login;

  /// Items of the submenus, kept so their click listeners stay alive.
  final _dynamic = <native.MenuItem>[];

  /// What the menu last showed; the menu is rebuilt only when it changes.
  String? _shown;

  /// How many recent notes and favourites the submenus list.
  static const listLimit = 10;

  /// Shows the tray icon, or returns null where trays are unsupported or
  /// the native library is unavailable.
  static Future<AppTray?> start(AppState Function() current) async {
    try {
      if (!native.TrayManager.instance.isSupported()) return null;
      final icon = native.TrayIcon.create();
      if (icon == null) return null;
      final png = await brandIconPng(32);
      icon
        ..icon = native.Image.fromBase64(base64Encode(png))
        ..setTooltip('$appName: click to capture a thought');
      final tray = AppTray._(icon, current).._build();
      icon
        ..setContextMenuTrigger(native.ContextMenuTrigger.rightClicked)
        ..addListener((e) {
          switch (e) {
            case native.TrayIconClickedEvent():
              tray.capture();
            case native.TrayIconDoubleClickedEvent():
              tray.show();
            case native.TrayIconRightClickedEvent():
              break;
          }
        })
        ..setVisible(true);
      tray.refresh();
      return tray;
    } on Object {
      return null;
    }
  }

  static native.MenuItem? _item(
    native.Menu? menu,
    String label,
    void Function()? run, {
    native.MenuItemType type = native.MenuItemType.normal,
    native.Menu? submenu,
    bool checked = false,
  }) {
    final i = native.MenuItem.createWithLabelAndType(label, type);
    if (i == null) return null;
    if (submenu != null) i.submenu = submenu;
    if (checked) i.state = native.MenuItemState.checked;
    if (run == null) {
      if (submenu == null) i.isEnabled = false;
    } else {
      i.addListener((e) {
        if (e is native.MenuItemClickedEvent) run();
      });
    }
    menu?.addItem(i);
    return i;
  }

  void _build() {
    final menu = native.Menu.create();
    _recentMenu = native.Menu.create();
    _favouritesMenu = native.Menu.create();
    _slipboxMenu = native.Menu.create();
    _capture = _item(menu, 'Quick capture', capture);
    _inbox = _item(menu, 'Process inbox', processInbox);
    menu?.addSeparator();
    _item(menu, 'Recent notes', null, submenu: _recentMenu);
    _item(menu, 'Favourites', null, submenu: _favouritesMenu);
    _item(menu, 'Slipbox', null, submenu: _slipboxMenu);
    menu?.addSeparator();
    _item(menu, 'Open $appName', show);
    if (native.LaunchAtLogin.isSupported()) {
      _login = native.LaunchAtLogin.createWithIdAndDisplayName(
        appName,
        appName,
      );
      _keepStartupCurrent();
      _startup = _item(
        menu,
        'Launch at startup',
        toggleStartup,
        type: native.MenuItemType.checkbox,
        checked: _login?.isEnabled ?? false,
      );
    }
    menu?.addSeparator();
    _item(menu, 'Quit $appName', quit);
    _icon.setContextMenu(menu);
  }

  /// A startup entry made by an older copy (the folder was moved, or a
  /// new release unzipped elsewhere) is pointed at this one.
  void _keepStartupCurrent() {
    final login = _login;
    if (login == null || !login.isEnabled) return;
    final exe = Platform.resolvedExecutable;
    if (login.executablePath?.toLowerCase() != exe.toLowerCase()) {
      login
        ..setProgram(exe, const [])
        ..enable();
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
      _startup?.state = login.isEnabled
          ? native.MenuItemState.checked
          : native.MenuItemState.unchecked;
    } on Object {
      // Registry not writable; the tick shows the real state next time.
    }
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

  /// Keeps the menu current: inbox count, shortcut, recent notes,
  /// favourites and slipboxes. Cheap when nothing it shows has changed.
  void refresh() {
    final state = current();
    final model = TrayMenuModel.of(state);
    final key = model.key;
    if (key == _shown) return;
    _shown = key;
    try {
      _capture?.label = model.captureLabel;
      _inbox?.label = model.inboxLabel;
      _dynamic.clear();
      _fill(_recentMenu, model.recent, 'No notes opened yet');
      _fill(_favouritesMenu, model.favourites, 'No favourites yet');
      final slipboxes = _slipboxMenu;
      slipboxes?.clear();
      if (model.slipboxes.isEmpty) {
        _keep(_item(slipboxes, 'This slipbox only', null));
      }
      for (final (path, label, open) in model.slipboxes) {
        _keep(
          _item(
            slipboxes,
            label,
            open ? null : () => openSlipbox(path),
            type: native.MenuItemType.radio,
            checked: open,
          ),
        );
      }
    } on Object {
      // Menu gone; the next change tries again.
      _shown = null;
    }
  }

  void _fill(native.Menu? menu, List<(String, String)> notes, String empty) {
    menu?.clear();
    if (notes.isEmpty) _keep(_item(menu, empty, null));
    for (final (id, label) in notes) {
      _keep(_item(menu, label, () => openNote(id)));
    }
  }

  void _keep(native.MenuItem? i) {
    if (i != null) _dynamic.add(i);
  }

  /// Removes the icon (the app is closing).
  void dispose() {
    try {
      _icon
        ..setVisible(false)
        ..dispose();
    } on Object {
      // Already gone with the process.
    }
  }
}

/// What the tray menu shows, worked out from the app state without any
/// native calls, so it can be tested.
class TrayMenuModel {
  TrayMenuModel({
    required this.captureLabel,
    required this.inboxLabel,
    required this.recent,
    required this.favourites,
    required this.slipboxes,
  });

  factory TrayMenuModel.of(AppState state) {
    final n = state.vault.inbox().length;
    final hub = state.slipboxes;
    final open = hub?.current;
    String same(String p) => p.replaceAll('\\', '/').toLowerCase();
    return TrayMenuModel(
      captureLabel: withShortcut('Quick capture', HotkeyAction.quickCapture),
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
    );
  }

  final String captureLabel;
  final String inboxLabel;

  /// (note id, label), most recent first.
  final List<(String, String)> recent;

  /// (note id, label).
  final List<(String, String)> favourites;

  /// (folder, label, is the open one). Empty when only one is known, since
  /// there is nothing to switch to.
  final List<(String, String, bool)> slipboxes;

  /// Changes whenever anything shown changes.
  String get key => [
    captureLabel,
    inboxLabel,
    for (final (id, l) in recent) '$id:$l',
    '|',
    for (final (id, l) in favourites) '$id:$l',
    '|',
    for (final (p, l, o) in slipboxes) '$p:$l:$o',
  ].join('\n');

  /// [label] followed by the action's shortcut after a tab, which Windows
  /// draws right-aligned; just [label] when the action has no key.
  static String withShortcut(String label, HotkeyAction action) {
    final keys = Hotkeys.of(action);
    return keys.isEmpty ? label : '$label\t${Hotkeys.label(action)}';
  }

  /// A note title as a menu item: one line, at most [max] characters, and
  /// `&` doubled, since Windows reads a single one as an access key.
  static String menuLabel(String text, {int max = 48}) {
    var s = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > max) s = '${s.substring(0, max - 1).trimRight()}...';
    return s.replaceAll('&', '&&');
  }
}

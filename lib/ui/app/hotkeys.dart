import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Where an action works: everywhere, or while writing.
enum HotkeyGroup {
  app('Anywhere'),
  writing('While writing');

  const HotkeyGroup(this.label);
  final String label;
}

/// Every shortcut the user can change (Settings > Hotkeys). The first
/// default is the one shown; the rest are extra keys for the same action
/// (numpad zoom). A changed shortcut replaces all of them.
enum HotkeyAction {
  quickCapture('Quick capture', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.keyN, control: true),
  ]),
  addReference('Add reference note', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true),
  ]),
  search('Search', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.keyK, control: true),
  ]),
  graph('Graph', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.keyG, control: true),
  ]),
  settings('Settings', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.comma, control: true),
  ]),
  toggleSidebar('Fold or open the sidebar', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.backslash, control: true),
  ]),
  editNote('Edit the open note', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.keyE, control: true),
  ]),
  inbox('Go to the inbox', HotkeyGroup.app, []),
  guide('Open the guide', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.f1),
  ]),
  zoomIn('Zoom in', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.equal, control: true),
    SingleActivator(LogicalKeyboardKey.equal, control: true, shift: true),
    SingleActivator(LogicalKeyboardKey.numpadAdd, control: true),
  ]),
  zoomOut('Zoom out', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.minus, control: true),
    SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true),
  ]),
  zoomReset('Reset zoom', HotkeyGroup.app, [
    SingleActivator(LogicalKeyboardKey.digit0, control: true),
  ]),
  save('Save the note being edited', HotkeyGroup.writing, [
    SingleActivator(LogicalKeyboardKey.keyS, control: true),
  ]),
  saveCapture(
    'Save to the inbox (Capture, literature note)',
    HotkeyGroup.writing,
    [SingleActivator(LogicalKeyboardKey.enter, control: true)],
  ),
  toggleSource('Switch between Live and Markdown source', HotkeyGroup.writing, [
    SingleActivator(LogicalKeyboardKey.slash, control: true),
  ]),
  bold('Bold', HotkeyGroup.writing, [
    SingleActivator(LogicalKeyboardKey.keyB, control: true),
  ]),
  italic('Italic', HotkeyGroup.writing, [
    SingleActivator(LogicalKeyboardKey.keyI, control: true),
  ]);

  const HotkeyAction(this.label, this.group, this.defaults);

  final String label;
  final HotkeyGroup group;
  final List<SingleActivator> defaults;
}

/// Keys that are part of how the editors work, listed but not changeable.
const fixedHotkeys = [
  ('Esc', 'Cancel an edit, close a popup, finish a live paragraph'),
  ('/', 'Insert menu while writing: headings, lists, tables, math'),
  ('Tab', 'Next table cell (Shift+Tab: previous)'),
  ('Up / Down', 'Move between paragraphs in Live'),
];

/// The shortcuts in use: the user's changes over the defaults. Applied by
/// `MarksourceApp` from `AppState.hotkeys`, like the theme, and read at build
/// time by every `CallbackShortcuts` and every hint that names a key.
abstract final class Hotkeys {
  /// Action name -> encoded shortcut ('' = none). Missing = default.
  static Map<String, String> _custom = const {};

  static void apply(Map<String, String> custom) => _custom = Map.of(custom);

  static List<SingleActivator> of(HotkeyAction a) {
    final c = _custom[a.name];
    if (c == null) return a.defaults;
    if (c.isEmpty) return const [];
    final s = decode(c);
    return s == null ? a.defaults : [s];
  }

  static bool isCustom(HotkeyAction a) => _custom.containsKey(a.name);

  /// "Ctrl+Shift+N", or "None".
  static String label(HotkeyAction a) {
    final keys = of(a);
    return keys.isEmpty ? 'None' : describe(keys.first);
  }

  /// " (Ctrl+N)" for a tooltip, or nothing when the action has no key.
  static String hint(HotkeyAction a) {
    final keys = of(a);
    return keys.isEmpty ? '' : ' (${describe(keys.first)})';
  }

  /// Bindings for a [CallbackShortcuts]: each key of each action.
  static Map<ShortcutActivator, VoidCallback> bindings(
    Map<HotkeyAction, VoidCallback> actions,
  ) => {
    for (final MapEntry(:key, :value) in actions.entries)
      for (final s in of(key)) s: value,
  };

  static String describe(SingleActivator s) => [
    if (s.control) 'Ctrl',
    if (s.alt) 'Alt',
    if (s.shift) 'Shift',
    if (s.meta) 'Win',
    _keyName(s.trigger),
  ].join('+');

  static String _keyName(LogicalKeyboardKey k) {
    if (k == LogicalKeyboardKey.numpadAdd) return 'Num +';
    if (k == LogicalKeyboardKey.numpadSubtract) return 'Num -';
    if (k == LogicalKeyboardKey.space) return 'Space';
    final label = k.keyLabel;
    return label.isEmpty ? (k.debugName ?? '?') : label;
  }

  /// `ctrl+shift+keyId`, the stored form.
  static String encode(SingleActivator s) => [
    if (s.control) 'ctrl',
    if (s.alt) 'alt',
    if (s.shift) 'shift',
    if (s.meta) 'meta',
    '${s.trigger.keyId}',
  ].join('+');

  static SingleActivator? decode(String text) {
    final parts = text.split('+');
    final id = int.tryParse(parts.last);
    if (id == null) return null;
    final key = LogicalKeyboardKey.findKeyByKeyId(id) ?? LogicalKeyboardKey(id);
    final mods = parts.sublist(0, parts.length - 1).toSet();
    return SingleActivator(
      key,
      control: mods.contains('ctrl'),
      alt: mods.contains('alt'),
      shift: mods.contains('shift'),
      meta: mods.contains('meta'),
    );
  }

  static final _modifierKeys = {
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  static bool isModifier(LogicalKeyboardKey k) => _modifierKeys.contains(k);

  static final _functionKeys = {
    LogicalKeyboardKey.f1,
    LogicalKeyboardKey.f2,
    LogicalKeyboardKey.f3,
    LogicalKeyboardKey.f4,
    LogicalKeyboardKey.f5,
    LogicalKeyboardKey.f6,
    LogicalKeyboardKey.f7,
    LogicalKeyboardKey.f8,
    LogicalKeyboardKey.f9,
    LogicalKeyboardKey.f10,
    LogicalKeyboardKey.f11,
    LogicalKeyboardKey.f12,
  };

  /// Text editing keys every field relies on.
  static final _reserved = {
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.keyV,
    LogicalKeyboardKey.keyX,
    LogicalKeyboardKey.keyY,
    LogicalKeyboardKey.keyZ,
  };

  /// Why [s] cannot be a shortcut, or null if it can. Without Ctrl or Alt
  /// it would fire while typing (F1 to F12 excepted); Ctrl+A/C/V/X/Y/Z are
  /// copy, paste and undo in every text field.
  static String? problem(SingleActivator s) {
    if (_functionKeys.contains(s.trigger)) return null;
    if (!s.control && !s.alt) {
      return 'Add Ctrl or Alt: a key on its own would fire while you type.';
    }
    if (s.control && !s.alt && !s.shift && _reserved.contains(s.trigger)) {
      return '${describe(s)} is for selecting, copying, pasting and undo.';
    }
    return null;
  }

  /// The action other than [except] that already uses [s], if any.
  static HotkeyAction? usedBy(SingleActivator s, {HotkeyAction? except}) {
    for (final a in HotkeyAction.values) {
      if (a == except) continue;
      if (of(a).any((k) => encode(k) == encode(s))) return a;
    }
    return null;
  }
}

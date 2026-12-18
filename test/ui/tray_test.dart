import 'package:flutter_test/flutter_test.dart';

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/shell/hotkeys.dart';
import 'package:marksource/ui/shell/tray.dart';

class _Hub implements SlipboxHub {
  _Hub(this.paths, this.current);

  @override
  final List<String> paths;

  @override
  final String? current;

  @override
  String get defaultParent => 'C:/Slipboxes';

  @override
  Future<String?> open(String path) async => null;

  @override
  Future<String?> create(String name, {String? parent}) async => null;

  @override
  void forget(String path) {}
}

void main() {
  test('tray menu lists inbox count, recent, favourites and slipboxes', () {
    final vault = Vault();
    final a = vault.capture('First thought');
    vault.capture('Second & third');
    final state = AppState(vault)
      ..open(a.id)
      ..toggleFavourite(a.id)
      ..slipboxes = _Hub([
        r'C:\Users\me\Documents\Slipboxes\Slipbox',
        r'C:\Users\me\Documents\Slipboxes\Work',
      ], r'c:\users\me\documents\slipboxes\work');

    final m = TrayMenuModel.of(state);
    expect(m.inboxLabel, 'Process inbox (2)');
    expect(m.captureLabel, 'Quick capture');
    expect(m.captureShortcut, Hotkeys.label(HotkeyAction.quickCapture));
    expect(m.recent, [(a.id, 'First thought')]);
    expect(m.favourites, [(a.id, 'First thought')]);
    expect(m.slipboxes.map((s) => (s.$2, s.$3)), [
      ('Slipbox', false),
      ('Work', true),
    ]);

    // Nothing to switch to with one slipbox.
    state.slipboxes = _Hub([r'C:\Slipboxes\Slipbox'], r'C:\Slipboxes\Slipbox');
    expect(TrayMenuModel.of(state).slipboxes, isEmpty);
  });

  test('key changes only when something shown changes', () {
    final vault = Vault();
    final state = AppState(vault);
    final before = TrayMenuModel.of(state).key;
    expect(TrayMenuModel.of(state).key, before);
    vault.capture('New');
    expect(TrayMenuModel.of(state).key, isNot(before));
  });

  test('menu ids map back to the note or slipbox they open', () {
    final vault = Vault();
    final a = vault.capture('Alpha');
    final b = vault.capture('Beta');
    final state = AppState(vault)
      ..open(a.id)
      ..open(b.id)
      ..toggleFavourite(a.id)
      ..slipboxes = _Hub([r'C:\S\One', r'C:\S\Two'], r'C:\S\Two');
    final m = TrayMenuModel.of(state, startup: true, startupOn: true);
    final recent = m.items.firstWhere((i) => i.label == 'Recent notes');
    expect(m.noteFor(recent.children.first.id), b.id, reason: 'newest first');
    final fav = m.items.firstWhere((i) => i.label == 'Favourites');
    expect(m.noteFor(fav.children.single.id), a.id);
    final boxes = m.items.firstWhere((i) => i.label == 'Slipbox').children;
    expect(m.slipboxFor(boxes[0].id), r'C:\S\One');
    expect(m.slipboxFor(boxes[1].id), isNull, reason: 'already open');
    expect(boxes[1].checked, isTrue);
    final startup = m.items.firstWhere((i) => i.id == TrayMenuModel.startupId);
    expect(startup.checked, isTrue);
    expect(m.items.last.id, TrayMenuModel.quitId);
    // Without startup support there is no such row.
    expect(
      TrayMenuModel.of(state).items.any((i) => i.id == TrayMenuModel.startupId),
      isFalse,
    );
    // Empty lists show one greyed row.
    final empty = TrayMenuModel.of(AppState(Vault()));
    final none = empty.items.firstWhere((i) => i.label == 'Favourites');
    expect(none.children.single.enabled, isFalse);
  });

  test('menu labels are one line and short; & stays as typed', () {
    expect(TrayMenuModel.menuLabel('Salt & pepper'), 'Salt & pepper');
    expect(TrayMenuModel.menuLabel('a\n\tb'), 'a b');
    final long = TrayMenuModel.menuLabel('x' * 80);
    expect(long.length, 48 - 1 + 3);
    expect(long.endsWith('...'), isTrue);
  });
}

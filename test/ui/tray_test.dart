import 'package:flutter_test/flutter_test.dart';

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/app/hotkeys.dart';
import 'package:marksource/ui/app/tray.dart';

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
    expect(
      m.captureLabel,
      'Quick capture\t${Hotkeys.label(HotkeyAction.quickCapture)}',
    );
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

  test('menu labels are one line, short, with & escaped', () {
    expect(TrayMenuModel.menuLabel('Salt & pepper'), 'Salt && pepper');
    expect(TrayMenuModel.menuLabel('a\n\tb'), 'a b');
    final long = TrayMenuModel.menuLabel('x' * 80);
    expect(long.length, 48 - 1 + 3);
    expect(long.endsWith('...'), isTrue);
  });
}

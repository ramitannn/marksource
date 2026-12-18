import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/editor/line_numbers.dart';
import 'package:material_ui/material_ui.dart';

Finder _number(int n) => find.byKey(ValueKey('line-number-$n'));

Future<AppState> _capture(WidgetTester tester, String text) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(Vault())..captureDraft = text;
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

/// A note open for editing: Capture's Live view has no numbers.
Future<AppState> _editing(WidgetTester tester, String text) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final vault = Vault();
  final note = vault.capture(text);
  final state = AppState(vault)
    ..select(Section.inbox)
    ..open(note.id);
  await tester.pumpWidget(MarksourceApp(state: state));
  state.startEdit();
  await tester.pumpAndSettle();
  return state;
}

void main() {
  test('paragraphs start on the lines Source view shows', () {
    expect(blockStartLines(['# Title', 'one\ntwo', 'three']), [1, 3, 6]);
    expect(blockStartLines([]), isEmpty);
  });

  testWidgets('Live numbers each paragraph by its first line, and every '
      'line of the paragraph being typed in', (tester) async {
    await _editing(tester, '# Volume\n\nMethods\nRectangular\n\nLet R');
    expect(_number(1), findsOneWidget);
    expect(_number(3), findsOneWidget);
    expect(_number(4), findsNothing, reason: 'inside a rendered paragraph');
    expect(_number(6), findsOneWidget);

    await tester.tap(find.byKey(const Key('live-block-1')));
    await tester.pumpAndSettle();
    expect(_number(3), findsOneWidget);
    expect(_number(4), findsOneWidget, reason: 'each line while typing');
    expect(
      tester.getTopLeft(_number(4)).dy,
      greaterThan(tester.getTopLeft(_number(3)).dy),
    );
    // Level with its line of text.
    final field = find.byKey(const Key('live-block-input'));
    expect(
      (tester.getCenter(_number(3)).dy - tester.getTopLeft(field).dy).abs(),
      lessThan(20),
    );
  });

  testWidgets('Source numbers every line, following new lines as typed', (
    tester,
  ) async {
    await _capture(tester, 'a');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final body = find.byKey(const Key('capture-body'));
    expect(body, findsOneWidget, reason: 'Source view');
    await tester.enterText(body, 'one\ntwo\n\nfour');
    await tester.pumpAndSettle();
    for (final n in [1, 2, 3, 4]) {
      expect(_number(n), findsOneWidget);
    }
    expect(_number(5), findsNothing);
  });

  testWidgets('Capture Live has none: a quick thought needs no line 1', (
    tester,
  ) async {
    final state = await _capture(tester, 'one\n\ntwo');
    expect(state.lineNumbers, isTrue);
    expect(_number(1), findsNothing);
  });

  testWidgets('Settings switch turns them off everywhere', (tester) async {
    final state = await _editing(tester, 'one\n\ntwo');
    expect(_number(1), findsOneWidget);
    state.setLineNumbers(false);
    await tester.pumpAndSettle();
    expect(_number(1), findsNothing);
    expect(state.settingsToJson()['lineNumbers'], isFalse);
  });
}

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

Finder get _input => find.byKey(const Key('live-block-input'));

TextEditingController _block(WidgetTester tester) =>
    tester.widget<TextField>(_input).controller!;

Future<void> _write(WidgetTester tester, String text) async {
  await tester.enterText(_input, text);
  await tester.pumpAndSettle();
}

Iterable<String> _menuNames(WidgetTester tester) => find
    .byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('slash-') &&
          (w.key! as ValueKey<String>).value != 'slash-menu',
    )
    .evaluate()
    .map((e) => (e.widget.key! as ValueKey<String>).value.substring(6));

void main() {
  testWidgets('slash menu: symbols only in a formula, table commands only '
      'in a table', (tester) async {
    await _pump(tester, AppState(Vault()));
    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();

    // Outside a formula: inserts, no symbols; no row commands outside a
    // table (a query matching nothing shows no menu).
    await _write(tester, '/tab');
    expect(_menuNames(tester), contains('table'));
    await _write(tester, '/alp');
    expect(find.byKey(const Key('slash-menu')), findsNothing);
    await _write(tester, '/deleter');
    expect(find.byKey(const Key('slash-menu')), findsNothing);

    // Inside a $$ block: symbols only.
    await _write(tester, r'$$ \int /fr');
    expect(_menuNames(tester), contains('fraction'));
    await _write(tester, r'$$ \int /fig');
    expect(find.byKey(const Key('slash-menu')), findsNothing);

    await _write(tester, r'Cost $/al');
    expect(_menuNames(tester), contains('alpha'));
  });

  testWidgets('tables: /table opens a grid; Tab, Enter, rows, Markdown', (
    tester,
  ) async {
    final state = AppState(Vault());
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();

    // Inserted beside text: the text stays a paragraph, the table gets its
    // own and opens as a grid with the first heading selected.
    await _write(tester, 'Results /tab');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-grid')), findsOneWidget);
    expect(find.text('Results'), findsOneWidget);
    TextEditingController cell(int r, int c) => tester
        .widget<TextField>(find.byKey(Key('table-cell-$r-$c')))
        .controller!;
    expect(cell(0, 0).selection.textInside(cell(0, 0).text), 'Column 1');
    // Guides: column letters and row numbers.
    expect(find.text('A'), findsOneWidget);
    expect(find.text('H'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    // Type over the heading; Tab selects the next cell.
    await tester.enterText(find.byKey(const Key('table-cell-0-0')), 'Name');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(cell(0, 1).selection.textInside(cell(0, 1).text), 'Column 2');

    // Enter goes down a row; at the bottom it adds one.
    await tester.tap(find.byKey(const Key('table-cell-2-0')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('table-cell-2-0')), 'x | y');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-cell-3-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('table-add-column')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-cell-0-3')), findsOneWidget);
    await tester.tap(find.byKey(const Key('table-delete-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-cell-3-0')), findsNothing);

    // The Markdown is kept in step; a | in a cell is escaped.
    // The new column went in right of the cell in use.
    expect(state.captureDraft, contains('| Name | Column 4 | Column 2 |'));
    expect(state.captureDraft, contains(r'| x \| y |'));

    // "Markdown" shows the text; Esc renders a real table.
    await tester.tap(find.byKey(const Key('table-raw')));
    await tester.pumpAndSettle();
    expect(_block(tester).text, startsWith('| Name |'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-grid')), findsNothing);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
  });

  testWidgets('Live: drag selects rendered text to copy; a click still edits', (
    tester,
  ) async {
    final vault = Vault();
    final f = vault.capture('First paragraph here.\n\nSecond one there.');
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(f.id);
    await _pump(tester, state);
    state.startEdit();
    await tester.pumpAndSettle();
    // Leave the paragraph the editor opened on.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_input, findsNothing);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    final first = find.byKey(const Key('live-block-0'));
    final second = find.byKey(const Key('live-block-1'));
    final drag = await tester.startGesture(
      tester.getTopLeft(first) + const Offset(2, 8),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await drag.moveTo(tester.getCenter(second));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(_input, findsNothing, reason: 'a drag does not start editing');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(copied, contains('First paragraph here.'));

    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(_block(tester).text, 'Second one there.');
  });

  testWidgets('half-typed LaTeX shows faint in the preview, never red', (
    tester,
  ) async {
    await _pump(tester, AppState(Vault()));
    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();
    const target = r'$$ \frac{1}{2} $$';
    for (var i = 1; i <= target.length; i++) {
      await tester.enterText(_input, target.substring(0, i));
      await tester.pump();
      final red = find.byWidgetPredicate(
        (w) => w is Text && w.style?.color == Palette.danger,
      );
      expect(red, findsNothing, reason: target.substring(0, i));
    }
  });
}

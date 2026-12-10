import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/md_table.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const table = '| A | B |\n| --- | --- |\n| 1 | 2 |';

  test('deleteTable removes the whole table, one blank line left', () {
    const text = 'Before\n\n$table\n\nAfter';
    final e = deleteTable(text, text.indexOf('1 |'))!;
    expect(e.text, 'Before\n\nAfter');
    expect(e.caret, 'Before'.length);
    expect(deleteTable(table, 3)!.text, '');
    expect(deleteTable('No table here', 2), isNull);
  });

  test('a table of default headers and empty cells counts as blank', () {
    expect(tableIsBlank(tableTemplate()), isTrue);
    expect(tableIsBlank(table), isFalse);
  });

  Future<AppState> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(Vault());
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      'Results /tab',
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-grid')), findsOneWidget);
    return state;
  }

  testWidgets('Delete table removes a blank table at once', (tester) async {
    final state = await start(tester);
    await tester.tap(find.byKey(const Key('table-delete-table')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete-table-dialog')), findsNothing);
    expect(find.byKey(const Key('table-grid')), findsNothing);
    expect(state.captureDraft, 'Results');
  });

  testWidgets('a table holding something asks first; Cancel keeps it', (
    tester,
  ) async {
    final state = await start(tester);
    await tester.enterText(find.byKey(const Key('table-cell-2-0')), 'kept');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-delete-table')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete-table-dialog')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(state.captureDraft, contains('kept'));

    await tester.tap(find.byKey(const Key('table-delete-table')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-table-ok')));
    await tester.pumpAndSettle();
    expect(state.captureDraft, 'Results');
  });
}

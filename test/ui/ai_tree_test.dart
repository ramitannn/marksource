import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('AI slipbox tree: drag into folders, subfolders, fold', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(Vault())..select(Section.ai);
    final e = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Keying',
      hook: 'Pulling a matte',
    );
    state.ai.createFolder('VFX');
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();

    // New subfolder from the folder menu.
    await tester.tap(find.byKey(const Key('ai-folder-more-VFX')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-folder-new-VFX')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('folder-name')), 'Comp');
    await tester.tap(find.byKey(const Key('folder-name-ok')));
    await tester.pumpAndSettle();
    expect(state.ai.folders, contains('VFX/Comp'));

    // Drag the entry onto the subfolder.
    final from = tester.getCenter(find.byKey(Key('ai-entry-${e.id}')));
    final to = tester.getCenter(find.byKey(const Key('ai-folder-VFX/Comp')));
    final g = await tester.startGesture(from);
    await g.moveBy(const Offset(0, 20));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    expect(find.byKey(const Key('ai-unfile')), findsOneWidget);
    // Nothing moved when the drag started: the folder is still there.
    expect(tester.getCenter(find.byKey(const Key('ai-folder-VFX/Comp'))), to);
    await g.up();
    await tester.pumpAndSettle();
    expect(state.ai.byId(e.id)!.folder, 'VFX/Comp');
    expect(find.byKey(const Key('ai-unfile')), findsNothing, reason: 'ended');

    // And back out through the drop zone.
    final g2 = await tester.startGesture(
      tester.getCenter(find.byKey(Key('ai-entry-${e.id}'))),
    );
    await g2.moveBy(const Offset(0, 20));
    await tester.pump();
    await g2.moveTo(tester.getCenter(find.byKey(const Key('ai-unfile'))));
    await tester.pump();
    await g2.up();
    await tester.pumpAndSettle();
    expect(state.ai.byId(e.id)!.folder, isNull);

    // Folding the parent hides its subfolder.
    await tester.tap(find.byKey(const Key('ai-folder-VFX')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-folder-VFX/Comp')), findsNothing);
    expect(
      find.byKey(Key('ai-entry-${e.id}')),
      findsOneWidget,
      reason: 'in no folder now, so folding VFX leaves it shown',
    );
  });
}

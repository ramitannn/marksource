import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

const _cite = Citation(
  author: 'Ahrens',
  title: 'Smart Notes',
  sourceType: 'book',
  citationKey: 'ahrens2017',
);

void main() {
  test('setLinkReason: required, and the app\'s own links are fixed', () {
    final v = Vault();
    final ref = v.addReference(_cite);
    final lit = v.addLiterature('Words.', referenceId: ref.id);
    final f = v.capture('Thought');
    v.link(f.id, lit.id, 'old reason');

    v.setLinkReason(f.id, lit.id, '  a better reason ');
    expect(v.outgoing(f.id).single.reason, 'a better reason');
    expect(
      () => v.setLinkReason(f.id, lit.id, ' '),
      throwsA(isA<VaultRuleError>()),
    );
    expect(
      () => v.setLinkReason(f.id, lit.id, 'Cites'),
      throwsA(isA<VaultRuleError>()),
      reason: 'reserved wording',
    );
    expect(
      () => v.setLinkReason(lit.id, ref.id, 'anything'),
      throwsA(isA<VaultRuleError>()),
      reason: 'cites is made by the app',
    );
    expect(v.literatureFor(ref.id), [lit]);
  });

  testWidgets('edit a link reason in place; cites shows a fixed label', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final v = Vault();
    final ref = v.addReference(_cite);
    final lit = v.addLiterature('Words.', referenceId: ref.id);
    final f = v.capture('Thought');
    v.link(f.id, lit.id, 'old reason');
    final state = AppState(v)
      ..select(Section.inbox)
      ..open(f.id)
      ..setLinksExpanded(true);
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('old reason')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('link-edit-${f.id}-${lit.id}')));
    await tester.pumpAndSettle();
    final field = find.byKey(Key('link-reason-edit-${f.id}-${lit.id}'));
    expect(field, findsOneWidget);

    // Esc cancels.
    await tester.enterText(field, 'not kept');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(v.outgoing(f.id).single.reason, 'old reason');

    // Empty is refused with the reason; Enter saves.
    await mouse.moveTo(tester.getCenter(find.text('old reason')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('link-edit-${f.id}-${lit.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(field, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Every link needs a reason'), findsOneWidget);
    await tester.enterText(field, 'It answers the question');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(v.outgoing(f.id).single.reason, 'It answers the question');
    expect(find.text('It answers the question'), findsOneWidget);

    // On the literature note, its cites link is a fixed label, no pencil.
    state.open(lit.id);
    await tester.pumpAndSettle();
    expect(
      find.byKey(Key('link-internal-${lit.id}-${ref.id}')),
      findsOneWidget,
    );
    expect(find.text('Cites this reference'), findsOneWidget);
    expect(find.byKey(Key('link-edit-${lit.id}-${ref.id}')), findsNothing);
  });
}

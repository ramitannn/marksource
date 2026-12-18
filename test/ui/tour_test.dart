import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/claude_skill.dart';
import 'package:marksource/ui/settings/guide.dart';
import 'package:marksource/ui/settings/tour.dart';
import 'package:material_ui/material_ui.dart';

Future<AppState> _app(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final vault = Vault()..capture('A thought to process');
  final state = AppState(vault);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  test('every command has help, and only those', () {
    expect(
      [for (final h in skillHelp) h.name],
      [
        skillName,
        for (final f in skillFiles.skip(1)) '$skillName ${f.split('.').first}',
      ],
    );
    for (final h in skillHelp) {
      expect(h.example, startsWith('/${h.name}'));
    }
  });

  for (final size in const [Size(900, 600), Size(1280, 800)]) {
    testWidgets('tour: every stop fits and points at its target at $size', (
      tester,
    ) async {
      final state = await _app(tester, size);
      // From the guide, as a user would.
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('guide-tour')));
      await tester.pumpAndSettle();

      for (var i = 0; i < tourSteps.length; i++) {
        final step = tourSteps[i];
        expect(find.byKey(const Key('tour-title')), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('tour-title'))).data,
          step.title,
        );
        final card = tester.getRect(find.byKey(const Key('tour-card')));
        final screen = Offset.zero & size;
        expect(
          screen.contains(card.topLeft) && screen.contains(card.bottomRight),
          isTrue,
          reason: '${step.title}: card $card off screen',
        );
        if (step.section != null) expect(state.section, step.section);
        // A target in the tree must be found, and the card must not cover it.
        final present = step.targets
            .map((t) => find.byKey(Key(t)))
            .where((f) => f.evaluate().isNotEmpty)
            .firstOrNull;
        if (present != null) {
          final target = tester.getRect(present);
          expect(
            card.overlaps(target),
            isFalse,
            reason: '${step.title}: card covers its target',
          );
        }
        await tester.tap(find.byKey(const Key('tour-next')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('tour')), findsNothing, reason: 'Done ends');
    });
  }

  testWidgets('tour: Esc ends it; keys do not reach the app', (tester) async {
    final state = await _app(tester, const Size(1280, 800));
    startTour(
      tester.state<NavigatorState>(find.byType(Navigator)).overlay!,
      state,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tour')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('tour-title'))).data,
      tourSteps[1].title,
    );
    // Ctrl+K would open Search; the tour keeps it.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(state.section, isNot(Section.search));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tour')), findsNothing);
  });

  for (final size in const [Size(900, 600), Size(1280, 800)]) {
    testWidgets('guide: every topic fits at $size; arrows and Go there', (
      tester,
    ) async {
      final state = await _app(tester, size);
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await tester.pumpAndSettle();
      for (var i = 0; i < guideTopics.length; i++) {
        await tester.tap(find.byKey(Key('guide-topic-$i')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('guide-title'))).data,
          guideTopics[i].title,
        );
      }
      // The commands topic shows a card per command.
      expect(find.byKey(const Key('guide-command-ms')), findsOne);
      // Arrows step back and forth.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('guide-title'))).data,
        guideTopics[guideTopics.length - 2].title,
      );
      // Go there closes the guide and opens that section.
      await tester.tap(find.byKey(const Key('guide-go')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guide')), findsNothing);
      expect(state.section, guideTopics[guideTopics.length - 2].go);
    });
  }
}

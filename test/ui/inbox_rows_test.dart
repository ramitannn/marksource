import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A vault whose first note was captured [daysAgo] days ago.
Vault _withOld(int daysAgo) {
  final v = Vault()
    ..capture('Old thought\nwith a second line of detail.')
    ..capture('Fresh one');
  final json = v.toJson();
  final notes = (json['notes']! as List).cast<Map<String, Object?>>();
  notes.first['created'] = DateTime.now()
      .subtract(Duration(days: daysAgo))
      .toIso8601String();
  return Vault.fromJson(json);
}

void main() {
  test('waitedFor', () {
    final now = DateTime(2026, 11, 30, 9);
    expect(waitedFor(DateTime(2026, 11, 30, 1), now), 'today');
    expect(waitedFor(DateTime(2026, 11, 29, 23), now), '1 day');
    expect(waitedFor(DateTime(2026, 11, 21), now), '9 days');
    expect(waitedFor(DateTime(2026, 11, 2), now), '4 wk');
    expect(waitedFor(DateTime(2026, 6, 1), now), '6 mo');
    expect(waitedFor(DateTime(2024, 6, 1), now), '2 yr');
  });

  testWidgets('inbox rows: age, stale flag, preview tooltip, count', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = _withOld(9);
    final old = vault.inbox().first;
    final fresh = vault.inbox().last;
    final state = AppState(vault)..select(Section.inbox);
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('page-count-pill')), findsOneWidget);
    // Rows are one line; the untitled note's next line is its tooltip.
    expect(find.text('with a second line of detail.'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && w.message == 'with a second line of detail.',
      ),
      findsOneWidget,
    );
    // Waiting time instead of a date; amber once it is a week old.
    Text age(Note n) => tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('note-age-${n.id}')),
        matching: find.byType(Text),
      ),
    );
    expect(age(old).data, '9 days');
    expect(age(old).style?.color, Palette.warning);
    expect(age(fresh).data, 'today');
    expect(age(fresh).style?.color, isNot(Palette.warning));

    // Hover still swaps the age for Promote and Discard.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(Key('note-row-${old.id}'))));
    await tester.pumpAndSettle();
    // (Every row holds them, faded out until hovered.)
    final promote = find.descendant(
      of: find.byKey(Key('note-row-${old.id}')),
      matching: find.byTooltip('Promote'),
    );
    expect(promote, findsOneWidget);
    await tester.tap(promote);
    await tester.pumpAndSettle();
    expect(state.promotingNoteId, old.id);
  });

  testWidgets('other lists keep the date', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = Vault()..capture('A thought');
    final state = AppState(vault)
      ..select(Section.search)
      ..searchQuery = 'thought';
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page-count-pill')), findsNothing);
    expect(find.text(shortDate(vault.notes.first.created)), findsWidgets);
  });
}

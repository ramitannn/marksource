import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/sample_vault.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';

/// Every screen, at the smallest window the app allows and a common one,
/// with and without an open note, with the panes at their narrowest. Any
/// overflow (a squeezed row) fails. The test font draws every letter as a
/// wide block, so this is stricter than real text.
/// Text where a word is broken across lines ("Figur" / "e"): the box is
/// narrower than one of its words. Truncated single-line text and very
/// long tokens (paths, links) are allowed.
List<String> splitWords(WidgetTester tester) {
  final found = <String>[];
  for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (p.maxLines == 1 || !p.hasSize) continue;
    final span = p.text;
    final text = span.toPlainText();
    final style = span is TextSpan ? span.style : null;
    for (final word in text.split(RegExp(r'\s+'))) {
      if (word.length < 3 || word.length > 30) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
      )..layout();
      // The test font draws every glyph a full em wide; real interface and
      // reading fonts average about 0.55em. 0.7 stays stricter than any
      // real font while not flagging, say, a 15-letter word in a heading
      // that fits easily on screen.
      final tooWide = painter.width * 0.7 > p.size.width + 1;
      painter.dispose();
      if (tooWide) {
        found.add(
          '"$word" in "${text.length > 40 ? text.substring(0, 40) : text}"',
        );
        break;
      }
    }
  }
  return found;
}

void main() {
  const sections = [
    Section.capture,
    Section.inbox,
    Section.sources,
    Section.literature,
    Section.notes,
    Section.folders,
    Section.graph,
    Section.drafts,
    Section.search,
  ];
  const windows = [Size(900, 600), Size(1280, 800)];

  for (final window in windows) {
    testWidgets('every screen fits at ${window.width.toInt()}x'
        '${window.height.toInt()}', (tester) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final vault = addCalculusSample(Vault());
      final permanent = vault.notes.firstWhere(
        (n) => n.type == NoteType.permanent,
      );
      vault.moveToFolder(permanent.id, 'Calculus/Derivatives');
      final state = AppState(vault)
        ..listWidth = AppState.listWidthMin
        ..graphPaneWidth = AppState.graphPaneWidthMin
        ..searchQuery = 'deriv';
      await tester.pumpWidget(ZettelApp(state: state));
      await tester.pumpAndSettle();

      Future<void> check(String what) async {
        await tester.pumpAndSettle();
        final error = tester.takeException();
        expect(error, isNull, reason: '$what: $error');
        expect(splitWords(tester), isEmpty, reason: '$what: split words');
      }

      for (final expanded in [true, false]) {
        state.sidebarExpanded = expanded;
        for (final s in sections) {
          state
            ..closeNote()
            ..select(s);
          await check('${s.name}, no note, sidebar $expanded');
          state.open(permanent.id);
          await check('${s.name}, note open, sidebar $expanded');
        }
      }

      // The note pane's own modes, at its narrowest (beside the graph).
      state
        ..select(Section.graph)
        ..open(permanent.id);
      await check('reading beside graph');
      state.startEdit();
      await check('editing beside graph');
      state.cancelEdit();
      state.toggleGraph();
      await check('local graph beside graph');
      state.toggleGraph();
      final literature = vault.notes.firstWhere(
        (n) => n.type == NoteType.literature,
      );
      state.startPromote(literature.id);
      await check('promoting beside graph');
      state.cancelPromote();
      final source = vault.notes.firstWhere(
        (n) => n.type == NoteType.reference,
      );
      vault.attachPdf(source.id, 'files/a long source file name.pdf');
      state.open(source.id);
      await check('source with a PDF beside graph');

      // Overlays.
      state.openQuickCapture();
      await check('quick capture');
      state
        ..closeQuickCapture()
        ..openSettings();
      await check('settings');
      state.closeSettings();
      await check('closed again');
    });
  }

  testWidgets('capture toolbar stays one line when squeezed', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = addCalculusSample(Vault());
    final state = AppState(vault)..open(vault.notes.first.id);
    await tester.pumpWidget(ZettelApp(state: state));
    await tester.pumpAndSettle();

    final figure = tester.getRect(find.byKey(const Key('insert-figure')));
    final pdf = tester.getRect(find.byKey(const Key('insert-pdf')));
    final math = tester.getRect(find.byKey(const Key('insert-math')));
    expect(figure.height, lessThan(48), reason: 'no label split over lines');
    expect((pdf.center.dy - figure.center.dy).abs(), lessThan(2));
    expect((math.center.dy - figure.center.dy).abs(), lessThan(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the detector catches a squeezed label like "Figur / e"', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 40,
            child: Text('Figure', style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ),
    );
    expect(splitWords(tester), isNotEmpty);
  });
}

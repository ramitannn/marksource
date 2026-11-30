import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/ai_vault.dart';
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
    Section.ai,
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
      state.setLinksExpanded(true);
      await check('links unfolded beside graph');
      state.setLinksExpanded(false);
      state.startEdit();
      await check('editing beside graph');
      state.cancelEdit();
      // A table opens as a grid in the editor (fleeting notes open with the
      // cursor in the last paragraph).
      final tabled = vault.capture(
        '| Term | Meaning | Example | Page |\n| --- | --- | --- | --- |\n'
        '| limit | the value approached | 1/n tends to 0 | 12 |',
      );
      state.open(tabled.id);
      state.startEdit();
      await check('table grid beside graph');
      expect(find.byKey(const Key('table-grid')), findsOneWidget);
      state.cancelEdit();
      state.open(permanent.id);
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

      // The AI vault with an entry open, and a new one.
      final entry = state.ai.add(
        kind: AiKind.knowledge,
        title: 'Compositing and keying for visual effects',
        hook: 'Questions about keying, layering or matching plates in VFX',
        tags: ['vfx', 'compositing'],
        attachments: const [
          AiAttachment(
            path: 'files/a long compositing guide.pdf',
            type: AttachmentType.pdf,
            summary: 'Keying steps',
            pages: '3-7',
          ),
        ],
        folder: 'Visual effects work/Compositing and keying notes',
      );
      final method = state.ai.add(
        kind: AiKind.rule,
        title: 'Match the plate before keying anything at all',
        hook: 'Starting a composite',
        folder: 'Visual effects work',
      );
      state.ai
        ..link(
          entry.id,
          method.id,
          'the method this workflow follows step by step',
        )
        ..link(method.id, entry.id, 'where the method is used');
      state
        ..closeNote()
        ..select(Section.ai)
        ..openAiEntry(entry.id);
      await check('AI entry open, in a folder, with links');
      // The Related section sits at the end of a lazy list: scroll to it.
      final form = find
          .descendant(
            of: find.byKey(const Key('ai-form')),
            matching: find.byType(Scrollable),
          )
          .first;
      for (var i = 0; i < 3; i++) {
        final pos = tester.state<ScrollableState>(form).position;
        pos.jumpTo(pos.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Linked from'), findsOneWidget);
      await check('AI entry related section');
      state.openAiEntry('');
      await check('new AI entry');
      state.openAiEntry(null);
      await check('AI vault, nothing open');
      state.toggleAiGraph();
      await check('AI vault graph');
      state.toggleAiGraph();
      state
        ..select(Section.graph)
        ..setGraphShowsAi(true);
      await check('Graph page, AI vault');
      state
        ..setGraphShowsAi(false)
        ..select(Section.ai);

      // Overlays.
      state.openQuickCapture();
      await check('quick capture');
      state
        ..closeQuickCapture()
        ..openSettings();
      await check('settings');
      await tester.tap(find.byKey(const Key('settings-cat-appearance')));
      await check('settings, appearance (theme tiles)');
      state.setTheme('daylight');
      await check('settings, light theme');
      state
        ..setTheme('grey')
        ..closeSettings();
      await check('closed again');
    });
  }

  testWidgets('editor toolbar stays one line when squeezed', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = addCalculusSample(Vault());
    // Every note editor is quiet (slash menu, no toolbar); the AI vault's
    // entry editor keeps the toolbar, with no Figure or PDF there.
    final state = AppState(vault)
      ..select(Section.ai)
      ..openAiEntry('');
    await tester.pumpWidget(ZettelApp(state: state));
    await tester.pumpAndSettle();

    final bold = tester.getRect(find.byTooltip('Bold (Ctrl+B)'));
    final table = tester.getRect(
      find.byTooltip('Table (Tab moves between cells)'),
    );
    final math = tester.getRect(find.byKey(const Key('insert-math')));
    expect(math.height, lessThan(48), reason: 'no label split over lines');
    expect((table.center.dy - bold.center.dy).abs(), lessThan(2));
    expect((math.center.dy - bold.center.dy).abs(), lessThan(2));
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

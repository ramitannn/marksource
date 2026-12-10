import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

const _longBody = '''# Marksource app

A Flutter Zettelkasten app.

## The method

Fleeting, literature, permanent. Promotion needs a link.

## Commands

Run with flutter run. Test with flutter test.

```
## not a heading inside code
```

## Layout

Sidebar, list, note pane.''';

void main() {
  test('split by headings: one entry per section, code fences respected', () {
    final ai = AiVault();
    final big = ai.add(
      kind: AiKind.project,
      title: 'Marksource app',
      hook: 'Working on the Marksource Flutter app',
      body: _longBody,
      tags: ['zettelkasten'],
    );
    final parts = ai.splitByHeadings(big.id);
    expect(parts.map((e) => e.title), ['The method', 'Commands', 'Layout']);
    expect(parts[1].body, contains('## not a heading inside code'));
    expect(parts.first.hook, 'Fleeting, literature, permanent.');
    expect(parts.every((e) => e.kind == AiKind.project), isTrue);
    expect(parts.every((e) => e.tags.contains('zettelkasten')), isTrue);
    final parent = ai.byId(big.id)!;
    expect(parent.body, startsWith('A Flutter Zettelkasten app.'));
    expect(parent.body, contains('- Commands'));
    expect(
      () => ai.splitByHeadings(parts.first.id),
      throwsA(isA<AiVaultError>()),
    );
  });

  test('tag colours, #tag search, hook advice', () {
    final ai = AiVault()
      ..add(
        kind: AiKind.knowledge,
        title: 'Keying',
        hook: 'Removing green screens in VFX shots',
        tags: ['vfx'],
      )
      ..add(
        kind: AiKind.knowledge,
        title: 'Layering',
        hook: 'Building sound effects from layers',
        tags: ['sfx'],
      )
      ..setTagColor('VFX', 0x61AFEF);
    expect(ai.tagColor('vfx'), 0x61AFEF);
    expect(ai.tagCounts, {'sfx': 1, 'vfx': 1});
    expect(ai.search('#vf').single.title, 'Keying');
    expect(ai.search('#sfx layers').single.title, 'Layering');
    final back = AiVault.fromJson(jsonDecode(jsonEncode(ai.toJson())));
    expect(back.tagColor('vfx'), 0x61AFEF);
    expect(AiVault.hookAdvice('zettelkasten_app_flutter'), isNotNull);
    expect(AiVault.hookAdvice('Working on the Marksource app'), isNull);
  });

  testWidgets('editor: tag chips, weak hook hint, split from the bar', (
    tester,
  ) async {
    final state = AppState(Vault())..select(Section.ai);
    final e = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Marksource app',
      hook: 'zettelkasten_app_flutter',
      body: _longBody,
      tags: ['zettelkasten'],
    );
    state.openAiEntry(e.id);
    await _pump(tester, state);

    expect(find.textContaining('as a situation'), findsOneWidget);
    expect(find.byKey(const Key('ai-save')), findsOneWidget);

    // Tag chip: click filters the list by the tag.
    await tester.tap(find.byKey(const Key('ai-tag-zettelkasten')));
    await tester.pumpAndSettle();
    expect(state.aiQuery, '#zettelkasten');
    expect(find.byKey(const Key('ai-tag-filter')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-split')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-confirm-ok')));
    await tester.pumpAndSettle();
    expect(state.ai.entries, hasLength(4));
    expect(find.byKey(const Key('ai-split')), findsNothing, reason: 'done');
  });

  testWidgets('graph: tags as nodes; a tag filters, an entry opens', (
    tester,
  ) async {
    final state = AppState(Vault())..select(Section.ai);
    final keying = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Keying',
      hook: 'Removing green screens in VFX shots',
      tags: ['vfx'],
    );
    state.ai.add(
      kind: AiKind.rule,
      title: 'Name layers',
      hook: 'Naming layers in a VFX comp',
      tags: ['vfx'],
    );
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('ai-graph-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-graph')), findsOneWidget);
    expect(find.text('AI slipbox graph'), findsOneWidget);

    // Opening an entry from the list closes the graph.
    await tester.tap(find.byKey(Key('ai-entry-${keying.id}')));
    await tester.pumpAndSettle();
    expect(state.aiGraph, isFalse);
    expect(find.byKey(const Key('ai-title')), findsOneWidget);
  });

  test('text pasted from Windows (CRLF) still splits by headings', () {
    final ai = AiVault();
    final e = ai.add(
      kind: AiKind.knowledge,
      title: 'Pasted',
      hook: 'A note pasted from a Windows file',
      body: 'Intro\r\n\r\n## One\r\nFirst part.\r\n\r\n## Two\r\nSecond.',
    );
    expect(ai.byId(e.id)!.body.contains('\r'), isFalse, reason: 'cleaned');
    expect(ai.splitByHeadings(e.id).map((x) => x.title), ['One', 'Two']);
    expect(AiVault.sectionsOf('## A\r\nx\r\n## B\r\ny').sections, hasLength(2));
  });

  testWidgets('body previews live; index line shows what Claude reads', (
    tester,
  ) async {
    final state = AppState(Vault())..select(Section.ai);
    final e = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Keying',
      hook: 'Removing green screens in VFX shots',
      body: '# Steps\n\n**Pull** a key, then clean the matte.',
      tags: ['vfx'],
    );
    state.openAiEntry(e.id);
    await _pump(tester, state);

    // Live by default: Markdown renders, no raw ** on screen.
    expect(find.byKey(const Key('live-editor')), findsOneWidget);
    expect(find.textContaining('**', findRichText: true), findsNothing);
    // Quiet like the note editor: no tabs or toolbar; the "..." menu has
    // the inserts, without Figure, PDF or Link note.
    expect(find.byKey(const Key('ai-body-mode')), findsNothing);
    await tester.tap(find.byKey(const Key('ai-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-menu-figure')), findsNothing);
    expect(find.byKey(const Key('ai-menu-link')), findsNothing);
    expect(find.byKey(const Key('ai-menu-math')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(
      find.text('Keying: Removing green screens in VFX shots (vfx)'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('ai-hook')), 'Green screens');
    await tester.pumpAndSettle();
    expect(find.text('Keying: Green screens (vfx)'), findsOneWidget);

    // The index line is attached right under "when to use", inside the card.
    final hook = tester.getRect(find.byKey(const Key('ai-hook')));
    final strip = tester.getRect(find.byKey(const Key('ai-index-preview')));
    expect((strip.top - hook.bottom).abs(), lessThan(4));
    expect(
      find.descendant(
        of: find.byKey(const Key('ai-index-card')),
        matching: find.byKey(const Key('ai-index-preview')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('body: the placeholder is not text to select; a click on it '
      'starts typing; the box grows with the page', (tester) async {
    final state = AppState(Vault())..select(Section.ai);
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('ai-new')));
    await tester.pumpAndSettle();

    final hint = find.byKey(const Key('live-hint'));
    expect(hint, findsOneWidget);
    expect(
      find.ancestor(of: hint, matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    // No fixed-height box: the editor sits in the form's own scroll.
    expect(
      find.descendant(
        of: find.byKey(const Key('live-editor')),
        matching: find.byType(ListView),
      ),
      findsNothing,
    );

    await tester.tap(hint, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('live-block-input')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      'One two three',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('3 words'), findsOneWidget);
  });

  test('token count of a saved entry comes from the cached export', () async {
    final state = AppState(Vault());
    final e = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Keying',
      hook: 'Green screens',
      body: 'Pull a key.',
    );
    final file = state.aiEntryFile(e.id);
    expect(file, contains('# Keying'));
    expect(identical(state.aiExport, state.aiExport), isTrue);
    state.ai.update(
      e.id,
      kind: e.kind,
      title: 'Keying',
      hook: 'Green screens',
      body: 'Pull a key, then clean the matte.',
      tags: const [],
      attachments: const [],
    );
    await Future<void>.delayed(Duration.zero); // changes arrive async
    expect(state.aiEntryFile(e.id), contains('clean the matte'));
  });
}

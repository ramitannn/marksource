import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_export.dart';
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

/// Jumps the entry form to its end. A drag would land on the body editor,
/// which scrolls itself, so the form is moved directly.
Future<void> _toEnd(WidgetTester tester) async {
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
}

void main() {
  test('links: forward stored, backlinks computed, cleaned on delete', () {
    final ai = AiVault();
    final feature = ai.add(
      kind: AiKind.project,
      title: 'Promote screen',
      hook: 'Changing the Promote screen',
    );
    final method = ai.add(
      kind: AiKind.rule,
      title: 'Method rules',
      hook: 'Changing notes or promotion',
    );
    ai.link(feature.id, method.id, 'the rule it enforces');
    expect(ai.byId(feature.id)!.links.single.reason, 'the rule it enforces');
    expect(ai.backlinks(method.id).single.$1.id, feature.id);
    expect(() => ai.link(feature.id, feature.id), throwsA(isA<AiVaultError>()));
    final back = AiVault.fromJson(jsonDecode(jsonEncode(ai.toJson())));
    expect(back.backlinks(method.id), hasLength(1));
    ai.delete(method.id);
    expect(ai.byId(feature.id)!.links, isEmpty);
  });

  test('folders: entries move, rename carries them, export groups by them', () {
    final ai = AiVault();
    final a = ai.add(
      kind: AiKind.reference,
      title: 'Commands',
      hook: 'Running the app',
      folder: 'Marksource app/Code',
    );
    final b = ai.add(kind: AiKind.rule, title: 'Method', hook: 'The rules');
    ai.moveToFolder(b.id, 'Marksource app');
    ai.link(a.id, b.id, 'why the commands exist');
    expect(ai.folders, ['Marksource app', 'Marksource app/Code']);
    expect(ai.countIn('Marksource app'), 2);

    var out = buildAiExport(ai);
    expect(
      out.files.keys,
      contains('AI/entries/Marksource app/Code/commands.md'),
    );
    expect(
      out.files['AI/entries/Marksource app/Code/commands.md'],
      contains(
        '## Related\n\n- [Method](../../Marksource%20app/method.md): '
        'why the commands exist',
      ),
    );
    // Spaces in folder names are encoded, or the link would break.
    expect(
      out.files['AI/INDEX.md'],
      contains(
        '## Marksource app\n- [Method](entries/Marksource%20app/method.md)',
      ),
    );
    expect(out.dirs, contains('AI/entries/Marksource app/Code'));

    ai.renameFolder('Marksource app', 'Marksource');
    expect(ai.byId(a.id)!.folder, 'Marksource/Code');
    ai.deleteFolder('Marksource/Code');
    expect(ai.byId(a.id)!.folder, 'Marksource');
    expect(() => ai.createFolder('bad:name'), throwsA(isA<AiVaultError>()));
    final back = AiVault.fromJson(jsonDecode(jsonEncode(ai.toJson())));
    expect(back.folders, ['Marksource']);
    out = buildAiExport(back);
    expect(out.files.keys, contains('AI/entries/Marksource/commands.md'));
  });

  test('suggestions can name a folder and related titles', () {
    final p = AiProposal.parse(
      'x.md',
      '---\ntitle: Keying\nfolder: VFX\nrelated: [Compositing, "Missing one"]'
          '\n---\nBody.',
    );
    expect(p.folder, 'VFX');
    expect(p.related, ['Compositing', 'Missing one']);
  });

  testWidgets('editor: folder pill, link an entry, backlink shows', (
    tester,
  ) async {
    final state = AppState(Vault())..select(Section.ai);
    final feature = state.ai.add(
      kind: AiKind.project,
      title: 'Promote screen',
      hook: 'Changing the Promote screen',
    );
    final method = state.ai.add(
      kind: AiKind.rule,
      title: 'Method rules',
      hook: 'Changing notes or promotion',
    );
    state.openAiEntry(feature.id);
    await _pump(tester, state);

    // Folder: new folder from the pill, entry moves straight away.
    await tester.tap(find.byKey(const Key('ai-folder')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-move-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('folder-name')),
      'Marksource app',
    );
    await tester.tap(find.byKey(const Key('folder-name-ok')));
    await tester.pumpAndSettle();
    expect(state.ai.byId(feature.id)!.folder, 'Marksource app');
    expect(find.byKey(const Key('ai-folder-Marksource app')), findsOneWidget);

    // Link from the Related section.
    await _toEnd(tester);
    await tester.tap(find.byKey(const Key('ai-link-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('ai-link-pick-${method.id}')));
    await tester.enterText(
      find.byKey(const Key('ai-link-reason')),
      'the rule it enforces',
    );
    await tester.tap(find.byKey(const Key('ai-link-ok')));
    await tester.pumpAndSettle();
    expect(state.ai.byId(feature.id)!.links.single.to, method.id);
    expect(find.text('the rule it enforces'), findsOneWidget);

    // The other entry shows the backlink.
    state.openAiEntry(method.id);
    await tester.pumpAndSettle();
    await _toEnd(tester);
    expect(find.textContaining('Linked from'), findsOneWidget);
    expect(find.byKey(Key('ai-backlink-${feature.id}')), findsOneWidget);
  });

  testWidgets('Graph page: switch to the AI slipbox graph', (tester) async {
    final state = AppState(Vault())..select(Section.graph);
    state.ai.add(kind: AiKind.knowledge, title: 'Keying', hook: 'Keying');
    await _pump(tester, state);
    expect(find.byKey(const Key('global-graph')), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('graph-which')),
        matching: find.text('AI slipbox'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('global-ai-graph')), findsOneWidget);
    expect(find.textContaining('1 AI slipbox entries'), findsOneWidget);
  });
}

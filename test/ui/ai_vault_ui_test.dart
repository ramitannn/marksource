import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/claude_skill.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/store.dart';
import 'package:material_ui/material_ui.dart';

class _Files implements FileActions {
  String? next;
  final opened = <String>[];
  @override
  Future<String?> pickPdf() async => next;
  @override
  Future<String?> pickImage() async => next;
  @override
  Future<String?> pickFolder() async => next;
  @override
  Future<String?> pickAttachment() async => next;
  @override
  Future<void> reveal(String path) async {}
  @override
  Future<void> open(String path) async => opened.add(path);
  @override
  bool exists(String path) => true;
  @override
  bool get canOpenExternally => true;
}

/// Scrolls the entry form until [key] is built and on screen.
Future<void> _scrollTo(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(
    find.byKey(key),
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('ai-form')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('new entry: hook required, PDF needs a summary, then saved', (
    tester,
  ) async {
    final files = _Files();
    final state = AppState(Vault(), files: files)..select(Section.ai);
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('ai-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai-title')), 'VFX keying');
    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Say when to use it'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('ai-hook')),
      'Removing a green screen and matching plates',
    );
    await tester.enterText(find.byKey(const Key('ai-tags')), 'VFX, comp');
    files.next = r'C:\docs\keying guide.pdf';
    await _scrollTo(tester, const Key('ai-attach'));
    await tester.tap(find.byKey(const Key('ai-attach')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ai-save')));
    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('needs a summary'), findsOneWidget);

    await _scrollTo(tester, const Key('ai-pages-keying guide.pdf'));
    await tester.enterText(
      find.byKey(const Key('ai-summary-keying guide.pdf')),
      'Step by step keying in Nuke',
    );
    await tester.enterText(
      find.byKey(const Key('ai-pages-keying guide.pdf')),
      '3-7',
    );
    await tester.ensureVisible(find.byKey(const Key('ai-save')));
    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pumpAndSettle();

    final e = state.ai.entries.single;
    expect(e.tags, ['vfx', 'comp']);
    expect(e.attachments.single.pages, '3-7');
    expect(e.attachments.single.type, AttachmentType.pdf);
    expect(state.openAiEntryId, e.id);
    expect(find.byKey(Key('ai-entry-${e.id}')), findsOneWidget);

    // Search narrows the list.
    await tester.enterText(find.byKey(const Key('ai-search')), 'nuke');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('ai-entry-${e.id}')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ai-search')), 'audio');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('ai-entry-${e.id}')), findsNothing);
  });

  testWidgets('a rule starts with why and how to apply', (tester) async {
    final state = AppState(Vault())..select(Section.ai);
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('ai-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-kind-rule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-source-toggle')));
    await tester.pumpAndSettle();
    final body = tester.widget<TextField>(find.byKey(const Key('ai-body')));
    expect(body.controller!.text, startsWith('Why: '));
  });

  testWidgets("Claude's suggestion: shown, accepted, filed away", (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('marksource_ai_ui');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(
      Directory('${tmp.path}${Platform.pathSeparator}V'),
    );
    final state = AppState(Vault(), store: store)..exportAi();
    File('${store.aiInbox.path}${Platform.pathSeparator}sfx.md')
        .writeAsStringSync(
          '---\ntitle: SFX layering\nkind: knowledge\n'
          'when_to_use: Building a sound from layers\ntags: [sfx]\n---\n'
          'Transient, body, tail.',
        );
    state.select(Section.ai);
    await _pump(tester, state);
    expect(find.text('1 suggestion from Claude'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-accept-sfx.md')));
    await tester.pumpAndSettle();
    final e = state.ai.entries.single;
    expect(e.fromAssistant, isTrue);
    expect(e.hook, 'Building a sound from layers');
    expect(state.proposals, isEmpty);
    expect(store.readProposals(), isEmpty, reason: 'moved to inbox/done');
    final index = File('${store.aiDir.path}${Platform.pathSeparator}INDEX.md')
        .readAsStringSync();
    expect(index, contains('SFX layering'));
    state.dispose();
  });

  testWidgets('delete asks first and removes the entry', (tester) async {
    final state = AppState(Vault())..select(Section.ai);
    final e = state.ai.add(
      kind: AiKind.project,
      title: 'Jam',
      hook: 'The game jam',
    );
    state.openAiEntry(e.id);
    await _pump(tester, state);
    await tester.ensureVisible(find.byKey(const Key('ai-delete')));
    await tester.tap(find.byKey(const Key('ai-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-confirm-ok')));
    await tester.pumpAndSettle();
    expect(state.ai.entries, isEmpty);
    expect(state.openAiEntryId, isNull);
  });

  test('skill install never overwrites a file it did not write', () {
    final tmp = Directory.systemTemp.createTempSync('marksource_skill');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final f = File('${tmp.path}${Platform.pathSeparator}SKILL.md');
    expect(installClaudeSkill(f, '---\nname: marksource\n---\nv1'), isNull);
    expect(installClaudeSkill(f, '---\nname: marksource\n---\nv2'), isNull);
    expect(f.readAsStringSync(), endsWith('v2'));
    f.writeAsStringSync('someone else');
    expect(installClaudeSkill(f, 'x'), contains('left alone'));
    expect(f.readAsStringSync(), 'someone else');
  });

  test('skill status: missing, current, another slipbox, not ours', () {
    final tmp = Directory.systemTemp.createTempSync('marksource_skill_status');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final f = File('${tmp.path}${Platform.pathSeparator}SKILL.md');
    final here = buildClaudeSkill('C:/Here/AI');
    expect(skillStatus(f, here), SkillStatus.missing);
    installClaudeSkill(f, buildClaudeSkill('C:/Elsewhere/AI'));
    expect(skillStatus(f, here), SkillStatus.stale);
    installClaudeSkill(f, here);
    expect(skillStatus(f, here), SkillStatus.current);
    f.writeAsStringSync('someone else');
    expect(skillStatus(f, here), SkillStatus.foreign);
  });

  test('the old /zettel-vault skill is replaced by /marksource', () {
    final tmp = Directory.systemTemp.createTempSync('marksource_skill_rename');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final sep = Platform.pathSeparator;
    final skill = File('${tmp.path}${sep}marksource${sep}SKILL.md');
    final old = File('${tmp.path}${sep}zettel-vault${sep}SKILL.md')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        buildClaudeSkill('C:/Here/AI')
            .replaceFirst('name: marksource\n', 'name: zettel-vault\n'),
      );
    final here = buildClaudeSkill('C:/Here/AI');
    // Only the old copy: offered as an update, not a fresh install.
    expect(skillStatus(skill, here, legacy: old), SkillStatus.stale);
    expect(installClaudeSkill(skill, here, legacy: old), isNull);
    expect(skillStatus(skill, here, legacy: old), SkillStatus.current);
    expect(old.parent.existsSync(), isFalse);

    // An old-name folder someone else made is left alone.
    old
      ..createSync(recursive: true)
      ..writeAsStringSync('someone else');
    expect(installClaudeSkill(skill, here, legacy: old), isNull);
    expect(old.readAsStringSync(), 'someone else');
  });

  test('back up copies the slipbox to a dated folder, never over one', () {
    final tmp = Directory.systemTemp.createTempSync('marksource_backup');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(
      Directory('${tmp.path}${Platform.pathSeparator}Box'),
    );
    final vault = Vault()..capture('keep me');
    store.save(vault);
    final now = DateTime(2026, 11, 30, 9, 5);
    final backups = Directory(
      '${tmp.path}${Platform.pathSeparator}_marksourcebackups',
    );
    final first = backupFolder(store.name, now, backups: backups);
    expect(first.parent.path, backups.path);
    expect(first.path, endsWith('Box 2026-11-30 0905'));
    expect(VaultStore.copyVault(store.dir, first), isNull);
    final second = backupFolder(store.name, now, backups: backups);
    expect(second.path, endsWith('Box 2026-11-30 0905-2'));
    expect(VaultStore(first).load().notes.single.body, 'keep me');
  });
}

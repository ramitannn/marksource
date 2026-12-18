import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_changes.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/store.dart';

void main() {
  group('AiChange', () {
    late AiVault ai;
    late AiEntry keying;
    late AiEntry plate;
    setUp(() {
      ai = AiVault();
      keying = ai.add(
        kind: AiKind.knowledge,
        title: 'Keying',
        hook: 'Pulling a matte from green screen',
        body: 'Soft key first.',
      );
      plate = ai.add(
        kind: AiKind.knowledge,
        title: 'Plate matching',
        hook: 'Matching CG to a filmed plate',
      );
    });

    test('no action line is a suggestion, not a change', () {
      expect(AiChange.parse('---\ntitle: New\n---\nBody'), isNull);
      expect(
        () => AiChange.parse('---\naction: explode\n---\n'),
        throwsFormatException,
      );
    });

    test('organise moves, adds tags and changes kind', () {
      AiChange.parse(
        '---\naction: organise\nentry: ${keying.id}\nfolder: VFX/Comp\n'
        'tags: [vfx, Compositing]\nkind: rule\n---\n',
      )!.applyTo(ai);
      final e = ai.byId(keying.id)!;
      expect(e.folder, 'VFX/Comp');
      expect(e.tags, containsAll(['vfx', 'compositing']));
      expect(e.kind, AiKind.rule);
      expect(e.body, 'Soft key first.', reason: 'text untouched');
    });

    test('a bad folder changes nothing', () {
      expect(
        () => AiChange.parse(
          '---\naction: organise\nentry: ${keying.id}\nfolder: a:b\n'
          'tags: [x]\n---\n',
        )!.applyTo(ai),
        throwsA(isA<AiVaultError>()),
      );
      expect(ai.byId(keying.id)!.tags, isEmpty);
    });

    test('link and edit', () {
      AiChange.parse(
        '---\naction: link\nfrom: ${keying.id}\nto: ${plate.id}\n'
        'reason: Both finish a composite\n---\n',
      )!.applyTo(ai);
      expect(
        ai.byId(keying.id)!.links.single.reason,
        'Both finish a composite',
      );

      AiChange.parse(
        '---\naction: edit\nentry: ${keying.id}\n'
        'when_to_use: Pulling a clean matte from green screen footage\n---\n',
      )!.applyTo(ai);
      final e = ai.byId(keying.id)!;
      expect(e.hook, 'Pulling a clean matte from green screen footage');
      expect(e.body, 'Soft key first.', reason: 'no body given: kept');

      AiChange.parse(
        '---\naction: edit\nentry: ${keying.id}\n---\nNew body.\n',
      )!.applyTo(ai);
      expect(ai.byId(keying.id)!.body, 'New body.');
      expect(
        () =>
            AiChange.parse('---\naction: edit\nentry: ${keying.id}\n---\n')!
                .applyTo(ai),
        throwsFormatException,
      );
      expect(
        () => AiChange.parse(
          '---\naction: link\nfrom: ${keying.id}\nto: nope\n---\n',
        )!.applyTo(ai),
        throwsFormatException,
      );
    });

    test('tags removed, folders moved, entries deleted with a copy kept', () {
      ai.update(
        keying.id,
        kind: keying.kind,
        title: keying.title,
        hook: keying.hook,
        body: keying.body,
        tags: ['comp', 'vfx'],
        attachments: const [],
      );
      AiChange.parse(
        '---\naction: organise\nentry: ${keying.id}\nfolder: VFX/Key\n'
        'tags: [compositing]\nremove_tags: [comp]\n---\n',
      )!.applyTo(ai);
      expect(ai.byId(keying.id)!.tags, unorderedEquals(['vfx', 'compositing']));

      AiChange.parse(
        '---\naction: folder\nfrom: VFX/Key\nto: VFX/Keying\n---\n',
      )!.applyTo(ai);
      expect(ai.byId(keying.id)!.folder, 'VFX/Keying');

      ai.link(plate.id, keying.id, 'Uses it');
      final r = AiChange.parse(
        '---\naction: delete\nentries: [${keying.id}]\n---\n',
      )!.applyTo(ai);
      expect(ai.byId(keying.id), isNull);
      expect(ai.byId(plate.id)!.links, isEmpty, reason: 'links go too');
      expect(r.previous, contains('Soft key first.'));
      expect(
        () => AiChange.parse('---\naction: delete\n---\n')!.applyTo(ai),
        throwsFormatException,
      );
    });

    test('entries export their id, so Claude can name them', () {
      final export = buildAiExport(ai);
      final file = export.files.entries
          .firstWhere((f) => f.key.endsWith('keying.md'))
          .value;
      expect(file, contains('id: ${keying.id}'));
    });
  });

  test('refreshProposals applies changes, lists suggestions', () {
    final tmp = Directory.systemTemp.createTempSync('ai_changes');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(Directory('${tmp.path}/Box'));
    final state = AppState(Vault(), store: store);
    final e = state.ai.add(
      kind: AiKind.knowledge,
      title: 'Keying',
      hook: 'Pulling a matte from green screen',
    );
    store.aiInbox.createSync(recursive: true);
    File('${store.aiInbox.path}/move.md').writeAsStringSync(
      '---\naction: organise\nentry: ${e.id}\nfolder: VFX\n---\n',
    );
    File('${store.aiInbox.path}/bad.md')
        .writeAsStringSync('---\naction: edit\nentry: missing\n---\nx\n');
    File('${store.aiInbox.path}/new.md').writeAsStringSync(
      '---\ntitle: Grain\nkind: knowledge\nwhen_to_use: Matching film grain\n'
      '---\nBody.\n',
    );
    state.refreshProposals();
    expect(state.ai.byId(e.id)!.folder, 'VFX');
    expect([for (final p in state.proposals) p.title], ['Grain']);
    expect(File('${store.aiInbox.path}/done/move.md').existsSync(), isTrue);
    expect(
      File('${store.aiInbox.path}/failed/bad.reason.txt').readAsStringSync(),
      contains('missing'),
    );
    expect(state.notice, contains('organised "Keying"'));
    state.dispose();
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/platform/store.dart';

void main() {
  test('entries need a title, a one-line hook and attachment summaries', () {
    final v = AiVault();
    expect(
      () => v.add(kind: AiKind.knowledge, title: 'x', hook: ''),
      throwsA(isA<AiVaultError>()),
    );
    expect(
      () => v.add(kind: AiKind.knowledge, title: 'x', hook: 'a' * 141),
      throwsA(isA<AiVaultError>()),
    );
    expect(
      () => v.add(
        kind: AiKind.knowledge,
        title: 'x',
        hook: 'h',
        attachments: const [
          AiAttachment(
            path: 'files/a.pdf',
            type: AttachmentType.pdf,
            summary: ' ',
          ),
        ],
      ),
      throwsA(isA<AiVaultError>()),
    );
    final e = v.add(
      kind: AiKind.rule,
      title: ' Name things plainly ',
      hook: 'Naming files, variables or UI labels',
      tags: ['Style', 'style', ' naming '],
    );
    expect(e.title, 'Name things plainly');
    expect(e.tags, ['style', 'naming']);
  });

  test('round trip, stale marking, search', () {
    final v = AiVault()
      ..add(
        kind: AiKind.knowledge,
        title: 'VFX compositing',
        hook: 'Layering, keying and matching plates in VFX',
        tags: ['vfx'],
        attachments: const [
          AiAttachment(
            path: 'files/comp.pdf',
            type: AttachmentType.pdf,
            summary: 'Keying steps with a green screen',
            pages: '4-9',
          ),
        ],
      );
    final back = AiVault.fromJson(jsonDecode(jsonEncode(v.toJson())));
    final e = back.entries.single;
    expect(e.attachments.single.pages, '4-9');
    expect(e.isStale(DateTime.now()), isFalse);
    expect(e.isStale(DateTime.now().add(const Duration(days: 91))), isTrue);
    expect(back.search('green keying').single.title, 'VFX compositing');
    expect(back.search('sfx'), isEmpty);
    expect(AiVault.fromJson('nonsense').entries, isEmpty);
  });

  test('index: one line per entry, grouped, small; entries link files', () {
    final v = AiVault()
      ..add(
        kind: AiKind.knowledge,
        title: 'SFX layering',
        hook: 'Building a sound effect from several layers',
        tags: ['sfx'],
        attachments: const [
          AiAttachment(
            path: 'files/talk.mp4',
            type: AttachmentType.video,
            summary: 'Transient, body and tail layers',
          ),
        ],
      )
      ..add(kind: AiKind.aboutMe, title: 'Setup', hook: 'Tools I use');
    final out = buildAiExport(
      v,
      now: DateTime.now().add(const Duration(days: 100)),
    );
    final index = out.files['AI/INDEX.md']!;
    expect(
      index,
      contains(
        '## No folder\n- [Setup](entries/setup.md): Tools I use (about-me; '
        'stale)\n- [SFX layering](entries/sfx-layering.md): Building a sound '
        'effect from several layers (knowledge; sfx; video; stale)',
      ),
    );
    expect(estimateTokens(index), lessThan(400));
    final entry = out.files['AI/entries/sfx-layering.md']!;
    expect(entry, contains('kind: knowledge'));
    expect(entry, contains('[talk.mp4](../../files/talk.mp4)'));
    expect(entry, contains('cannot be watched'));
    expect(entry, contains('Verify before relying on it'));
    expect(out.files['AI/inbox/README.md'], contains('when_to_use'));
  });

  test('suggestions from the assistant parse leniently', () {
    final p = AiProposal.parse(
      'vfx-basics.md',
      '---\ntitle: "VFX basics"\nkind: about-me\ntags: [vfx, "Comp"]\n---\n'
          'Keying removes a colour. More detail here.',
    );
    expect(p.kind, AiKind.aboutMe);
    expect(p.tags, ['vfx', 'comp']);
    expect(p.hook, 'Keying removes a colour.');
    final bare = AiProposal.parse('chain_rule.md', 'Just text.');
    expect(bare.title, 'chain rule');
    expect(bare.kind, AiKind.knowledge);
  });

  test('store: save, export, read and finish inbox suggestions', () {
    final tmp = Directory.systemTemp.createTempSync('marksource_ai');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = VaultStore(
      Directory('${tmp.path}${Platform.pathSeparator}V'),
    );
    final v = AiVault()
      ..add(kind: AiKind.project, title: 'Game jam', hook: 'The jam entry');
    store
      ..saveAi(v)
      ..exportAi(buildAiExport(v));
    expect(store.loadAi().entries.single.title, 'Game jam');
    expect(
      File('${store.aiDir.path}${Platform.pathSeparator}INDEX.md').existsSync(),
      isTrue,
    );

    File('${store.aiInbox.path}${Platform.pathSeparator}idea.md')
        .writeAsStringSync('---\ntitle: Idea\n---\nBody.');
    expect(store.readProposals().single.title, 'Idea');
    store.finishProposal('idea.md');
    expect(store.readProposals(), isEmpty);
    expect(
      File(
        '${store.aiInbox.path}${Platform.pathSeparator}done${Platform.pathSeparator}idea.md',
      ).existsSync(),
      isTrue,
    );
  });

  test('the Claude Code skill points at the vault', () {
    final skill = buildClaudeSkill(r'C:\Users\me\Documents\Marksource\AI');
    expect(skill, startsWith('---\nname: marksource\ndescription: '));
    expect(skill, contains('C:/Users/me/Documents/Marksource/AI/INDEX.md'));
  });
}

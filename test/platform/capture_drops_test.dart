import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/capture_drops.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/claude_skill.dart';
import 'package:marksource/platform/store.dart';

void main() {
  group('CaptureDrop', () {
    test('a new note becomes a fleeting note with keywords and folder', () {
      final vault = Vault();
      final drop = CaptureDrop.parse(
        '---\nkeywords: [exam, "washer method"]\nfolder: Calculus/Volumes\n'
        '---\nWashers: subtract the inner disk. #revision\n',
      );
      expect(drop.action, DropAction.add);
      drop.applyTo(vault);
      final note = vault.inbox().single;
      expect(note.type, NoteType.fleeting);
      expect(note.body, 'Washers: subtract the inner disk. #revision');
      expect(note.keywords, containsAll(['exam', 'washer method', 'revision']));
      expect(note.folder, 'Calculus/Volumes');
    });

    test('draft links to real notes and images stay; dead links go', () {
      final vault = Vault();
      final target = vault.capture('Washer method');
      CaptureDrop.parse(
        'Builds on [washers](note:${target.id}) and [gone](note:404).\n\n'
        '![Disk](files/disk.png "Figure 1")',
      ).applyTo(vault);
      final note = vault.inbox().last;
      expect(note.body, contains('[washers](note:${target.id})'));
      expect(note.body, contains('gone'));
      expect(note.body, isNot(contains('note:404')));
      expect(note.body, contains('![Disk](files/disk.png "Figure 1")'));
    });

    test('no front matter is just a note', () {
      final vault = Vault();
      CaptureDrop.parse('Plain thought').applyTo(vault);
      expect(vault.inbox().single.body, 'Plain thought');
    });

    test('organise moves and tags a note, never touching its text', () {
      final vault = Vault();
      final n = vault.capture('Keep this text');
      CaptureDrop.parse(
        '---\naction: organise\nnote: ${n.id}\nfolder: Sorted\n'
        'keywords: [later]\n---\nThis body is ignored.',
      ).applyTo(vault);
      final after = vault.byId(n.id)!;
      expect(after.body, 'Keep this text');
      expect(after.folder, 'Sorted');
      expect(after.keywords, contains('later'));
      expect(vault.notes, hasLength(1), reason: 'nothing new made');
    });

    test('bad drops are refused and change nothing', () {
      final vault = Vault();
      expect(
        () => CaptureDrop.parse('---\naction: explode\n---\nx'),
        throwsFormatException,
      );
      expect(
        () => CaptureDrop.parse('---\naction: organise\n---\n').applyTo(vault),
        throwsFormatException,
      );
      expect(
        () => CaptureDrop.parse(
          '---\naction: organise\nnote: 404\nfolder: X\n---\n',
        ).applyTo(vault),
        throwsFormatException,
      );
      expect(
        () => CaptureDrop.parse('---\nfolder: a:b\n---\nText').applyTo(vault),
        throwsA(isA<VaultRuleError>()),
      );
      expect(vault.notes, isEmpty, reason: 'checked before creating');
    });

    test('link needs a reason, refuses app wording and duplicates', () {
      final vault = Vault();
      final a = vault.capture('Limits');
      final b = vault.capture('Derivatives');
      String drop(String reason) =>
          '---\naction: link\nfrom: ${a.id}\nto: ${b.id}\nreason: $reason\n---\n';
      expect(
        () => CaptureDrop.parse(drop('')).applyTo(vault),
        throwsA(isA<VaultRuleError>()),
      );
      expect(
        () => CaptureDrop.parse(drop(Vault.reasonCites)).applyTo(vault),
        throwsFormatException,
      );
      CaptureDrop.parse(drop('Defines the derivative')).applyTo(vault);
      expect(vault.outgoing(a.id).single.reason, 'Defines the derivative');
      expect(
        () => CaptureDrop.parse(drop('Again')).applyTo(vault),
        throwsFormatException,
      );
    });

    test('edit rewrites any note, keeping the previous text', () {
      final vault = Vault();
      final f = vault.capture('draft');
      final r1 = CaptureDrop.parse(
        '---\naction: edit\nnote: ${f.id}\n---\nBetter draft #exam\n',
      ).applyTo(vault);
      expect(vault.byId(f.id)!.body, 'Better draft #exam');
      expect(vault.byId(f.id)!.keywords, contains('exam'));
      expect(r1.previous, contains('\ndraft\n'));
      expect(
        () => CaptureDrop.parse(
          '---\naction: edit\nnote: ${f.id}\ntitle: No\n---\nText\n',
        ).applyTo(vault),
        throwsFormatException,
        reason: 'fleeting notes have no title',
      );

      final p = vault.promote(
        f.id,
        title: 'Idea',
        body: 'In my words.',
        linksTo: const {},
      );
      final r2 = CaptureDrop.parse(
        '---\naction: edit\nnote: ${p.id}\n---\nIn clearer words.\n',
      ).applyTo(vault);
      expect(vault.byId(p.id)!.body, 'In clearer words.');
      expect(vault.byId(p.id)!.title, 'Idea');
      expect(r2.previous, contains('In my words.'));

      // Title only: the text stays.
      CaptureDrop.parse(
        '---\naction: retitle\nnote: ${p.id}\ntitle: Sharper idea\n---\n',
      ).applyTo(vault);
      expect(vault.byId(p.id)!.title, 'Sharper idea');
      expect(vault.byId(p.id)!.body, 'In clearer words.');

      CaptureDrop.parse(
        '---\naction: organise\nnote: ${p.id}\ncolor: "#4f9dde"\n---\n',
      ).applyTo(vault);
      expect(vault.byId(p.id)!.color, 0x4f9dde);
      expect(
        () => CaptureDrop.parse('---\naction: organise\ncolor: red\n---\n'),
        throwsFormatException,
      );
    });

    test('organise removes keywords as well as adding them', () {
      final vault = Vault();
      final n = vault.capture('x');
      vault.addKeywords(n.id, ['derivatives', 'exam']);
      CaptureDrop.parse(
        '---\naction: organise\nnote: ${n.id}\nkeywords: [derivative]\n'
        'remove_keywords: [derivatives]\n---\n',
      ).applyTo(vault);
      expect(
        vault.byId(n.id)!.keywords,
        unorderedEquals(['derivative', 'exam']),
      );
    });

    test('reference notes: record only, one per citation key, editable', () {
      final vault = Vault();
      final r = CaptureDrop.parse(
        '---\naction: reference\nauthor: Sonke Ahrens\n'
        'title: How to Take Smart Notes\nyear: 2017\nsource_type: book\n'
        'folder: Sources\n---\n',
      ).applyTo(vault);
      expect(r.summary, contains('ahrens2017'));
      final ref = vault.findReference('ahrens2017')!;
      expect(ref.type, NoteType.reference);
      expect(ref.title, 'How to Take Smart Notes');
      expect(ref.citation!.year, 2017);
      expect(ref.folder, 'Sources');

      // The same key again is refused; so is interpretation in the body.
      expect(
        () => CaptureDrop.parse(
          '---\naction: reference\nauthor: S. Ahrens\ntitle: Again\n'
          'year: 2017\n---\n',
        ).applyTo(vault),
        throwsA(isA<VaultRuleError>()),
      );
      expect(
        () => CaptureDrop.parse(
          '---\naction: reference\ntitle: T\ncitation_key: k\n---\nMy view\n',
        ).applyTo(vault),
        throwsFormatException,
      );

      // Details are corrected through edit; the rest stays.
      final e = CaptureDrop.parse(
        '---\naction: edit\nnote: ${ref.id}\nyear: 2022\nlocator: pp. 1-20\n---\n',
      ).applyTo(vault);
      final c = vault.byId(ref.id)!.citation!;
      expect((c.year, c.locator, c.author), (2022, 'pp. 1-20', 'Sonke Ahrens'));
      expect(e.previous, contains('year: 2017'));
    });

    test('promote and literature drafts change nothing until saved', () {
      final vault = Vault();
      final ref = vault.addReference(
        const Citation(
          author: 'Ahrens',
          title: 'Smart Notes',
          sourceType: 'book',
          citationKey: 'ahrens2017',
        ),
      );
      final lit = CaptureDrop.parse(
        '---\naction: literature\nreference: ahrens2017\n---\nWhat it says.\n',
      ).applyTo(vault);
      expect(lit.draft!.kind, DraftKind.literature);
      expect(lit.draft!.sourceId, ref.id);
      expect(vault.notes, hasLength(1), reason: 'a draft is not a note');

      final f = vault.capture('raw thought');
      final p = CaptureDrop.parse(
        '---\naction: promote\nfrom: ${f.id}\ntitle: Idea\n---\n'
        'One idea in full sentences.\n\n## Links\n'
        '- ${ref.id}: Where the idea comes from\n'
        '- [Raw](note:${ref.id}): duplicate target, last reason wins\n',
      ).applyTo(vault);
      final draft = p.draft!;
      expect(draft.kind, DraftKind.permanent);
      expect(draft.body, 'One idea in full sentences.');
      expect(draft.links, {ref.id: 'duplicate target, last reason wins'});
      expect(vault.notes, hasLength(2));

      // Round trip through the drafts folder's format.
      final back = NoteDraft.parse(draft.toText())!;
      expect(
        (back.sourceId, back.title, back.body),
        (draft.sourceId, draft.title, draft.body),
      );
      expect(back.links, draft.links);

      // No from: the text goes to the Inbox first and the draft grows from it.
      final before = vault.inbox().length;
      final q = CaptureDrop.parse('---\naction: promote\n---\nAnother idea.\n')
          .applyTo(vault);
      expect(vault.inbox(), hasLength(before + 1));
      expect(vault.byId(q.draft!.sourceId)!.body, 'Another idea.');

      // Bad sources and links are refused.
      expect(
        () =>
            CaptureDrop.parse('---\naction: promote\nfrom: ${ref.id}\n---\nX\n')
                .applyTo(vault),
        throwsFormatException,
      );
      expect(
        () => CaptureDrop.parse(
          '---\naction: promote\nfrom: ${f.id}\n---\nX\n\n## Links\n- 404: why\n',
        ).applyTo(vault),
        throwsFormatException,
      );
      expect(
        () => CaptureDrop.parse(
          '---\naction: literature\nreference: nobody2020\n---\nX\n',
        ).applyTo(vault),
        throwsFormatException,
      );
    });

    test('folders are made, renamed and moved', () {
      final vault = Vault();
      final n = vault.capture('x');
      vault.moveToFolder(n.id, 'Calculus/Limit');
      CaptureDrop.parse(
        '---\naction: folder\nfrom: Calculus/Limit\nto: Calculus/Limits\n---\n',
      ).applyTo(vault);
      expect(vault.byId(n.id)!.folder, 'Calculus/Limits');
      CaptureDrop.parse('---\naction: folder\nto: Physics\n---\n')
          .applyTo(vault);
      expect(vault.folders, contains('Physics'));
      expect(
        () =>
            CaptureDrop.parse('---\naction: folder\nfrom: Nope\nto: X\n---\n')
                .applyTo(vault),
        throwsFormatException,
      );
    });

    test('delete removes notes with their links and keeps a copy', () {
      final vault = Vault();
      final f = vault.capture('source');
      final other = vault.capture('other');
      final p = vault.promote(
        f.id,
        title: 'Idea',
        body: 'Body',
        linksTo: const {},
      );
      vault.link(other.id, p.id, 'Needs it');
      expect(vault.inbox().map((n) => n.id), isNot(contains(f.id)));
      final r = CaptureDrop.parse(
        '---\naction: delete\nnotes: [${p.id}]\n---\n',
      ).applyTo(vault);
      expect(vault.byId(p.id), isNull);
      expect(r.summary, contains('2 links'));
      expect(r.previous, contains('Body'));
      expect(r.previous, contains('Needs it'));
      expect(
        vault.inbox().map((n) => n.id),
        contains(f.id),
        reason: 'its fleeting source returns to the Inbox',
      );
      expect(
        () => CaptureDrop.parse('---\naction: delete\n---\n').applyTo(vault),
        throwsFormatException,
      );
    });
  });

  group('importDrops', () {
    late Directory tmp;
    late VaultStore store;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('marksource_capture');
      store = VaultStore(Directory('${tmp.path}${Platform.pathSeparator}Box'));
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    String inCapture(String name) =>
        '${store.captureDir.path}${Platform.pathSeparator}$name';

    test('applies waiting files, moves them, reports failures', () {
      store.ensureCaptureDir();
      File(inCapture('one.md')).writeAsStringSync('First idea');
      File(inCapture('bad.md')).writeAsStringSync('---\naction: nope\n---\n');
      final state = AppState(Vault(), store: store);
      expect(state.importDrops(), 1);
      expect(state.vault.inbox().single.body, 'First idea');
      expect(store.pendingDrops(), isEmpty, reason: 'README is not a drop');
      expect(File(inCapture('done/one.md')).existsSync(), isTrue);
      expect(File(inCapture('failed/bad.md')).existsSync(), isTrue);
      expect(
        File(inCapture('failed/bad.reason.txt')).readAsStringSync(),
        contains('nope'),
      );
      expect(state.notice, contains('added a note to your inbox'));
      expect(state.notice, contains('bad.md'));
      // Applied once only.
      expect(state.importDrops(), 0);
      expect(state.vault.notes, hasLength(1));
      state.dispose();
    });

    test('an edit keeps the previous text beside the done file', () {
      store.ensureCaptureDir();
      final vault = Vault();
      final n = vault.capture('old words');
      File(
        inCapture('fix.md'),
      ).writeAsStringSync('---\naction: edit\nnote: ${n.id}\n---\nnew words\n');
      final state = AppState(vault, store: store);
      expect(state.importDrops(), 1);
      expect(vault.byId(n.id)!.body, 'new words');
      expect(
        File(inCapture('done/fix.previous.md')).readAsStringSync(),
        contains('old words'),
      );
      state.dispose();
    });

    test('a draft waits in drafts/ until saved or dropped', () {
      store.ensureCaptureDir();
      final vault = Vault();
      final f = vault.capture('raw');
      final target = vault.capture('target');
      File(inCapture('idea.md')).writeAsStringSync(
        '---\naction: promote\nfrom: ${f.id}\ntitle: Idea\n'
        'keywords: [later]\nfolder: Ideas\n---\nThe idea.\n\n'
        '## Links\n- ${target.id}: Builds on it\n',
      );
      final state = AppState(vault, store: store);
      state.importDrops();
      expect(vault.notes, hasLength(2), reason: 'nothing saved yet');
      expect(state.noteDrafts, hasLength(1));
      expect(state.notice, contains('top of the Inbox'));
      expect(store.pendingDrops(), isEmpty);

      // A file in drafts/, so it is still there next session.
      expect(store.pendingDrafts(), hasLength(1));

      // Review opens Promote on its source; saving files it away and
      // applies its keywords and folder.
      final d = state.noteDrafts.single;
      state.reviewDraft(d);
      expect(state.promotingNoteId, f.id);
      expect(state.reviewing, d);
      final note = state.promote(
        f.id,
        title: d.draft.title,
        body: d.draft.body,
        linksTo: d.draft.links,
      );
      expect(note.keywords, contains('later'));
      expect(note.folder, 'Ideas');
      expect(state.noteDrafts, isEmpty);
      expect(state.reviewing, isNull);
      expect(File(inCapture('done/idea.md')).existsSync(), isTrue);

      // Dropping one files it away too, with nothing saved.
      File(inCapture('lit.md')).writeAsStringSync(
        '---\naction: promote\nfrom: ${target.id}\n---\nOther.\n\n'
        '## Links\n- ${note.id}: Example of it\n',
      );
      state.importDrops();
      final count = vault.notes.length;
      state.finishNoteDraft(state.noteDrafts.single);
      expect(state.noteDrafts, isEmpty);
      expect(vault.notes, hasLength(count));
      state.dispose();
    });
  });

  group('skills', () {
    test('the skill routes to every mode and points at this slipbox', () {
      final skills = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      expect(skills.keys, skillFiles);
      final main = skills['SKILL.md']!;
      expect(main, startsWith('---\nname: ms\ndescription: '));
      // Claude may use it unasked; writes still need the user's OK.
      expect(main, isNot(contains('disable-model-invocation')));
      expect(main, contains("without the user's\nOK in this chat"));
      for (final file in skillFiles.skip(1)) {
        expect(main, contains('[$file]($file)'), reason: file);
        expect(skills[file], startsWith(skillFileMarker), reason: file);
        expect(skills[file], isNot(contains('/marksource')), reason: file);
      }
      expect(main, contains('C:/Box/Notes/'));
      expect(main, contains('C:/Box/AI/INDEX.md'));
      expect(skills['add.md'], contains('C:/Box/Capture/'));
      expect(skills['explain.md'], contains('Read only'));
      // Notes and AI slipbox are separate modes.
      expect(skills['add.md'], isNot(contains('C:/Box/AI/inbox')));
      expect(skills['remember.md'], contains('C:/Box/AI/inbox/'));
      // Entries are written to be read cold, in few tokens.
      expect(skills['remember.md'], contains('Answer first'));
      expect(inboxReadme, contains('read cold'));
      expect(skills['link.md'], contains('action: link'));
      expect(skills['tidy.md'], contains('action: edit'));
      for (final name in ['add.md', 'tidy.md']) {
        expect(skills[name], contains('gif (animates), webp, bmp, svg'));
        expect(skills[name], contains('[File: name.ext](files/name.ext)'));
      }
      // Add writes every note type; literature and permanent as drafts.
      for (final action in [
        'action: reference',
        'action: literature',
        'action: promote',
      ]) {
        expect(skills['add.md'], contains(action));
      }
      expect(skills['add.md'], contains('drafts, never saved by you'));
      // How to title and write each type, with skeletons.
      expect(skills['add.md'], contains('complete, affirmative claim'));
      expect(skills['tidy.md'], contains('title rules in add.md'));
      // Tidy edits and deletes, after approval.
      for (final action in [
        'action: folder',
        'action: delete',
        'remove_keywords',
        'remove_tags',
        '.previous.md',
      ]) {
        expect(skills['tidy.md'], contains(action));
      }
    });

    test('the writing guide reaches add, tidy and explain exactly', () {
      final skills = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      for (final name in ['add.md', 'tidy.md', 'explain.md']) {
        final text = skills[name]!;
        expect(text, contains('How notes are written in Marksource'));
        expect(text, contains(r'`$x^2$`'), reason: 'dollars kept');
        expect(text, contains(r'\begin{aligned}'), reason: 'backslash kept');
        expect(text, contains(r'`a &= b \\`'));
        expect(text, contains('[text](note:<id>)'));
        expect(text, contains('C:/Box/files/'));
        expect(text, isNot(contains('{s}')));
      }
      expect(skills['add.md'], contains('You cannot draw'));
      expect(skills['SKILL.md'], contains(r'(\int, \sqrt)'));
    });

    test(
      'Capture README: an old one of ours is refreshed, the user\'s kept',
      () {
        final tmp = Directory.systemTemp.createTempSync('marksource_readme');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final store = VaultStore(tmp);
        store.captureDir.createSync();
        final readme = File('${store.captureDir.path}/README.md');
        readme.writeAsStringSync(
          '# Capture\n\nDrop Markdown files here and Marksource picks them up '
          '(an older version).',
        );
        store.ensureCaptureDir();
        expect(readme.readAsStringSync(), captureReadme);
        readme.writeAsStringSync('# My own notes about Capture');
        store.ensureCaptureDir();
        expect(readme.readAsStringSync(), '# My own notes about Capture');
      },
    );

    test('install writes them all; one not ours is left alone', () {
      final tmp = Directory.systemTemp.createTempSync('marksource_skills');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final sep = Platform.pathSeparator;
      final files = {
        for (final f in skillFiles) f: File('${tmp.path}${sep}ms$sep$f'),
      };
      final here = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      expect(skillsStatus(files, here), SkillStatus.missing);
      expect(installClaudeSkills(files, here), isNull);
      expect(skillsStatus(files, here), SkillStatus.current);
      // Pointing at another slipbox: stale.
      final there = buildClaudeSkills('C:/Other', 'C:/Other/AI');
      expect(skillsStatus(files, there), SkillStatus.stale);
      // A user's own file in one slot is never overwritten.
      files['explain.md']!.writeAsStringSync('mine');
      expect(skillsStatus(files, here), SkillStatus.foreign);
      expect(installClaudeSkills(files, there), contains('left alone'));
      expect(files['explain.md']!.readAsStringSync(), 'mine');
      expect(files['add.md']!.readAsStringSync(), contains('C:/Other'));
    });

    test('old /marksource commands are replaced by /ms', () {
      final tmp = Directory.systemTemp.createTempSync('marksource_skill_old');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final sep = Platform.pathSeparator;
      File old(String n) => File('${tmp.path}$sep$n${sep}SKILL.md');
      final legacy = [for (final n in legacySkillNames) old(n)];
      for (final n in ['zettel-vault', 'marksource', 'marksource-fetch']) {
        old(n)
          ..createSync(recursive: true)
          ..writeAsStringSync('---\nname: $n\n---\nold');
      }
      // Someone else's skill under an old name is left alone.
      old('marksource-add')
        ..createSync(recursive: true)
        ..writeAsStringSync('someone else');
      final files = {
        for (final f in skillFiles) f: File('${tmp.path}${sep}ms$sep$f'),
      };
      final here = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      // Only old copies: offered as an update, not a fresh install.
      expect(skillsStatus(files, here, legacy: legacy), SkillStatus.stale);
      expect(installClaudeSkills(files, here, legacy: legacy), isNull);
      expect(skillsStatus(files, here, legacy: legacy), SkillStatus.current);
      expect(old('marksource').parent.existsSync(), isFalse);
      expect(old('zettel-vault').parent.existsSync(), isFalse);
      expect(old('marksource-fetch').parent.existsSync(), isFalse);
      expect(old('marksource-add').readAsStringSync(), 'someone else');
    });
  });
}

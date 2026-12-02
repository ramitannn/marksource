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
        () => CaptureDrop.parse('---\naction: delete\n---\nx'),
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
  });

  group('importDrops', () {
    late Directory tmp;
    late VaultStore store;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('zettel_capture');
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
  });

  group('skills', () {
    test('four skills, each named for its command and this slipbox', () {
      final skills = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      expect(skills.keys, skillNames);
      for (final MapEntry(:key, :value) in skills.entries) {
        expect(value, contains('name: $key\n'));
      }
      expect(skills['marksource-add'], contains('C:/Box/Capture/'));
      expect(skills['marksource-add'], contains('disable-model-invocation'));
      expect(skills['marksource-fetch'], contains('C:/Box/Notes/'));
      expect(skills['marksource-explain'], contains('Read only'));
    });

    test('install writes all four; one not ours is left alone', () {
      final tmp = Directory.systemTemp.createTempSync('zettel_skills');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final files = {
        for (final n in skillNames)
          n: File(
            '${tmp.path}/$n/SKILL.md'.replaceAll('/', Platform.pathSeparator),
          ),
      };
      final here = buildClaudeSkills('C:/Box', 'C:/Box/AI');
      expect(skillsStatus(files, here), SkillStatus.missing);
      expect(installClaudeSkills(files, here), isNull);
      expect(skillsStatus(files, here), SkillStatus.current);
      // Pointing at another slipbox: stale.
      final there = buildClaudeSkills('C:/Other', 'C:/Other/AI');
      expect(skillsStatus(files, there), SkillStatus.stale);
      // A user's own file in one slot is never overwritten.
      files['marksource-explain']!.writeAsStringSync('mine');
      expect(skillsStatus(files, here), SkillStatus.foreign);
      expect(installClaudeSkills(files, there), contains('left alone'));
      expect(files['marksource-explain']!.readAsStringSync(), 'mine');
      expect(
        files['marksource-fetch']!.readAsStringSync(),
        contains('C:/Other'),
      );
    });
  });
}

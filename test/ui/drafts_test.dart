import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/sample_vault.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/store.dart';
import 'package:material_ui/material_ui.dart';

class _Files implements FileActions {
  final revealed = <String>[];
  @override
  Future<String?> pickPdf() async => null;
  @override
  Future<String?> pickImage() async => null;
  @override
  Future<String?> pickFolder() async => null;
  @override
  Future<String?> pickAttachment() async => null;
  @override
  Future<void> reveal(String path) async => revealed.add(path);
  @override
  Future<void> open(String path) async {}
  @override
  bool exists(String path) => true;
  @override
  bool get canOpenExternally => true;
}

void main() {
  for (final size in const [Size(900, 600), Size(1440, 900)]) {
    testWidgets('drafts: start, add linked notes, bridge, reorder, export '
        'at ${size.width.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dir = Directory.systemTemp.createTempSync('ms-drafts');
      addTearDown(() => dir.deleteSync(recursive: true));
      final vault = addCalculusSample(Vault());
      final files = _Files();
      final state = AppState(vault, store: VaultStore(dir), files: files)
        ..select(Section.drafts);
      await tester.pumpWidget(MarksourceApp(state: state));
      await tester.pumpAndSettle();
      expect(
        find.text('No drafts yet. Start one from a permanent note.'),
        findsOneWidget,
      );

      // Start from a permanent note that has links.
      final start = vault.notes.firstWhere(
        (n) =>
            n.type == NoteType.permanent &&
            vault.links.any(
              (l) =>
                  (l.fromId == n.id &&
                      vault.byId(l.toId)?.type == NoteType.permanent) ||
                  (l.toId == n.id &&
                      vault.byId(l.fromId)?.type == NoteType.permanent),
            ),
      );
      await tester.tap(find.byKey(const Key('draft-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('draft-pick-${start.id}')));
      await tester.pumpAndSettle();
      final o = vault.outlines.single;
      expect(state.openOutlineId, o.id);
      expect(find.byKey(Key('draft-part-${start.id}')), findsOneWidget);

      // A linked permanent note is offered; adding it appends it.
      final add = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('draft-add-') &&
            (w.key! as ValueKey<String>).value != 'draft-add-any',
      );
      expect(add, findsWidgets);
      await tester.ensureVisible(add.first);
      await tester.tap(add.first);
      await tester.pumpAndSettle();
      expect(o.parts, hasLength(2));
      final second = o.parts[1].noteId;

      // Bridge text is saved on the part.
      await tester.enterText(
        find.byKey(Key('draft-bridge-$second')),
        'From there:',
      );
      await tester.pump();
      expect(o.parts[1].bridge, 'From there:');

      // Reorder, then export.
      vault.moveInOutline(o.id, 1, 0);
      await tester.pumpAndSettle();
      expect(o.parts.first.noteId, second);
      await tester.tap(find.byKey(const Key('draft-export')));
      await tester.pumpAndSettle();
      final out = Directory('${dir.path}/Writing').listSync().single as File;
      final text = out.readAsStringSync();
      expect(text, startsWith('# ${o.title}\n'));
      expect(text, contains('From there:'));
      expect(File(files.revealed.single).readAsStringSync(), text);
      // A second export never overwrites the first.
      await tester.tap(find.byKey(const Key('draft-export')));
      await tester.pumpAndSettle();
      expect(Directory('${dir.path}/Writing').listSync(), hasLength(2));

      // Back to the list, then delete the draft (the notes stay).
      await tester.tap(find.byKey(const Key('draft-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('draft-row-${o.id}')), findsOneWidget);
      await tester.tap(find.byKey(Key('draft-delete-${o.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('draft-delete-ok')));
      await tester.pumpAndSettle();
      expect(vault.outlines, isEmpty);
      expect(vault.byId(start.id), isNotNull);
      state.flushSaves();
    });
  }
}

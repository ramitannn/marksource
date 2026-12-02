import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';

void main() {
  group('Vault.unlink', () {
    test('removes a reasoned link, never the app\'s own', () {
      final v = Vault();
      final a = v.capture('A');
      final b = v.capture('B');
      v.link(a.id, b.id, 'because');
      v.unlink(a.id, b.id);
      expect(v.outgoing(a.id), isEmpty);
      expect(() => v.unlink(a.id, b.id), throwsA(isA<VaultRuleError>()));
    });

    test('a permanent note keeps its last link', () {
      final v = Vault();
      final x = v.capture('x');
      final y = v.capture('y');
      final p = v.promote(
        x.id,
        title: 'Idea',
        body: 'Idea',
        linksTo: {y.id: 'supports'},
      );
      expect(v.whyKeepLink(p.id, y.id), contains('at least one link'));
      expect(() => v.unlink(p.id, y.id), throwsA(isA<VaultRuleError>()));
      expect(v.whyKeepLink(p.id, x.id), isNotNull, reason: 'derived from');
    });
  });

  group('links follow the text while editing', () {
    late AppState state;
    late Note a, b;
    setUp(() {
      state = AppState(Vault());
      a = state.vault.capture('Note A');
      b = state.vault.capture('Note B');
      state.open(a.id);
      state.startEdit();
    });
    tearDown(() => state.dispose());

    test('a link put in the text then erased is gone on save', () {
      state.vault.link(a.id, b.id, 'yes'); // what Link note does
      state.saveEdit(a.id, body: 'Note A, link erased');
      expect(state.vault.outgoing(a.id), isEmpty);
    });

    test('a link still in the text stays', () {
      state.vault.link(a.id, b.id, 'yes');
      state.saveEdit(a.id, body: 'See ${noteLinkMarkdown('B', b.id)}');
      expect(state.vault.outgoing(a.id).single.toId, b.id);
    });

    test('cancelling drops links made during the edit', () {
      state.vault.link(a.id, b.id, 'yes');
      state.cancelEdit();
      expect(state.vault.outgoing(a.id), isEmpty);
    });

    test('a link made earlier without inline text is left alone', () {
      state.cancelEdit();
      state.vault.link(a.id, b.id, 'Add link');
      state.startEdit();
      state.saveEdit(a.id, body: 'Rewritten');
      expect(state.vault.outgoing(a.id), hasLength(1));
    });

    test('erasing an inline link saved earlier removes its link', () {
      state.vault.link(a.id, b.id, 'yes');
      state.saveEdit(a.id, body: 'See ${noteLinkMarkdown('B', b.id)}');
      state.startEdit();
      state.saveEdit(a.id, body: 'See B');
      expect(state.vault.outgoing(a.id), isEmpty);
    });
  });
}

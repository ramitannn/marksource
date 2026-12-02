// ignore_for_file: avoid_print
import 'package:marksource/core/vault.dart';

void main() {
  final vault = Vault();

  final ref = vault.addReference(
    const Citation(
      author: 'Sonke Ahrens',
      title: 'How to Take Smart Notes',
      year: 2017,
      sourceType: 'book',
      citationKey: 'ahrens2017',
    ),
  );

  final lit = vault.addLiterature(
    'Notes should be written in your own words.',
    referenceId: ref.id,
  );

  print('Backlinks to the book:');
  for (final n in vault.backlinks(ref.id)) {
    print('- ${n.body}');
  }

  final fleeting = vault.capture('Rewriting forces understanding.');
  print('\nInbox: ${vault.inbox().length} note(s)');

  // Rule check: promotion without a link must fail.
  try {
    vault.promote(
      fleeting.id,
      title: 'Rewriting',
      body: 'Rewriting forces understanding.',
      linksTo: {},
    );
  } on VaultRuleError catch (e) {
    print('Blocked as expected: ${e.message}');
  }

  final perm = vault.promote(
    fleeting.id,
    title: 'Rewriting tests understanding',
    body: 'If you cannot restate an idea in your own words, you do not yet understand it.',
    linksTo: {lit.id: 'Explains why own-words notes matter'},
  );
  vault.addKeywords(perm.id, ['Learning', 'writing']);

  print('Inbox after promotion: ${vault.inbox().length} note(s)');
  print('By keyword "learning": ${vault.byKeyword('learning')}');
  print('\nGather from permanent note:');
  for (final n in vault.gather(perm.id)) {
    print('- $n');
  }

  // Rule check: duplicate reference must fail.
  try {
    vault.addReference(
      const Citation(
        author: 'Sonke Ahrens',
        title: 'How to Take Smart Notes',
        sourceType: 'book',
        citationKey: 'ahrens2017',
      ),
    );
  } on VaultRuleError catch (e) {
    print('\nBlocked as expected: ${e.message}');
  }
}

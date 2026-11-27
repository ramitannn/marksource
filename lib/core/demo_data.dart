import 'package:zettel_app/core/vault.dart';

/// Sample notes so the UI is not empty. Temporary: remove once JSON
/// persistence (build step 6) loads a real vault.
Vault demoVault() {
  final v = Vault();

  final ref = v.addReference(
    const Citation(
      author: 'Sonke Ahrens',
      title: 'How to Take Smart Notes',
      year: 2017,
      sourceType: 'book',
      citationKey: 'ahrens2017',
    ),
  );
  final lit1 = v.addLiterature(
    'Notes should be written in your own words, not copied.',
    referenceId: ref.id,
  );
  final lit2 = v.addLiterature(
    'The slip-box is a thinking partner: value comes from links, not from collecting.',
    referenceId: ref.id,
  );

  final f1 = v.capture('Rewriting forces understanding.');
  v.capture('Is a link without a reason just a tag?');
  v.capture('Look up Luhmann branching ids (1, 1a, 1a1).');

  final p1 = v.promote(
    f1.id,
    title: 'Rewriting tests understanding',
    body:
        'If you cannot restate an idea in your own words, you do not yet '
        'understand it. Rewriting is the **test**, not a chore.\n\n'
        'Signs you have not understood it yet:\n\n'
        '- you reach for the original wording\n'
        '- you cannot say why it matters\n\n'
        '> Writing is not the outcome of thinking; it is the medium.',
    linksTo: {lit1.id: 'Explains why own-words notes matter'},
  );
  v.link(p1.id, lit2.id, 'Understanding is what makes links possible');
  v.addKeywords(p1.id, ['learning', 'writing']);

  return v;
}

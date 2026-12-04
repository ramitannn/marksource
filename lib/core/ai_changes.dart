/// Changes to existing AI slipbox entries, handed to the app as files in
/// `AI/inbox/` with an `action:` line (by /marksource-connect and
/// /marksource-organize, after the user approved them in chat). Applied as
/// soon as they arrive, like Capture drops; files without an action stay
/// suggestions for new entries ([AiProposal]). The AI slipbox has no
/// own-words rule, so an edit may change any entry's text.
///
/// ```
/// ---
/// action: organise        # folder, tags added, kind
/// entry: ai1764670000000000
/// folder: VFX/Keying
/// tags: [compositing]
/// ---
///
/// ---
/// action: link            # related entries, reason optional
/// from: ai1764670000000000
/// to: ai1764670000000001
/// reason: The method this feature implements
/// ---
///
/// ---
/// action: edit            # any of title, when_to_use, and the body below
/// entry: ai1764670000000000
/// when_to_use: Pulling a clean matte from green screen footage
/// ---
/// The whole new body (left out: the body stays as it was).
/// ```
library;

import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/capture_drops.dart';

enum AiChangeAction { organise, link, edit }

class AiChange {
  const AiChange._(this.action, this.fields, this.body);

  final AiChangeAction action;
  final Map<String, String> fields;
  final String body;

  /// The change in [text], or null when it has no `action:` line (a
  /// suggested new entry). An unknown action is an error, not a guess.
  static AiChange? parse(String text) {
    final (:fields, :body) = parseFrontMatter(text);
    final raw = fields['action'];
    if (raw == null || raw.isEmpty) return null;
    final action = switch (raw.toLowerCase()) {
      'organise' || 'organize' || 'move' => AiChangeAction.organise,
      'link' || 'connect' => AiChangeAction.link,
      'edit' || 'rewrite' => AiChangeAction.edit,
      final other => throw FormatException('Unknown action "$other"'),
    };
    return AiChange._(action, fields, body.trim());
  }

  /// Applies the change to [ai]; returns what changed, in a few words.
  /// Throws [FormatException] or [AiVaultError], leaving [ai] as it was.
  String applyTo(AiVault ai) {
    switch (action) {
      case AiChangeAction.organise:
        final e = _entry(ai, fields['entry'] ?? fields['id'], 'entry');
        final folder = fields['folder'];
        final tags = frontMatterList(fields['tags']);
        final kind = fields['kind'];
        if ((folder ?? '').isEmpty && tags.isEmpty && (kind ?? '').isEmpty) {
          throw const FormatException(
            'Nothing to change: no folder, tags or kind',
          );
        }
        // The folder first: a bad name throws before anything changed.
        if ((folder ?? '').isNotEmpty) ai.moveToFolder(e.id, folder);
        if (tags.isNotEmpty || (kind ?? '').isNotEmpty) {
          ai.update(
            e.id,
            kind: (kind ?? '').isEmpty ? e.kind : AiKind.fromSlug(kind),
            title: e.title,
            hook: e.hook,
            body: e.body,
            tags: {...e.tags, ...tags},
            attachments: e.attachments,
          );
        }
        return 'organised "${e.title}"';
      case AiChangeAction.link:
        final from = _entry(ai, fields['from'] ?? fields['entry'], 'from');
        final to = _entry(ai, fields['to'], 'to');
        ai.link(from.id, to.id, fields['reason'] ?? '');
        return 'linked "${from.title}" to "${to.title}"';
      case AiChangeAction.edit:
        final e = _entry(ai, fields['entry'] ?? fields['id'], 'entry');
        final title = fields['title'];
        final hook = fields['when_to_use'] ?? fields['hook'];
        if ((title ?? '').isEmpty && (hook ?? '').isEmpty && body.isEmpty) {
          throw const FormatException(
            'Nothing to change: no title, when_to_use or body',
          );
        }
        ai.update(
          e.id,
          kind: e.kind,
          title: (title ?? '').isEmpty ? e.title : title!,
          hook: (hook ?? '').isEmpty ? e.hook : hook!,
          body: body.isEmpty ? e.body : body,
          tags: e.tags,
          attachments: e.attachments,
        ); // validates title and hook
        return 'edited "${e.title}"';
    }
  }

  static AiEntry _entry(AiVault ai, String? id, String field) {
    if (id == null || id.isEmpty) {
      throw FormatException('This file needs $field: <entry id>');
    }
    return ai.byId(id) ?? (throw FormatException('No entry with id $id'));
  }
}

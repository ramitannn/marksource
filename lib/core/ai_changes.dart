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
///
/// ---
/// action: folder          # rename or move a folder (to: only: create)
/// from: VFX/Key
/// to: VFX/Keying
/// ---
///
/// ---
/// action: delete          # entries, with their links
/// entries: [ai1764670000000000]
/// ---
/// ```
///
/// organise also takes `remove_tags`. Organise, edit and delete keep the
/// entry as it was beside the done file (`.previous.md`).
library;

import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/capture_drops.dart';

enum AiChangeAction { organise, link, edit, folder, delete }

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
      'edit' || 'rewrite' || 'retitle' => AiChangeAction.edit,
      'folder' || 'rename-folder' => AiChangeAction.folder,
      'delete' || 'remove' => AiChangeAction.delete,
      final other => throw FormatException('Unknown action "$other"'),
    };
    return AiChange._(action, fields, body.trim());
  }

  /// Applies the change to [ai]; returns what changed, in a few words, and
  /// the entries as they were. Throws [FormatException] or [AiVaultError],
  /// leaving [ai] as it was.
  DropResult applyTo(AiVault ai) {
    switch (action) {
      case AiChangeAction.organise:
        final e = _entry(ai, fields['entry'] ?? fields['id'], 'entry');
        final folder = fields['folder'];
        final tags = frontMatterList(fields['tags']);
        final remove = frontMatterList(
          fields['remove_tags'] ?? fields['remove_keywords'],
        ).map((t) => t.toLowerCase()).toSet();
        final kind = fields['kind'];
        if ((folder ?? '').isEmpty &&
            tags.isEmpty &&
            remove.isEmpty &&
            (kind ?? '').isEmpty) {
          throw const FormatException(
            'Nothing to change: no folder, tags or kind',
          );
        }
        final previous = aiEntrySnapshot(e);
        // The folder first: a bad name throws before anything changed.
        if ((folder ?? '').isNotEmpty) ai.moveToFolder(e.id, folder);
        if (tags.isNotEmpty || remove.isNotEmpty || (kind ?? '').isNotEmpty) {
          ai.update(
            e.id,
            kind: (kind ?? '').isEmpty ? e.kind : AiKind.fromSlug(kind),
            title: e.title,
            hook: e.hook,
            body: e.body,
            tags: {
              ...e.tags.where((t) => !remove.contains(t.toLowerCase())),
              ...tags,
            },
            attachments: e.attachments,
          );
        }
        return DropResult('organised "${e.title}"', previous: previous);
      case AiChangeAction.link:
        final from = _entry(ai, fields['from'] ?? fields['entry'], 'from');
        final to = _entry(ai, fields['to'], 'to');
        ai.link(from.id, to.id, fields['reason'] ?? '');
        return DropResult('linked "${from.title}" to "${to.title}"');
      case AiChangeAction.folder:
        final from = (fields['from'] ?? '').trim();
        final to = (fields['to'] ?? fields['folder'] ?? '').trim();
        if (to.isEmpty) {
          throw const FormatException('A folder file needs to: <folder>');
        }
        if (from.isEmpty) {
          return DropResult('made the folder ${ai.createFolder(to)}');
        }
        ai.renameFolder(from, to);
        return DropResult('moved the folder $from to $to');
      case AiChangeAction.delete:
        final ids = {
          ...frontMatterList(fields['entries']),
          ?fields['entry'],
          ?fields['id'],
        }..removeWhere((id) => id.trim().isEmpty);
        if (ids.isEmpty) {
          throw const FormatException(
            'A delete file needs entries: [<id>, ...]',
          );
        }
        final gone = [for (final id in ids) _entry(ai, id, 'entries')];
        final previous = gone
            .map(aiEntrySnapshot)
            .join('\n<!-- next entry -->\n\n');
        for (final e in gone) {
          ai.delete(e.id);
        }
        return DropResult(
          gone.length == 1
              ? 'deleted "${gone.single.title}"'
              : 'deleted ${gone.length} entries',
          previous: previous,
        );
      case AiChangeAction.edit:
        final e = _entry(ai, fields['entry'] ?? fields['id'], 'entry');
        final title = fields['title'];
        final hook = fields['when_to_use'] ?? fields['hook'];
        if ((title ?? '').isEmpty && (hook ?? '').isEmpty && body.isEmpty) {
          throw const FormatException(
            'Nothing to change: no title, when_to_use or body',
          );
        }
        final previous = aiEntrySnapshot(e);
        ai.update(
          e.id,
          kind: e.kind,
          title: (title ?? '').isEmpty ? e.title : title!,
          hook: (hook ?? '').isEmpty ? e.hook : hook!,
          body: body.isEmpty ? e.body : body,
          tags: e.tags,
          attachments: e.attachments,
        ); // validates title and hook
        return DropResult('edited "${e.title}"', previous: previous);
    }
  }

  static AiEntry _entry(AiVault ai, String? id, String field) {
    if (id == null || id.isEmpty) {
      throw FormatException('This file needs $field: <entry id>');
    }
    return ai.byId(id) ?? (throw FormatException('No entry with id $id'));
  }
}

/// An entry as Markdown, kept beside a done change so it can be restored
/// by hand (Add entry in the app, or a suggestion in AI/inbox/).
String aiEntrySnapshot(AiEntry e) {
  String q(String s) => '"${s.replaceAll('"', "'").replaceAll('\n', ' ')}"';
  final out = StringBuffer('---\n')
    ..writeln('id: ${e.id}')
    ..writeln('title: ${q(e.title)}')
    ..writeln('kind: ${e.kind.slug}')
    ..writeln('when_to_use: ${q(e.hook)}');
  if (e.folder != null) out.writeln('folder: ${q(e.folder!)}');
  if (e.tags.isNotEmpty) out.writeln('tags: [${e.tags.map(q).join(', ')}]');
  if (e.links.isNotEmpty) {
    out.writeln('related: [${e.links.map((l) => q(l.to)).join(', ')}]');
  }
  out
    ..writeln('---')
    ..writeln(e.body);
  if (e.attachments.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Attachments');
    for (final a in e.attachments) {
      out.writeln('- ${a.path}: ${a.summary.replaceAll('\n', ' ')}');
    }
  }
  return out.toString();
}

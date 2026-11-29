import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/note/link_picker.dart';
import 'package:zettel_app/ui/theme.dart';

/// Adds reasoned links from [note] to existing notes.
class AddLinksDialog extends StatefulWidget {
  const AddLinksDialog({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  State<AddLinksDialog> createState() => _AddLinksDialogState();
}

class _AddLinksDialogState extends State<AddLinksDialog> {
  final _links = <LinkDraft>[];
  String? _error;

  @override
  void dispose() {
    for (final d in _links) {
      d.dispose();
    }
    super.dispose();
  }

  void _save() {
    final vault = widget.state.vault;
    try {
      for (final e in linksAsMap(_links).entries) {
        vault.link(widget.note.id, e.key, e.value);
      }
      Navigator.of(context).pop();
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vault = widget.state.vault;
    final alreadyLinked = {
      widget.note.id,
      for (final l in vault.outgoing(widget.note.id)) l.toId,
    };
    final ready = linksReady(_links);

    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Add links', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinkPicker(
                state: widget.state,
                drafts: _links,
                exclude: alreadyLinked,
                onChanged: () => setState(() {}),
              ),
              if (_error != null || (!ready && _links.isNotEmpty)) ...[
                const SizedBox(height: 8),
                Text(
                  _error ?? linksProblem(_links)!,
                  style: _error != null
                      ? TextStyle(color: Palette.danger, fontSize: 13)
                      : TextStyles.body,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('links-save'),
          onPressed: ready ? _save : null,
          child: Text(_links.length > 1 ? 'Add links' : 'Add link'),
        ),
      ],
    );
  }
}

/// Writes a literature note for one reference. The vault links it to the
/// reference automatically ("cites").
class LiteratureDialog extends StatefulWidget {
  const LiteratureDialog({
    super.key,
    required this.state,
    required this.reference,
  });

  final AppState state;
  final Note reference;

  @override
  State<LiteratureDialog> createState() => _LiteratureDialogState();
}

class _LiteratureDialogState extends State<LiteratureDialog> {
  final _body = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  void _save() {
    try {
      widget.state.vault.addLiterature(
        _body.text.trim(),
        referenceId: widget.reference.id,
      );
      Navigator.of(context).pop();
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Literature note', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'From: ${widget.reference.title}',
              style: TextStyles.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('literature-body'),
              controller: _body,
              autofocus: true,
              minLines: 6,
              maxLines: 14,
              style: TextStyles.reading,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText:
                    'What does the source say? Short, and in your own words. '
                    'Add a page number if it helps.',
                contentPadding: EdgeInsets.all(16),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Palette.danger, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('literature-save'),
          onPressed: _body.text.trim().isEmpty ? null : _save,
          child: const Text('Save literature note'),
        ),
      ],
    );
  }
}

/// Picks the note an inline link in [note]'s text points to, and returns
/// its id. An inline link is only a place in the text: the connection is a
/// reasoned [Link], so the choice is either a note [note] already links to,
/// or a new note with a reason, which is linked here and now.
class NoteLinkDialog extends StatefulWidget {
  const NoteLinkDialog({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  State<NoteLinkDialog> createState() => _NoteLinkDialogState();
}

class _NoteLinkDialogState extends State<NoteLinkDialog> {
  final _links = <LinkDraft>[];
  String? _error;

  @override
  void dispose() {
    for (final d in _links) {
      d.dispose();
    }
    super.dispose();
  }

  void _linkNew() {
    final d = _links.single;
    try {
      widget.state.vault.link(widget.note.id, d.targetId, d.reason.text);
      Navigator.of(context).pop(d.targetId);
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vault = widget.state.vault;
    final outgoing = vault.outgoing(widget.note.id);
    // Fleeting notes are never link targets, so not inline ones either.
    final existing = [
      for (final l in outgoing)
        if (vault.byId(l.toId) case final t? when t.type != NoteType.fleeting)
          (target: t, reason: l.reason),
    ];
    final ready = linksReady(_links);

    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Link a note in the text', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (existing.isNotEmpty) ...[
                Text('Already linked', style: TextStyles.groupLabel),
                const SizedBox(height: 6),
                for (final e in existing)
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    child: InkWell(
                      key: Key('inline-link-existing-${e.target.id}'),
                      borderRadius: BorderRadius.circular(6),
                      hoverColor: Palette.hover,
                      onTap: () => Navigator.of(context).pop(e.target.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              e.target.type.icon,
                              size: 16,
                              color: Palette.faint,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.target.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyles.body,
                                  ),
                                  Text(
                                    e.reason,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyles.meta,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Text('Or link a new note', style: TextStyles.groupLabel),
                const SizedBox(height: 6),
              ],
              LinkPicker(
                state: widget.state,
                drafts: _links,
                single: true,
                exclude: {
                  widget.note.id,
                  for (final e in existing) e.target.id,
                },
                onChanged: () => setState(() {}),
              ),
              if (_error != null || (!ready && _links.isNotEmpty)) ...[
                const SizedBox(height: 8),
                Text(
                  _error ?? linksProblem(_links)!,
                  style: _error != null
                      ? TextStyle(color: Palette.danger, fontSize: 13)
                      : TextStyles.body,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('inline-link-insert'),
          onPressed: ready ? _linkNew : null,
          child: const Text('Link and insert'),
        ),
      ],
    );
  }
}

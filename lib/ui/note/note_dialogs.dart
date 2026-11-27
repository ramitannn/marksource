import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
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
      title: const Text('Add links', style: TextStyles.pageTitle),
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
                      ? const TextStyle(color: Color(0xFFE08A7A), fontSize: 13)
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
      title: const Text('Literature note', style: TextStyles.pageTitle),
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
                style: const TextStyle(color: Color(0xFFE08A7A), fontSize: 13),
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

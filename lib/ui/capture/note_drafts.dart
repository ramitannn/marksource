import 'package:marksource/app_state.dart';
import 'package:marksource/core/capture_drops.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/notes/note_dialogs.dart';
import 'package:material_ui/material_ui.dart';

/// Permanent and literature notes Claude drafted (`Capture/drafts/`), shown
/// above the Inbox. Review opens one filled in (Promote, or the literature
/// dialog), where the owner changes it and saves; x drops it. Nothing is in
/// the slipbox until it is saved.
class NoteDrafts extends StatelessWidget {
  const NoteDrafts({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final drafts = state.noteDrafts;
    if (drafts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Container(
        key: const Key('note-drafts'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: Palette.surface,
          borderRadius: BorderRadius.circular(Radii.medium),
          border: Border.all(color: Palette.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              child: Text(
                drafts.length == 1
                    ? 'Drafted by Claude: review and save'
                    : '${drafts.length} drafts by Claude: review and save',
                style: TextStyles.groupLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final d in drafts) _DraftRow(state: state, draft: d),
          ],
        ),
      ),
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({required this.state, required this.draft});

  final AppState state;
  final PendingDraft draft;

  bool get _permanent => draft.draft.kind == DraftKind.permanent;

  String get _label {
    final d = draft.draft;
    if (d.title.trim().isNotEmpty) return d.title.trim();
    return plainPreview(d.body);
  }

  void _review(BuildContext context) {
    if (_permanent) {
      state.reviewDraft(draft);
      return;
    }
    final ref = state.vault.byId(draft.draft.sourceId);
    if (ref == null) return;
    showDialog<void>(
      context: context,
      builder: (_) =>
          LiteratureDialog(state: state, reference: ref, draft: draft),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = _permanent ? NoteType.permanent : NoteType.literature;
    final from = state.vault.byId(draft.draft.sourceId);
    final fromLabel = from == null
        ? ''
        : from.title.trim().isNotEmpty
        ? from.title.trim()
        : plainPreview(from.body);
    final key = draft.path.split(RegExp(r'[\\/]')).last;
    return InkWell(
      key: Key('note-draft-$key'),
      onTap: () => _review(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Icon(type.icon, size: 16, color: Palette.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _label,
                    style: TextStyles.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _permanent
                        ? 'Permanent note from: $fromLabel'
                        : 'Literature note on: $fromLabel',
                    style: TextStyles.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TextButton(
              key: Key('note-draft-review-$key'),
              onPressed: () => _review(context),
              child: const Text('Review', maxLines: 1),
            ),
            IconButton(
              key: Key('note-draft-drop-$key'),
              tooltip: 'Drop this draft',
              visualDensity: VisualDensity.compact,
              onPressed: () => state.finishNoteDraft(draft),
              icon: const Icon(Icons.close, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}

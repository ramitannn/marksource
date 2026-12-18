import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One link being drafted: a target note plus the reason it connects.
class LinkDraft {
  LinkDraft(this.targetId);

  final String targetId;
  final reason = TextEditingController();

  void dispose() => reason.dispose();
}

/// True when there is at least one link and every link has a reason.
bool linksReady(List<LinkDraft> drafts) =>
    drafts.isNotEmpty && drafts.every((d) => d.reason.text.trim().isNotEmpty);

/// Why [linksReady] is false, in words for the user; null when ready.
///
/// [required] false allows no links at all (the vault's first permanent
/// note, when there is nothing to link to); links that are added still
/// need reasons.
String? linksProblem(List<LinkDraft> drafts, {bool required = true}) {
  if (drafts.isEmpty) {
    return required ? 'Add at least one link to an existing note.' : null;
  }
  if (drafts.any((d) => d.reason.text.trim().isEmpty)) {
    return 'Every link needs a reason.';
  }
  return null;
}

Map<String, String> linksAsMap(List<LinkDraft> drafts) => {
  for (final d in drafts) d.targetId: d.reason.text.trim(),
};

/// Finds notes to link to and collects a reason for each. The parent owns
/// [drafts] (and disposes them); this widget adds and removes entries and
/// calls [onChanged] after any change, including typing a reason.
/// Every note type is offered, fleeting ones included.
class LinkPicker extends StatefulWidget {
  const LinkPicker({
    super.key,
    required this.state,
    required this.drafts,
    required this.onChanged,
    this.exclude = const {},
    this.single = false,
    this.askReason = true,
    this.idleLimit = 6,
  });

  final AppState state;
  final List<LinkDraft> drafts;
  final VoidCallback onChanged;
  final Set<String> exclude;

  /// True picks one note only: the search hides once a note is chosen.
  final bool single;

  /// False picks notes without a reason field (draft links typed on
  /// Capture, which get their reasons when the note is promoted).
  final bool askReason;

  /// How many recent notes to offer before anything is searched; a search
  /// shows up to six matches.
  final int idleLimit;

  @override
  State<LinkPicker> createState() => _LinkPickerState();
}

class _LinkPickerState extends State<LinkPicker> {
  final _search = TextEditingController();
  String? _justAdded;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Note> _candidates() {
    final vault = widget.state.vault;
    final taken = {
      ...widget.exclude,
      for (final d in widget.drafts) d.targetId,
    };
    bool ok(Note n) => !taken.contains(n.id);
    final q = _search.text.trim();
    final pool = q.isEmpty
        ? (vault.notes.where(ok).toList()
            ..sort((a, b) => b.created.compareTo(a.created)))
        : vault.search(q).where(ok).toList();
    return pool.take(q.isEmpty ? widget.idleLimit : 6).toList();
  }

  void _add(Note n) {
    widget.drafts.add(LinkDraft(n.id));
    _search.clear();
    setState(() => _justAdded = n.id);
    widget.onChanged();
  }

  void _remove(LinkDraft d) {
    widget.drafts.remove(d);
    d.dispose();
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final vault = widget.state.vault;
    final full = widget.single && widget.drafts.isNotEmpty;
    final candidates = full ? const <Note>[] : _candidates();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final d in widget.drafts)
          _DraftRow(
            key: ValueKey(d.targetId),
            target: vault.byId(d.targetId),
            draft: d,
            autofocus: d.targetId == _justAdded,
            askReason: widget.askReason,
            onChanged: widget.onChanged,
            onRemove: () => _remove(d),
          ),
        if (widget.drafts.isNotEmpty && !full) const SizedBox(height: 6),
        if (!full) ...[
          TextField(
            key: const Key('link-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search, size: 18, color: Palette.faint),
              hintText: 'Find a note to link to',
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (!full && candidates.isEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _search.text.trim().isEmpty
                  ? 'No other notes to link to yet.'
                  : 'No notes match.',
              style: TextStyles.body,
            ),
          ),
        for (final n in candidates)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.medium),
            child: InkWell(
              key: Key('link-candidate-${n.id}'),
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: () => _add(n),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    Icon(n.type.icon, size: 16, color: Palette.faint),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        n.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.add, size: 16, color: Palette.muted),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    super.key,
    required this.target,
    required this.draft,
    required this.autofocus,
    required this.onChanged,
    required this.onRemove,
    this.askReason = true,
  });

  final bool askReason;

  final Note? target;
  final LinkDraft draft;
  final bool autofocus;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = target;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
        decoration: BoxDecoration(
          color: Palette.surface,
          borderRadius: BorderRadius.circular(Radii.medium),
          border: Border(left: BorderSide(color: Palette.accent, width: 2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (t != null) ...[
                  Icon(t.type.icon, size: 14, color: Palette.faint),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    t?.label ?? '(missing note)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.body,
                  ),
                ),
                IconButton(
                  tooltip: 'Remove link',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (askReason)
              TextField(
                key: Key('link-reason-${draft.targetId}'),
                controller: draft.reason,
                autofocus: autofocus,
                onChanged: (_) => onChanged(),
                style: TextStyles.reason,
                decoration: const InputDecoration(
                  hintText: 'Why does this connect?',
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.only(top: 4, right: 8),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

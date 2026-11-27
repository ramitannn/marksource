import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/theme.dart';

/// Keywords on a note: click one to find every note with it, x to remove,
/// type to add (commas add several). Keywords are for retrieval, so the
/// prompt asks when you would look for this note, not what it is about.
class KeywordEditor extends StatefulWidget {
  const KeywordEditor({super.key, required this.state, required this.note});

  final AppState state;
  final Note note;

  @override
  State<KeywordEditor> createState() => _KeywordEditorState();
}

class _KeywordEditorState extends State<KeywordEditor> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String text) {
    final words = text
        .split(',')
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty);
    if (words.isNotEmpty) widget.state.vault.addKeywords(widget.note.id, words);
    _input.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final k in note.keywords)
          InputChip(
            label: Text(k),
            tooltip: 'Find notes with "$k"',
            onPressed: () => widget.state.searchFor('#$k'),
            onDeleted: () => widget.state.vault.removeKeyword(note.id, k),
            deleteButtonTooltipMessage: 'Remove',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        SizedBox(
          width: 220,
          child: Tooltip(
            message: 'When would you want to find this note again?',
            child: TextField(
              key: const Key('keyword-input'),
              controller: _input,
              focusNode: _focus,
              onSubmitted: _add,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: 'Add keyword',
                prefixIcon: Icon(Icons.tag, size: 16, color: Palette.faint),
                prefixIconConstraints: BoxConstraints(minWidth: 32),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 8,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

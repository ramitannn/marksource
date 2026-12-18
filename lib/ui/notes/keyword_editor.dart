import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/colors.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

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

  /// Chip tinted with the keyword's colour, in three parts: the dot opens
  /// the colour menu, the word searches for the keyword, x removes it.
  /// Hand-built because InputChip routes every tap to its label.
  Widget _chip(String k) {
    final vault = widget.state.vault;
    final rgb = vault.keywordColor(k);
    final color = rgb == null ? null : fromRgb(rgb);
    final shape = BorderRadius.circular(Radii.medium);
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: shape,
        border: Border.all(
          color: color?.withValues(alpha: 0.55) ?? Palette.line,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColorMenu(
              current: rgb,
              onPick: (c) => vault.setKeywordColor(k, c),
              trigger: (toggle) => Tooltip(
                message: 'Colour for "$k"',
                child: InkWell(
                  key: Key('keyword-dot-$k'),
                  hoverColor: Palette.hover,
                  onTap: toggle,
                  child: SizedBox(
                    width: 26,
                    height: 30,
                    child: Center(child: ColorDot(color: color)),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: 'Find notes with "$k"',
              child: InkWell(
                key: Key('keyword-$k'),
                hoverColor: Palette.hover,
                onTap: () => widget.state.searchFor('#$k'),
                // Centred in the full chip height, not padded: fixed
                // padding clipped descenders once the font grew.
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    k,
                    maxLines: 1,
                    style: TextStyle(
                      color: color ?? Palette.muted,
                      fontSize: TextSize.meta,
                    ),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: 'Remove',
              child: InkWell(
                key: Key('keyword-remove-$k'),
                hoverColor: Palette.hover,
                onTap: () => vault.removeKeyword(widget.note.id, k),
                child: SizedBox(
                  width: 26,
                  height: 30,
                  child: Icon(Icons.close, size: 14, color: Palette.faint),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final k in note.keywords) _chip(k),
        SizedBox(
          width: 220,
          child: Tooltip(
            message: 'When would you want to find this note again?',
            child: TextField(
              key: const Key('keyword-input'),
              controller: _input,
              focusNode: _focus,
              onSubmitted: _add,
              style: const TextStyle(fontSize: TextSize.ui),
              decoration: InputDecoration(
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

import 'package:marksource/app_state.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:marksource/ui/notes/list_page.dart';
import 'package:marksource/ui/shared/page_parts.dart';
import 'package:material_ui/material_ui.dart';

/// Full-text search, or keyword search when the query starts with `#`.
/// The query lives in [AppState] so a keyword chip elsewhere can fill it in.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.state});

  final AppState state;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _controller = TextEditingController(
    text: widget.state.searchQuery,
  );

  @override
  void didUpdateWidget(SearchPage old) {
    super.didUpdateWidget(old);
    // Query changed from outside (a keyword chip): show it in the field.
    final q = widget.state.searchQuery;
    if (_controller.text != q) {
      _controller.value = TextEditingValue(
        text: q,
        selection: TextSelection.collapsed(offset: q.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final query = state.searchQuery.trim();
    final folder = state.searchFolder;
    final hasQuery = (query.isNotEmpty && query != '#') || folder != null;
    final results = hasQuery ? state.searchResults() : const [];
    final byKeyword = query.startsWith('#');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: 'Search', count: hasQuery ? results.length : null),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const Key('search-field'),
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search, size: 18, color: Palette.faint),
              hintText:
                  'Words in any order, part of a word is enough. #keyword',
              isDense: true,
            ),
            onChanged: state.setSearchQuery,
          ),
        ),
        if (folder != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                key: const Key('search-folder-chip'),
                avatar: Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: Palette.accent,
                ),
                label: Text(
                  'In $folder',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onDeleted: state.clearSearchFolder,
                deleteButtonTooltipMessage: 'Search everywhere',
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        const SizedBox(height: 10),
        Expanded(
          child: !hasQuery
              ? const EmptyMessage(
                  'Type to search every note. Start with # to search keywords.',
                )
              : results.isEmpty
              ? EmptyMessage(
                  query.isEmpty
                      ? 'No notes in $folder.'
                      : byKeyword
                      ? 'No keyword contains "${query.substring(1).trim()}".'
                      : 'No note contains every word of "$query".',
                )
              : NoteList(state: state, notes: results.cast()),
        ),
      ],
    );
  }
}

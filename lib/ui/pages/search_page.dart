import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/pages/list_page.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.state});

  final AppState state;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = widget.state.vault.search(_query);
    final hasQuery = _query.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: 'Search', count: hasQuery ? results.length : null),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search, size: 18, color: Palette.faint),
              hintText: 'Search titles and text',
              isDense: true,
            ),
            onChanged: (q) => setState(() => _query = q),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: !hasQuery
              ? const EmptyMessage('Type to search every note.')
              : results.isEmpty
              ? EmptyMessage('No notes contain "${_query.trim()}".')
              : NoteList(state: widget.state, notes: results),
        ),
      ],
    );
  }
}

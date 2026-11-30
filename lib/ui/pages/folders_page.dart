import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/pages/list_page.dart';

/// Every note in one folder tree, whatever its kind (fleeting, source,
/// literature, permanent), like a file explorer: folders first, then the
/// notes in no folder. Each folder is also a directory in `Notes/` on disk.
class FoldersPage extends StatelessWidget {
  const FoldersPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListPage(
      state: state,
      title: 'Folders',
      subtitle:
          'Every note in its folder. Each folder is also a folder on disk, '
          'with your notes as .md files.',
      notes: state.vault.notes,
      empty: 'No notes or folders yet.',
      folders: Section.folders,
    );
  }
}

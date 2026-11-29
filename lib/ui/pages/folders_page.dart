import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/pages/list_page.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/folder_dialogs.dart';
import 'package:zettel_app/ui/widgets/note_menu.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

/// Browse folders: a breadcrumb, the subfolders, then the notes in the
/// current folder. Each folder is also a directory in `Notes/` on disk.
class FoldersPage extends StatelessWidget {
  const FoldersPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final vault = state.vault;
    // A folder renamed or deleted elsewhere: fall back to the top.
    final current =
        state.currentFolder != null &&
            vault.folders.contains(state.currentFolder)
        ? state.currentFolder
        : null;
    final subfolders = vault.subfolders(current);
    final notes = vault.notesIn(current);

    final crumbs = <Widget>[
      _Crumb(
        key: const Key('crumb-top'),
        label: 'All folders',
        onTap: current == null ? null : () => state.showFolder(null),
      ),
    ];
    if (current != null) {
      final parts = current.split('/');
      for (var i = 0; i < parts.length; i++) {
        final path = parts.sublist(0, i + 1).join('/');
        crumbs
          ..add(Icon(Icons.chevron_right, size: 16, color: Palette.faint))
          ..add(
            _Crumb(
              label: parts[i],
              onTap: path == current ? null : () => state.showFolder(path),
            ),
          );
      }
    }

    final rows = <Widget>[
      for (final f in subfolders)
        _FolderRow(
          key: Key('folder-$f'),
          name: folderName(f),
          count: vault.notesIn(f, recursive: true).length,
          onOpen: () => state.showFolder(f),
          onMenu: (at) => showFolderMenu(context, state, f, at),
          onRename: () => askFolderName(
            context,
            title: 'Rename folder',
            action: 'Rename',
            initial: f,
            apply: (name) {
              vault.renameFolder(f, name);
              if (state.currentFolder == f) state.showFolder(null);
            },
          ),
          onDelete: () async {
            if (await confirmDeleteFolder(context, vault, f)) {
              vault.deleteFolder(f);
            }
          },
        ),
      if (subfolders.isNotEmpty && notes.isNotEmpty)
        const Divider(height: 16, indent: 20, endIndent: 20),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: current == null ? 'Folders' : folderName(current),
          count: notes.length,
          subtitle: current == null
              ? 'Each folder is also a folder on disk, with your notes as '
                    '.md files.'
              : null,
          action: IconButton(
            key: const Key('new-folder'),
            tooltip: current == null ? 'New folder' : 'New folder in here',
            icon: const Icon(Icons.create_new_folder_outlined, size: 20),
            onPressed: () => askFolderName(
              context,
              title: current == null ? 'New folder' : 'New folder in $current',
              action: 'Create',
              apply: (name) {
                final path = current == null ? name : '$current/$name';
                vault.createFolder(path);
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: crumbs,
          ),
        ),
        Expanded(
          child: subfolders.isEmpty && notes.isEmpty
              ? EmptyMessage(
                  current == null
                      ? 'No folders yet. Create one with the button above, '
                            'or move a note into a folder from its header.'
                      : 'This folder is empty. Move notes here from their '
                            'header, or add a subfolder.',
                )
              : NoteList(state: state, notes: notes, leading: rows),
        ),
      ],
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        label,
        style: TextStyle(
          color: onTap == null ? Palette.text : Palette.muted,
          fontSize: 12.5,
          fontWeight: onTap == null ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
  );
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    super.key,
    required this.name,
    required this.count,
    required this.onOpen,
    required this.onMenu,
    required this.onRename,
    required this.onDelete,
  });

  final String name;
  final int count;
  final VoidCallback onOpen;
  final ValueChanged<Offset> onMenu;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        hoverColor: Palette.hover,
        onTap: onOpen,
        onSecondaryTapUp: (d) => onMenu(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Icon(Icons.folder_outlined, size: 18, color: Palette.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text('$count', style: TextStyles.meta),
              MenuAnchor(
                builder: (context, controller, _) => IconButton(
                  tooltip: 'Folder actions',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_horiz, size: 18),
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                ),
                menuChildren: [
                  MenuItemButton(
                    key: const Key('folder-rename'),
                    onPressed: onRename,
                    leadingIcon: const Icon(Icons.edit_outlined, size: 16),
                    child: const Text('Rename or move'),
                  ),
                  MenuItemButton(
                    key: const Key('folder-delete'),
                    onPressed: onDelete,
                    leadingIcon: const Icon(Icons.delete_outline, size: 16),
                    child: const Text('Delete folder'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// Right-click menus for notes and folders, and the dialogs behind them.

import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/markdown_export.dart';
import 'package:zettel_app/core/note_links.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/ui/colors.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/folder_dialogs.dart';

/// Absolute path of [relative] (forward slashes) inside the vault folder;
/// null when there is no vault on disk (tests).
String? _vaultPath(AppState state, String relative) {
  final dir = state.store?.dir.path;
  if (dir == null) return null;
  return [dir, ...relative.split('/')].join(Platform.pathSeparator);
}

RelativeRect _at(BuildContext context, Offset global) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return RelativeRect.fromRect(
    Rect.fromLTWH(global.dx, global.dy, 0, 0),
    Offset.zero & overlay.size,
  );
}

PopupMenuItem<VoidCallback> _item(
  String key,
  IconData icon,
  String label,
  VoidCallback action, {
  bool danger = false,
}) {
  final color = danger ? Palette.danger : null;
  return PopupMenuItem<VoidCallback>(
    key: Key('menu-$key'),
    value: action,
    height: 36,
    child: Row(
      children: [
        Icon(icon, size: 16, color: color ?? Palette.muted),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: color ?? Palette.text),
          ),
        ),
      ],
    ),
  );
}

/// The right-click menu on a note in a list. Acts on the selection if the
/// note is part of it, else on that note alone.
Future<void> showNoteMenu(
  BuildContext context,
  AppState state,
  String noteId,
  Offset position,
) async {
  final vault = state.vault;
  final ids = state.selectionFor(noteId);
  final notes = [for (final id in ids) ?vault.byId(id)];
  if (notes.isEmpty) return;
  final single = notes.length == 1 ? notes.single : null;
  final allFavourite = notes.every((n) => state.isFavourite(n.id));
  final mdPath = single == null ? null : exportPathOf(vault, single.id);
  final diskPath = mdPath == null ? null : _vaultPath(state, mdPath);

  final action = await showMenu<VoidCallback>(
    context: context,
    position: _at(context, position),
    color: Palette.raised,
    items: [
      if (single == null)
        PopupMenuItem<VoidCallback>(
          enabled: false,
          height: 30,
          child: Text('${notes.length} notes selected', style: TextStyles.meta),
        ),
      if (single != null) ...[
        _item('open', Icons.open_in_new, 'Open', () => state.open(single.id)),
        if (single.type == NoteType.fleeting ||
            single.type == NoteType.literature)
          _item(
            'promote',
            Icons.upgrade,
            'Promote',
            () => state.startPromote(single.id),
          ),
        const PopupMenuDivider(),
      ],
      _item(
        'move',
        Icons.drive_file_move_outline,
        'Move to folder...',
        () => _moveToFolder(context, state, ids),
      ),
      _item(
        'colour',
        Icons.palette_outlined,
        'Colour...',
        () => _pickColour(context, state, ids),
      ),
      _item(
        'keyword',
        Icons.tag,
        'Add keyword...',
        () => _addKeyword(context, state, ids),
      ),
      _item(
        'favourite',
        allFavourite ? Icons.star : Icons.star_border,
        allFavourite ? 'Remove from favourites' : 'Add to favourites',
        () {
          for (final n in notes) {
            if (state.isFavourite(n.id) == allFavourite) {
              state.toggleFavourite(n.id);
            }
          }
        },
      ),
      const PopupMenuDivider(),
      _item(
        'copy-link',
        Icons.link,
        notes.length == 1 ? 'Copy link' : 'Copy links',
        () => Clipboard.setData(
          ClipboardData(
            text: [for (final n in notes) noteLinkMarkdown(n.label, n.id)]
                .join('\n'),
          ),
        ),
      ),
      if (diskPath != null && state.files.canOpenExternally)
        _item(
          'reveal',
          Icons.north_east,
          'Show in system explorer',
          () => state.files.reveal(diskPath),
        ),
      const PopupMenuDivider(),
      _item(
        'delete',
        Icons.delete_outline,
        notes.length == 1 ? 'Delete' : 'Delete ${notes.length} notes',
        () => confirmDeleteNotes(context, state, ids),
        danger: true,
      ),
    ],
  );
  action?.call();
}

/// Asks before deleting [ids], saying what else goes: links, and sources
/// that literature notes cite. Deletes on Delete.
Future<void> confirmDeleteNotes(
  BuildContext context,
  AppState state,
  List<String> ids,
) async {
  final vault = state.vault;
  final notes = [for (final id in ids) ?vault.byId(id)];
  if (notes.isEmpty) return;
  final set = {for (final n in notes) n.id};
  final links = vault.linksTouching(set);
  final orphaned = {
    for (final n in notes)
      if (n.type == NoteType.reference)
        for (final lit in vault.literatureFor(n.id))
          if (!set.contains(lit.id)) lit.id,
  }.length;
  final permanent = notes.where((n) => n.type == NoteType.permanent).length;

  final what = notes.length == 1
      ? '"${notes.single.label}"'
      : '${notes.length} notes';
  final lines = [
    if (links > 0)
      'This also removes ${links == 1 ? '1 link' : '$links links'} to and '
          'from ${notes.length == 1 ? 'it' : 'them'}.',
    if (permanent > 0)
      '${permanent == 1 ? '1 is a permanent note' : '$permanent are permanent notes'}'
          ', part of your thinking.',
    if (orphaned > 0)
      '${orphaned == 1 ? '1 literature note loses' : '$orphaned literature notes lose'}'
          ' its source.',
    'There is no undo. The previous save stays in vault.json.bak until the '
        'next change.',
  ];

  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Palette.paper,
      title: Text(
        'Delete $what?',
        style: TextStyles.pageTitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(l, style: TextStyles.body),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-delete-notes'),
          style: FilledButton.styleFrom(
            backgroundColor: Palette.danger,
            foregroundColor: Palette.onAccent,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok == true) state.deleteNotes(set);
}

Future<void> _moveToFolder(
  BuildContext context,
  AppState state,
  List<String> ids,
) async {
  final vault = state.vault;
  // Null result: cancelled. A record so "No folder" (null) can be chosen.
  final picked = await showDialog<({String? folder})>(
    context: context,
    builder: (context) {
      Widget row(String? folder) {
        final depth = folder == null ? 0 : folder.split('/').length - 1;
        return ListTile(
          key: Key('move-pick-${folder ?? 'none'}'),
          dense: true,
          contentPadding: EdgeInsets.only(left: 8.0 + 16 * depth, right: 8),
          leading: Icon(
            folder == null ? Icons.folder_off_outlined : Icons.folder_outlined,
            size: 18,
            color: Palette.muted,
          ),
          title: Text(
            folder == null ? 'No folder' : folderName(folder),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => Navigator.pop(context, (folder: folder)),
        );
      }

      return AlertDialog(
        backgroundColor: Palette.paper,
        title: Text(
          ids.length == 1 ? 'Move to folder' : 'Move ${ids.length} notes',
          style: TextStyles.pageTitle,
        ),
        content: SizedBox(
          width: 380,
          height: 320,
          child: ListView(
            children: [row(null), for (final f in vault.folders) row(f)],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('move-new-folder'),
            onPressed: () async {
              // The name dialog closes itself once the name works; then
              // this one closes with the new folder.
              String? created;
              await askFolderName(
                context,
                title: 'New folder',
                action: 'Create and move',
                apply: (name) => created = vault.createFolder(name),
              );
              if (created != null && context.mounted) {
                Navigator.pop(context, (folder: created));
              }
            },
            child: const Text('New folder...'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: Palette.muted),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
  if (picked == null) return;
  for (final id in ids) {
    if (vault.byId(id) != null) vault.moveToFolder(id, picked.folder);
  }
}

Future<void> _pickColour(
  BuildContext context,
  AppState state,
  List<String> ids,
) async {
  final picked = await showDialog<({int? rgb})>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Colour', style: TextStyles.pageTitle),
      content: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (name, rgb) in Swatches.all)
            Tooltip(
              message: name,
              child: InkWell(
                key: Key('colour-pick-$name'),
                customBorder: const CircleBorder(),
                onTap: () => Navigator.pop(context, (rgb: rgb)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: ColorDot(color: fromRgb(rgb), size: 22),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('colour-pick-none'),
          onPressed: () => Navigator.pop(context, (rgb: null)),
          child: const Text('No colour'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
  if (picked == null) return;
  for (final id in ids) {
    if (state.vault.byId(id) != null) {
      state.vault.setNoteColor(id, picked.rgb);
    }
  }
}

Future<void> _addKeyword(
  BuildContext context,
  AppState state,
  List<String> ids,
) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _KeywordDialog(count: ids.length),
  );
  final words = (text ?? '')
      .split(',')
      .map((w) => w.trim())
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return;
  for (final id in ids) {
    if (state.vault.byId(id) != null) state.vault.addKeywords(id, words);
  }
}

/// Asks for keywords to add; returns the typed text. Owns its controller,
/// which must outlive the closing animation.
class _KeywordDialog extends StatefulWidget {
  const _KeywordDialog({required this.count});

  final int count;

  @override
  State<_KeywordDialog> createState() => _KeywordDialogState();
}

class _KeywordDialogState extends State<_KeywordDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.paper,
    title: Text(
      widget.count == 1
          ? 'Add keyword'
          : 'Add keyword to ${widget.count} notes',
      style: TextStyles.pageTitle,
    ),
    content: SizedBox(
      width: 380,
      child: TextField(
        key: const Key('menu-keyword-input'),
        controller: _text,
        autofocus: true,
        onSubmitted: (v) => Navigator.pop(context, v),
        decoration: const InputDecoration(
          hintText: 'When would you want to find these? Commas for several.',
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        style: TextButton.styleFrom(foregroundColor: Palette.muted),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('menu-keyword-add'),
        onPressed: () => Navigator.pop(context, _text.text),
        child: const Text('Add'),
      ),
    ],
  );
}

/// The right-click menu on a folder (Folders page).
Future<void> showFolderMenu(
  BuildContext context,
  AppState state,
  String folder,
  Offset position,
) async {
  final vault = state.vault;
  final disk = _vaultPath(state, '$exportRoot/$folder');
  final action = await showMenu<VoidCallback>(
    context: context,
    position: _at(context, position),
    color: Palette.raised,
    items: [
      _item(
        'folder-open',
        Icons.folder_open_outlined,
        'Open',
        () => state.showFolder(folder),
      ),
      _item(
        'folder-new',
        Icons.create_new_folder_outlined,
        'New folder in here...',
        () => askFolderName(
          context,
          title: 'New folder in $folder',
          action: 'Create',
          apply: (name) => vault.createFolder('$folder/$name'),
        ),
      ),
      _item(
        'folder-search',
        Icons.manage_search,
        'Search in folder',
        () => state.searchInFolder(folder),
      ),
      if (disk != null && state.files.canOpenExternally)
        _item(
          'folder-reveal',
          Icons.north_east,
          'Show in system explorer',
          () => state.files.open(disk),
        ),
      const PopupMenuDivider(),
      _item(
        'folder-rename',
        Icons.edit_outlined,
        'Rename or move...',
        () => askFolderName(
          context,
          title: 'Rename folder',
          action: 'Rename',
          initial: folder,
          apply: (name) {
            vault.renameFolder(folder, name);
            if (state.currentFolder == folder) state.showFolder(null);
          },
        ),
      ),
      _item('folder-delete', Icons.delete_outline, 'Delete folder', () async {
        if (await confirmDeleteFolder(context, vault, folder)) {
          vault.deleteFolder(folder);
        }
      }, danger: true),
    ],
  );
  action?.call();
}

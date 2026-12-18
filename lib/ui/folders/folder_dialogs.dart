import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a folder name or path ("Calculus/Limits"). [apply] does the
/// change and may throw [VaultRuleError]; its message is shown in the
/// dialog, which stays open until the name works or is cancelled.
Future<void> askFolderName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
  required void Function(String name) apply,
}) => showDialog<void>(
  context: context,
  builder: (_) => _FolderNameDialog(
    title: title,
    action: action,
    initial: initial,
    apply: apply,
  ),
);

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog({
    required this.title,
    required this.action,
    required this.initial,
    required this.apply,
  });

  final String title;
  final String action;
  final String initial;
  final void Function(String name) apply;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      widget.apply(_name.text);
      Navigator.pop(context);
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text(widget.title, style: TextStyles.pageTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('folder-name'),
              controller: _name,
              autofocus: true,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                hintText: 'Name, or a path like Calculus/Limits',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? 'Each folder is also a folder on disk, in Notes.',
              style: _error == null
                  ? TextStyles.meta
                  : TextStyle(color: Palette.danger, fontSize: TextSize.meta),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('folder-name-ok'),
          onPressed: _submit,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// Confirms deleting [folder]. Notes inside move up a level; none is lost.
Future<bool> confirmDeleteFolder(
  BuildContext context,
  Vault vault,
  String folder,
) async {
  final count = vault.notesIn(folder, recursive: true).length;
  final parent = folder.contains('/')
      ? folder.substring(0, folder.lastIndexOf('/'))
      : null;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Delete $folder?', style: TextStyles.pageTitle),
      content: Text(
        count == 0
            ? 'The folder is empty. Its subfolders are deleted too.'
            : '${count == 1 ? 'Its 1 note moves' : 'Its $count notes move'} '
                  'to ${parent ?? 'no folder'}. No note is deleted.',
        style: TextStyles.body,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('folder-delete-ok'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete folder'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// "Calculus/Limits" -> "Limits".
String folderName(String folder) => folder.split('/').last;

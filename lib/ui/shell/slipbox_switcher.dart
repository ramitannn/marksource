import 'package:marksource/app_state.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The open slipbox at the top of the sidebar, and the way to the others:
/// click for the list of slipboxes (switch to one, or take it off the
/// list), New slipbox, and Open folder as slipbox. Each slipbox is its own
/// folder with its own notes, folders, graph and settings.
class SlipboxHeader extends StatelessWidget {
  const SlipboxHeader({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final hub = state.slipboxes;
    final name = state.vaultName;
    final count = state.vault.notes.length;

    final face = Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Palette.raised,
              borderRadius: BorderRadius.circular(Radii.medium),
            ),
            child: Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(
                color: Palette.accent,
                fontWeight: FontWeight.w700,
                fontSize: TextSize.large,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Palette.text,
                    fontWeight: FontWeight.w600,
                    fontSize: TextSize.large,
                  ),
                ),
                Text(
                  count == 1 ? '1 note' : '$count notes',
                  maxLines: 1,
                  style: TextStyles.meta,
                ),
              ],
            ),
          ),
          if (hub != null)
            Icon(Icons.unfold_more, size: 18, color: Palette.faint),
        ],
      ),
    );

    if (hub == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: face,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: MenuAnchor(
        alignmentOffset: const Offset(0, 4),
        builder: (context, controller, _) => Tooltip(
          message: 'Switch slipbox, or make a new one',
          waitDuration: const Duration(milliseconds: 600),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.medium),
            child: InkWell(
              key: const Key('slipbox-switcher'),
              borderRadius: BorderRadius.circular(Radii.medium),
              hoverColor: Palette.hover,
              onTap: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              child: face,
            ),
          ),
        ),
        menuChildren: [
          for (final (i, path) in hub.paths.indexed)
            _SlipboxItem(
              key: Key('slipbox-item-$i'),
              index: i,
              path: path,
              current:
                  hub.current != null &&
                  path.toLowerCase() == hub.current!.toLowerCase(),
              onOpen: () => _open(context, path),
              onForget: () => hub.forget(path),
            ),
          Divider(height: 12, color: Palette.line),
          MenuItemButton(
            key: const Key('slipbox-new'),
            leadingIcon: const Icon(Icons.add, size: 18),
            onPressed: () => showNewSlipboxDialog(context, state),
            child: const Text('New slipbox...'),
          ),
          MenuItemButton(
            key: const Key('slipbox-open-folder'),
            leadingIcon: const Icon(Icons.folder_open_outlined, size: 18),
            onPressed: () => _openFolder(context),
            child: const Text('Open folder as slipbox...'),
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, String path) async {
    final error = await state.slipboxes?.open(path);
    if (error != null && context.mounted) {
      await _showError(context, error);
    }
  }

  Future<void> _openFolder(BuildContext context) async {
    final path = await state.files.pickFolder();
    if (path == null || !context.mounted) return;
    await _open(context, path);
  }
}

Future<void> _showError(BuildContext context, String message) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.paper,
        title: Text('Slipbox not opened', style: TextStyles.pageTitle),
        content: SizedBox(
          width: 420,
          child: Text(message, style: TextStyles.body),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );

/// One slipbox in the switcher: click opens it; the x takes it off the
/// list (its folder stays). The open one is ticked and cannot be removed.
class _SlipboxItem extends StatelessWidget {
  const _SlipboxItem({
    super.key,
    required this.index,
    required this.path,
    required this.current,
    required this.onOpen,
    required this.onForget,
  });

  final int index;
  final String path;
  final bool current;
  final VoidCallback onOpen;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: path,
      waitDuration: const Duration(milliseconds: 600),
      child: MenuItemButton(
        onPressed: current ? null : onOpen,
        leadingIcon: Icon(
          current ? Icons.check : Icons.inventory_2_outlined,
          size: 18,
          color: current ? Palette.accent : Palette.muted,
        ),
        trailingIcon: current
            ? null
            : IconButton(
                key: Key('slipbox-forget-$index'),
                tooltip: 'Remove from the list (the folder stays)',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                onPressed: onForget,
                icon: Icon(Icons.close, color: Palette.faint),
              ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Text(
            fileName(path),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: current ? Palette.text : null,
              fontWeight: current ? FontWeight.w600 : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a name (and optionally a location), then makes the slipbox
/// and switches to it.
Future<void> showNewSlipboxDialog(BuildContext context, AppState state) =>
    showDialog<void>(
      context: context,
      builder: (_) => _NewSlipboxDialog(state: state),
    );

class _NewSlipboxDialog extends StatefulWidget {
  const _NewSlipboxDialog({required this.state});

  final AppState state;

  @override
  State<_NewSlipboxDialog> createState() => _NewSlipboxDialogState();
}

class _NewSlipboxDialogState extends State<_NewSlipboxDialog> {
  final _name = TextEditingController();
  late String _parent = widget.state.slipboxes?.defaultParent ?? '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _chooseLocation() async {
    final path = await widget.state.files.pickFolder();
    if (path != null && mounted) setState(() => _parent = path);
  }

  Future<void> _create() async {
    final hub = widget.state.slipboxes;
    if (hub == null || _busy) return;
    setState(() => _busy = true);
    final error = await hub.create(_name.text, parent: _parent);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _error = error;
        _busy = false;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('New slipbox', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'A slipbox of its own: its own notes, folders, graph and '
              'settings. Your other slipboxes stay as they are.',
              style: TextStyles.body,
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('slipbox-name'),
              controller: _name,
              autofocus: true,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _create(),
              decoration: const InputDecoration(
                hintText: 'Name, e.g. Physics',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    name.isEmpty ? 'In $_parent' : 'Folder: $_parent/$name',
                    key: const Key('slipbox-where'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.meta,
                  ),
                ),
                TextButton(
                  key: const Key('slipbox-location'),
                  onPressed: _chooseLocation,
                  style: TextButton.styleFrom(
                    foregroundColor: Palette.muted,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Change location'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('slipbox-error'),
                style: TextStyle(color: Palette.danger, fontSize: TextSize.ui),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('slipbox-create'),
          onPressed: name.isEmpty || _busy ? null : _create,
          child: const Text('Create and open'),
        ),
      ],
    );
  }
}

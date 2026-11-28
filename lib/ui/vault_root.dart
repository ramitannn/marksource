import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';
import 'package:zettel_app/platform/app_config.dart';
import 'package:zettel_app/platform/files.dart';
import 'package:zettel_app/platform/store.dart';

/// Holds the open vault and can swap in another (Settings > Files and
/// vault > Change folder) without restarting the app.
class VaultRoot extends StatefulWidget {
  const VaultRoot({
    super.key,
    required this.initial,
    this.config,
    this.customTitleBar = false,
    this.files = const SystemFileActions(),
  });

  final AppState initial;

  /// Where the chosen folder is remembered. Null in demo mode and tests,
  /// where a switch lasts for the session only.
  final AppConfig? config;
  final bool customTitleBar;
  final FileActions files;

  @override
  State<VaultRoot> createState() => _VaultRootState();
}

class _VaultRootState extends State<VaultRoot> {
  late AppState _state = _wire(widget.initial);

  AppState _wire(AppState s) => s
    ..openVaultAt = _openAt
    ..customTitleBar = widget.customTitleBar;

  /// Copies the current vault to [path] first when [copy]; then opens the
  /// vault there. The old vault folder is never changed or deleted.
  Future<String?> _openAt(String path, {required bool copy}) async {
    final to = Directory(path);
    final current = _state.store;
    if (current != null &&
        to.absolute.path.toLowerCase() ==
            current.dir.absolute.path.toLowerCase()) {
      return 'That is already the open vault.';
    }
    if (copy && current != null) {
      final error = VaultStore.copyVault(current.dir, to);
      if (error != null) return error;
    }
    final store = VaultStore(to);
    final Vault vault;
    try {
      vault = store.load();
    } on VaultFormatError catch (e) {
      return 'The vault in $path could not be opened: ${e.message}';
    }
    final next =
        _wire(
            AppState(vault, store: store, files: widget.files)
              ..applySettings(store.loadSettings()),
          )
          ..exportMarkdown()
          ..exportAi();
    try {
      widget.config?.vaultPath = to.absolute.path;
    } on FileSystemException {
      next.notice =
          'The vault is open, but the app could not remember this folder '
          'for next time.';
    }
    final old = _state;
    setState(() => _state = next);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return null;
  }

  @override
  Widget build(BuildContext context) =>
      ZettelApp(key: ObjectKey(_state), state: _state);
}

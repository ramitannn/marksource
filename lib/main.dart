import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show SizeToNative, TitleBarStyle, WindowManager;

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/store.dart';
import 'package:zettel_app/ui/shell.dart';
import 'package:zettel_app/ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = VaultStore(VaultStore.defaultDir());
  final Vault vault;
  try {
    vault = store.load();
  } on VaultFormatError catch (e) {
    // Never start with an empty vault over an unreadable file: the next
    // save would overwrite it.
    runApp(LoadErrorApp(path: store.vaultFile.path, message: e.message));
    return;
  }
  final state = AppState(vault, store: store)
    ..applySettings(store.loadSettings())
    ..customTitleBar = _hideNativeTitleBar();
  runApp(ZettelApp(state: state));
}

/// Hides the system title bar so the app draws its own (see
/// `ui/title_bar.dart`). Windows only for now; Linux keeps its native bar
/// until tested there. Returns false, leaving the native bar, if the
/// window library is unavailable.
bool _hideNativeTitleBar() {
  if (!Platform.isWindows) return false;
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return false;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.minimumSize = const Size(900, 560).toNative();
    return true;
  } catch (_) {
    return false;
  }
}

class ZettelApp extends StatelessWidget {
  const ZettelApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zettel',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Shell(state: state),
    );
  }
}

/// Shown instead of the app when the vault file exists but cannot be read.
/// The file is left untouched.
class LoadErrorApp extends StatelessWidget {
  const LoadErrorApp({super.key, required this.path, required this.message});

  final String path;
  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zettel',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your vault could not be opened',
                    style: TextStyles.pageTitle,
                  ),
                  const SizedBox(height: 12),
                  SelectableText(message, style: TextStyles.body),
                  const SizedBox(height: 12),
                  SelectableText(
                    'The file has not been changed:\n$path\n\n'
                    'A previous version may be in vault.json.bak in the same '
                    'folder. Fix or replace the file, then restart the app.',
                    style: TextStyles.body,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

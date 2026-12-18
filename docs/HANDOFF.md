# Handoff

Where the work stands, for whoever picks it up next. Last updated 18 December 2026. Update this file at the end of a working session; keep it short and delete what is done.

## State

Version 1.3.0 (`pubspec.yaml`, `lib/version.dart`), not yet shipped. Stays 1.3.0 until the owner says otherwise: do not bump it. Tests (302) pass, `flutter analyze` is clean, the release build succeeds. Everything is committed and pushed; `main` and `release/1.3.0` are identical (`5bf85c4`). PR #1 (into `release/1.3.0`) is merged; no other branches.

In 1.3.0, newest first (details in [features/](features/README.md)):
- **Repo layout**: `lib/ui/` grouped by feature (`capture`, `notes`, `references`, `folders`, `search`, `graph`, `drafts`, `ai_slipbox`, `settings`, plus `shell`, `theme`, `editor`, `shared`). Only `windows/` is kept as a platform folder. README with logo, badges and screenshot (`docs/assets/`, rendered from the demo slipbox with real fonts by a throwaway test).
- **Font fix**: buttons with their own `textStyle` dropped the interface font; they now start from `TextStyles.ui`.
- **macOS-like look**: radii 6/8/12, Segoe UI Variable, 24 px bold page titles, neutral Paper theme with a darker sidebar and system blue, accent icons in the sidebar, Settings groups as inset cards. Other pages only picked up the tokens.
- **Docs**: `features.md` split into `docs/features/`, one file per area.
- **Pins**: pdfrx 3.2.0, window_manager 0.7.2, nativeapi 0.6.3 (jni pins stay, via path_provider_android). The PDF reader uses `SequentialPagesLayout(margin: 16, spacing: 16)`.
- **Daily automatic backup** on slipbox open, newest 7 kept (`VaultStore.autoBackup`).
- **`ms` command line** (`tool/ms_cli/`, `ms add`, `ms find`), and the Capture and AI inbox watchers now see temp-then-rename writes. `ms.cmd` lives in `%USERPROFILE%\bin` on the owner's PATH, outside the repo.
- Earlier: one `/ms` skill, the Drafts page, one-line list rows, the Animations setting, the AI slipbox mark.

## Not yet verified

- The PDF reader in the running exe after pdfrx 3 (page gaps, zoom, scroll thumb).
- Segoe UI Variable actually loading in the exe (it falls back to Segoe UI silently).
- The restyle in themes other than Paper and Ink.
- `/ms` in a live Claude Code session (the installed skill updates only after Settings > AI slipbox > Update and a Claude Code restart).
- The README's getting-started steps on a clean machine.

## Next

- **Package 1.3.0**: a portable zip of `build\windows\x64\runner\Release\` (exe, `data/`, DLLs) plus the Visual C++ runtime DLLs (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll` from `C:\Program Files\Microsoft Visual Studio\18\Community\VC\Redist\MSVC\14.51.36231\x64\Microsoft.VC145.CRT\`), built from `release/1.3.0`. The last try failed with LNK1104 because Marksource was running: quit it from the tray first. An installer (Inno Setup or MSIX) needs approval first.
- A "needs links" view: permanent notes with one link or none, and notes nothing links to.
- Cut the `INDEX.md` header to two lines (read on every `/ms` question).
- A second restyle pass: lists, dialogs and the note pane.
- The docs call the config and export-manifest migration "1.4" while the app is 1.3.0; correct the docs or keep it for the next version.
- Android is set aside (user decision, 18 December 2026). When it resumes: install the Android SDK, `flutter create --platforms=android .`, then the blockers in [architecture.md](architecture.md) (Android).

## Decided against, for now

From a design critique of the Capture page (17 December):
- **Card frame around the editor:** clashes with the minimal restyle.
- **Word count:** nobody asked for it.
- **Bundling Inter or Geist:** the interface font is already sans and chosen in Settings, and a new font is a dependency.
- **Smaller placeholder:** it would make the line jump when typing starts.

# Storage

Your notes live in an ordinary folder on your disk, in an open JSON format, with a Markdown copy of every note beside it. Nothing is locked in, and the app is built so that a crash, a broken file or a failed save never loses or overwrites your work.

## What is in a slipbox folder

| Item | What it holds |
|---|---|
| `vault.json` | The master copy: every note, link and draft. `vault.json.bak` is the previous version. |
| `files/` | PDFs and images copied in, referred to by slipbox-relative paths (`files/x.pdf`). |
| `settings.json` | This slipbox's preferences. |
| `ai_vault.json` | The AI slipbox. |
| `Notes/` | A Markdown copy of every note, for Obsidian or any editor. One-way. |
| `AI/` | The AI slipbox written out for Claude. See [ai-slipbox.md](ai-slipbox.md). |
| `Capture/` | Files dropped in for the app to apply. See [capture-folder-and-cli.md](capture-folder-and-cli.md). |
| `Writing/` | Drafts exported from the Drafts page, never overwritten. |

Slipboxes live in `Documents/_marksource` (the default is `_marksource/Slipbox`, the demo `_marksource/Demo`), and backups in `Documents/_marksourcebackups`, apart from the code (user decision, December 2026).

## Saving

Using it: everything saves by itself after every change. The sidebar footer says Saved, or Not saved in red after a failed save.

How it is built:
- `AppState` saves after every action, atomically (temp file, then rename), keeping the previous version as `vault.json.bak`. Every change in one turn of the event loop shares one save, run by a zero-delay timer, so moving 50 selected notes is one save, not 50.
- Call `AppState.flushSaves` before anything that reads the files on disk: a backup, copying or switching slipboxes. `dispose` does it too.
- A file that fails to load (`VaultFormatError`) shows an error screen (`LoadErrorApp`) and is never overwritten. A failed save shows a banner, never a crash.
- `vault.json`'s format is documented above `Vault.toJson`. It has `format` and `version` fields: bump the version on any breaking change and keep loading old versions.
- `Vault.inbox()` is cached until the next change (`_inbox`, cleared in `_changed` and `_addNote`), since the sidebar, shell, note pane and tray ask for it every frame.

What a save costs at 5,000 notes (a 4.9 MB vault.json, AOT build, measured December 2026): about 95 ms to write vault.json (build 10-30, JSON encode about 50, disk about 30), plus 200-290 ms for the Markdown copy even when one note changed. So the Markdown copy runs on a background isolate (below), and a save costs the UI thread only the vault.json write.

## The Markdown copy

Every note as a `.md` file in `Notes/`, in the app's folders (empty folders too), updated after every save. Front matter, figures, PDFs and links work in Obsidian or Typora. It is one-way: edits to those files are not read back, because two-way sync needs a design decision first. Your own files in `Notes/` are never touched; one in the way of an export file is skipped with a notice.

How it is built:
- Each file has front matter (id, type, dates, keywords, citation), the title as a `#` heading, the body with `files/` links rewritten to reach the slipbox's `files/`, and `## Links` as Obsidian `[[path|name]]: reason`.
- Built by `core/markdown_export.dart` (pure; keep `buildMarkdownExport` linear: no per-note `Vault.outgoing`/`backlinks`, which scan every link, and no `RegExp` built in loops) and written by `platform/markdown_mirror.dart`, which writes only changed files.
- `MarkdownMirror` only deletes or overwrites files listed in `Notes/.marksource-export.json`, the ones it wrote. Before 1.4 this was `.zettel-export.json`, still read when the new one is missing.
- Case-only renames are handled explicitly, since Windows treats them as one file.
- It runs on a background isolate (`platform/markdown_worker.dart`; `AppState.backgroundExport`, on in the app and off in tests). After each save the worker gets the vault.json text just written (`VaultStore.savedText`), parses it, builds the export and writes it through its own `MarkdownMirror`. Requests made while one runs collapse into one of the latest text. Results (skipped files, errors) come back to `exportWarning`; `AppState.exportIdle` waits for it to catch up; `dispose` lets it finish.

## Preferences

Most preferences are app-wide (user decision, November 2026): theme, accent, reading size, start screen, pane sizes and graph filters (`AppState.sharedSettingKeys`). They are written to the app config through `AppState.onSharedSettings`, applied over the slipbox's own copy at startup and carried across a switch (`VaultRoot._openAt`). Only favourites and recent stay per slipbox.

Each slipbox also has `settings.json` (`AppState.settingsToJson`/`applySettings`, `VaultStore.loadSettings`/`saveSettings`), written atomically when something changes, never mid-drag. A missing or broken file means defaults; it never blocks startup or touches vault.json.

## Several slipboxes

Each slipbox is a folder of its own, with its own notes, folders, AI slipbox, favourites and recent. Theme and layout are app-wide, so switching changes neither.

Using it:
- The sidebar header is the switcher: the known slipboxes (a tick on the open one; x takes one off the list, and its folder stays), New slipbox, and Open folder as slipbox.
- New slipbox asks for a name and goes in `Documents/_marksource/<name>` unless another place is chosen. Names follow the folder rules.
- Open folder as slipbox opens a folder holding a slipbox, makes a new slipbox in an empty one, and refuses a folder of other files, so the app never writes into it.
- Settings > Slipbox has New slipbox and Change folder too. Change folder switches to a folder holding a slipbox, or copies this one into an empty folder; the old copy stays.
- A remembered folder that has gone missing (an unplugged drive) opens the default with a notice, rather than creating an empty slipbox there.

How it is built:
- Switching swaps the whole `AppState` through `VaultRoot` (`ui/shell/vault_root.dart`, which implements `SlipboxHub`; `AppState.slipboxes`), with no restart. The switcher is `ui/shell/slipbox_switcher.dart`.
- The list and the open folder are remembered in `AppConfig` (`slipboxes`, `vaultPath`), in `%APPDATA%\Marksource\config.json` (copied once from `%APPDATA%\Zettel` by `AppConfig.adoptLegacy`). The demo and tests keep the list for the session only.
- Copying is `VaultStore.copyVault`, which refuses if any slipbox file already exists in the target.

## Backups

Using it:
- Settings > Slipbox > Back up now copies the slipbox to `Documents/_marksourcebackups/<name> yyyy-mm-dd hhmm`, never over an existing folder.
- Once a day, when a slipbox opens or is switched to, the app also copies it to `<name> auto yyyy-mm-dd` and keeps the newest 7 of those (user decision, December 2026). Manual backups are never deleted. A failure shows in the notice banner.

How it is built:
- Manual: `backupFolder` and `VaultStore.copyVault`.
- Automatic: `VaultStore.autoBackup`, run by `VaultRoot._autoBackup` on an isolate so a large slipbox never blocks the window. It is off in the demo and tests, which have no config.
- It copies into a `.part` folder and renames it when complete, so a failed copy never counts as today's. It deletes only folders matching `<name> auto yyyy-mm-dd`.
- Limits: two slipboxes with the same folder name share backup names, and seven full copies include every PDF.

## Changes made outside the app

When something else (a script, a sync tool, a restored backup) changes the open slipbox's `vault.json`, the app reloads it within about a second, keeping the section and open note.

How it is built:
- `VaultRoot` watches the slipbox folder (`Directory.watch`, events settled for 300 ms; `watchDisk`, on only in `main`) and calls `reloadIfChanged`, which compares the file with what `VaultStore` last read or wrote (`changedOnDisk`), so the app's own saves never trigger it.
- With unsaved text open it asks first, through the Discard / Keep editing prompt. Keep editing means the next save writes over the outside change.
- A changed file that cannot be read sets `AppState.holdSaves`: saves stop, with a banner, until the file is fixed, so the app never writes over it.
- Only `vault.json` is reloaded. `Capture/` and `AI/inbox/` are watched too (`_watchCapture`, `_watchAiInbox`, settled for 400 ms). `ai_vault.json`, `settings.json` and edits to `Notes/` are not read back.

## Moving from older versions

At startup `main` renames the 1.1-beta `Documents/Slipboxes` to `_marksource` once (`VaultStore.moveOnce`, only when the target is missing or empty) and rewrites remembered paths under it (`AppConfig.replacePrefix`, on the real config even with `--demo`). Then an old `Documents/Zettel` slipbox (`VaultStore.legacyDefaultDir`) moves to `_marksource/Slipbox` (`moveLegacyDefault`, only when it holds a vault.json and nothing is at the new place) and the config follows (`AppConfig.replacePath`). A rename that fails, for example with a file open elsewhere, leaves the folder where it is, with a notice.

## The demo

`--demo` opens a separate Calculus 1 slipbox in `Documents/_marksource/Demo`: 3 references, 6 literature notes, 6 permanent notes with reasoned links, 5 inbox items and coloured exam keywords. It is seeded by `addCalculusSample` only when it has no vault.json yet, and it never touches a real slipbox (sample notes must never mix into real ones). It reads the app-wide preferences but never writes them. Delete the folder to start the demo over.

Tests and `bin/try_vault.dart` run with no folder at all, in memory.

## Not decided

Sync across devices is undecided and must be agreed before storage gets more complex. iOS cannot share a plain folder the way desktop does, and `defaultDir` has no iOS answer yet.

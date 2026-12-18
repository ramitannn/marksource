# Marksource: architecture and context

The detail behind CLAUDE.md: where code lives, how the data model and persistence work, naming history, product context and platform plans. CLAUDE.md keeps the rules; feature behaviour is in [features/](features/README.md); the current state of work is in [HANDOFF.md](HANDOFF.md).

## Code layout

```
lib/
  version.dart         appVersion, kept equal to pubspec's version (a test checks)
  main.dart            app entry: loads the vault from disk, or shows LoadErrorApp
  app_state.dart       ChangeNotifier around Vault + view state (section, open note, edit mode, pane sizes)
  core/                pure Dart: no Flutter or material_ui imports, ever
    vault.dart         Note, Link, Citation, Vault (all method rules)
    sample_vault.dart  Calculus 1 sample for the --demo vault, built through the Vault API
    markdown_export.dart  vault -> one .md per note in folders (pure, no file access)
    ai_vault.dart      AI vault: entries kept for Claude, no method rules; inbox suggestions
    ai_changes.dart    `action:` files in AI/inbox/ (organise, link, edit) applied to existing entries
    note_links.dart    inline note link syntax `[text](note:id)`
    inline_tags.dart   `#word` keywords in text (`inlineTags`), skipping code, math and links
    md_table.dart      Markdown tables as text: find the cell at the cursor, add/delete rows and columns, Tab between cells
    ai_export.dart     AI/INDEX.md + AI/entries + inbox README; Claude Code skill text
    code_fence.dart    inside a ``` fence: indent/outdent lines, keep indentation on Enter
    capture_drops.dart Markdown files dropped in <slipbox>/Capture/ turned into Vault actions, or note drafts (`NoteDraft`) for the owner to save
  platform/
    files.dart         FileActions: PDF/image picker (file_selector), open in system app; faked in tests
    store.dart         VaultStore: vault.json load/save (atomic, .bak), import files into files/, copyVault
    markdown_mirror.dart  writes the Markdown copy to Notes/, touching only files it wrote
    markdown_worker.dart  background isolate that builds and writes the Markdown copy after each save
    claude_skill.dart  installs the Claude Code skill `/ms` (`skillFiles` in ~/.claude/skills/ms/, only its own) and removes old copies under `legacySkillNames` if it wrote them
    app_config.dart    remembers the chosen vault folder (%APPDATA%\Marksource\config.json)
  ui/                  one folder per feature, plus the shared pieces
    shell/             the window frame and app-wide pieces
      shell.dart         desktop layout, resize seams, overlays
      vault_root.dart    holds the open slipbox; swaps it on a switch (implements SlipboxHub); watches the disk; owns the tray
      title_bar.dart     custom title bar (Windows): title, layout toggles, window buttons
      tray.dart          notification-area icon and menu (Windows); TrayMenuModel is the testable part
      sidebar.dart       navigation, favourites, recent
      slipbox_switcher.dart  sidebar header: switch, add, open or forget slipboxes
      ribbon.dart        the optional vertical toolbar (Settings > Display)
      app_shortcuts.dart app-wide shortcuts, installed via MaterialApp.builder
      hotkeys.dart       HotkeyAction (every changeable shortcut, label, group, defaults) and Hotkeys (current keys)
    theme/             how things look, no behaviour
      theme.dart         AppTheme presets, Palette, Radii, TextSize, Fonts, TextStyles, buildTheme
      brand.dart         appName ('Marksource') and BrandMark, the logo, drawn in code from theme colours
      ai_mark.dart       AiMark, the AI slipbox's own icon
      colors.dart        note/keyword colour swatches, ColorMenu picker, displayColor
      color_wheel.dart   custom colour picker (hue wheel, brightness, hex)
      format.dart        note labels (Markdown stripped), type icons/names, dates
    editor/            the Markdown writing stack, shared by every editor
      markdown_writer.dart  MarkdownWriter: Live/Source text for the note editor, Promote, the literature dialog and the AI entry pane (`quiet` mode, `WriterMenu` as the "...")
      live_editor.dart   Live: paragraphs rendered except the one being edited
      table_grid.dart    a Markdown table paragraph edited cell by cell
      markdown_tools.dart  the shared `MarkdownActions`, slash commands and bubble actions
      editor_assist.dart slash menu and selection bubble
      markdown.dart      MarkdownView, the renderer (flutter_markdown_plus), NoteImage
      math.dart          LaTeX syntax and drawing (flutter_math_fork), math symbol picker
      code_block.dart    fenced code rendering: language label, copy button
      line_numbers.dart  line-number gutter for Live and Source
    capture/           capture_page.dart, quick_capture.dart (Ctrl+N), note_drafts.dart (Claude's drafts above the Inbox)
    notes/             the lists and one note on screen
      list_page.dart     Inbox, Reference, Literature and Permanent lists
      note_pane.dart     reading view, header, links and backlinks
      note_editor.dart   editing a note
      promote_view.dart  original beside the rewrite, link picker, save rules
      link_picker.dart   pick notes with a reason each (Promote, Add link, NoteLinkDialog)
      keyword_editor.dart  keyword chips and box
      note_dialogs.dart  Add link, literature note, NoteLinkDialog
      note_menu.dart     right-click menus for notes and folders, delete confirmation
    references/        add_source_dialog.dart, pdf_reader.dart (in-app PDF reader, pdfrx)
    folders/           folders_page.dart, folder_dialogs.dart
    search/            search_page.dart
    graph/             graph.dart (ForceGraph, NoteGraph, LocalGraph), graph_sim.dart (layout and worker isolate), ai_graph.dart, graph_page.dart
    drafts/            drafts_page.dart
    ai_slipbox/        ai_vault_page.dart, ai_entry_pane.dart (entry editor), ai_look.dart (kind colours and icons)
    settings/          settings_page.dart, licences_dialog.dart, guide.dart (in-app guide), tour.dart ("Show me around")
    shared/            page_parts.dart (page header, empty message), resize_handle.dart
test/core/             Vault and AI vault rules (no widgets)
test/platform/         store, Markdown export and worker, Capture drops and AI changes against a temp folder
test/ui/               widget tests, including layout_sweep_test.dart
bin/try_vault.dart     headless smoke run of core/
bin/stress_vault.dart  large throwaway slipbox for speed checks
tool/app_icon_test.dart  regenerates the Windows icon (kept out of test/ on purpose)
tool/ms_cli/           the `ms` command line, its own package (see features/capture-folder-and-cli.md)
windows/               the only platform folder; others were removed (December 2026) and come back with `flutter create --platforms=<name> .`
```

Imports use `package:marksource/...`, not relative paths.

## Data model and state

Two collections are the whole data model:

- `Note`: id (stable, timestamp-based, never changes), type (`NoteType` enum: fleeting, literature, reference, permanent), title, body, keywords, created, optional colour, optional folder.
- `Link`: fromId, toId, reason. Stored separately from notes. Backlinks are a reverse lookup on links, never stored twice.

Folders: `Note.folder` is a "/"-separated path ("Calculus/Limits"); `Vault` keeps the folder list too, so empty folders exist (`createFolder`, `moveToFolder`, `renameFolder` moves subfolders and notes, `deleteFolder` moves notes up a level and never deletes a note). Names follow Windows' rules (`Vault.normaliseFolder`) because each folder is a real directory in the Markdown copy, and names differing only in case are the same folder. Folders are organisation only: no method rule depends on them; links and keywords still carry the structure.

Colours are cosmetic metadata (no rule depends on them), allowed on every note type: `Vault.setNoteColor` for a note, `Vault.setKeywordColor` for a keyword (kept even when no note uses it). `Vault.colorOf` resolves the colour shown: the note's own, else its first coloured keyword, else none (UI grey). Stored as `0xRRGGBB` ints, saved as `"#rrggbb"`; malformed colours are dropped on load instead of refusing the vault. The UI offers nine preset swatches plus a Custom colour wheel (`ui/theme/colors.dart`, `ui/theme/color_wheel.dart`).

`Vault` is the single "brain": it owns both lists and every action (capture, inbox, addReference, addLiterature, promote, addKeywords, search, backlinks, gather for reassembly). All method rules are enforced in `Vault`, not in widgets. Screens call `Vault`; they never mutate data directly. Keep `Vault` pure Dart (no Flutter imports) so it can be checked with `dart run` and tested without a widget harness.

State: `Vault` emits on a plain Dart `Stream<void> changes` after every successful action. The UI layer wraps that in a `ChangeNotifier` so screens rebuild; `Vault` itself never imports Flutter.

Rule enforcement: a rule violation throws `VaultRuleError`. Internal link reasons `Vault.reasonCites` (literature -> reference) and `Vault.reasonDerivedFrom` (permanent -> source) carry meaning: the inbox treats a fleeting note with a derived-from backlink as processed, and `literatureFor` relies on cites links. Reference notes hold their bibliographic fields in `Note.citation`; duplicates are detected by citation key.

Persistence: a slipbox is a folder (default `~/Documents/_marksource/Slipbox`, `VaultStore.defaultDir`; others beside it in `VaultStore.slipboxesDir`; backups in `Documents/_marksourcebackups`) holding `vault.json` (format documented above `Vault.toJson`), `files/` for imported PDFs and images (vault-relative paths, resolved through `AppState.resolvePath`), `settings.json`, `ai_vault.json`, `Capture/`, `AI/` and the Markdown copy in `Notes/`. `AppState` saves after every action, atomically, keeping `vault.json.bak`; every change made in one turn of the event loop shares one save. Rules that hold whenever this code changes:

- Bump the `version` field of vault.json on any breaking change and keep loading old versions.
- Call `AppState.flushSaves` before anything that reads the files on disk (backup, copying or switching slipboxes).
- A file that fails to load (`VaultFormatError`) shows `LoadErrorApp` and is never overwritten. A failed save shows a banner, never a crash. A changed file that cannot be read sets `AppState.holdSaves`.
- The Markdown copy is one-way (vault.json is the master; two-way sync needs a design decision). `MarkdownMirror` only deletes or overwrites files listed in `Notes/.marksource-export.json`, so the user's own files are never touched. It runs on a background isolate (`platform/markdown_worker.dart`); `AppState.backgroundExport` is off in tests and `exportIdle` waits for it.
- Keep `buildMarkdownExport` linear: no per-note `Vault.outgoing`/`backlinks` (each scans every link) and no `RegExp` built inside loops. `Vault.inbox()` and search text are cached because the UI asks every frame; clear caches in `_changed`/`_addNote`.
- Preferences live in `settings.json`, written atomically and never mid-drag; a missing or broken file means defaults. Most are app-wide (`AppState.sharedSettingKeys`, mirrored to `AppConfig.preferences` in `%APPDATA%\Marksource\config.json`); only favourites and recent stay per slipbox. The demo reads shared preferences but never writes them.
- `--demo` opens `Documents/_marksource/Demo` and never touches a real slipbox. Sample notes must never be mixed into a real vault.
- Sync across devices is undecided and must be agreed before storage gets more complex.

Save timings, old-folder migrations, live reload and the export flow are in [features/storage.md](features/storage.md).

Unsaved drafts: `NoteEditor` and `PromoteView` register a dirty check with `AppState.registerDraft`. `open`, `closeNote`, `startEdit` and `startPromote` go through `_guard`, which parks the action in `pendingDiscard` when there is unsaved text; the shell then shows a Discard / Keep editing prompt. Explicit Cancel and Esc discard without asking.

Core lookups the app must answer: outgoing links, backlinks, notes by keyword, full-text search, unprocessed fleeting notes.

## Naming

Name: the app is called Marksource in the interface (`appName` in `ui/theme/brand.dart`; window title, title bar, Settings, About, the AI slipbox header, the Windows file description and product name (`FileDescription`/`ProductName` in `windows/runner/Runner.rc`, which the taskbar menu shows; Windows caches it per exe path in `HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache`, so an old name lingers until that entry is deleted) and the exe, `Marksource.exe` via `BINARY_NAME` in `windows/CMakeLists.txt`) (user decision, December 2026). The Dart package is `marksource` (renamed from `zettel_app`, December 2026; the Windows CMake project too). The root widget is `MarksourceApp`. Disk names moved with a migration (meant for 1.4; pubspec is still 1.3.0): config is `%APPDATA%\Marksource\config.json` (`~/.config/marksource` elsewhere), copied once from the old `%APPDATA%\Zettel` copy by `AppConfig.adoptLegacy` (a copy, so older versions still start; `windows/runner/main.cpp` reads the new file, else the old), and the export manifest is `.marksource-export.json`, read from `.zettel-export.json` when missing and that file deleted after the next export. "Zettel" stays only where it must: the file format ids `zettel-vault` and `zettel-ai-vault` (`Vault.formatName`, `AiVault.formatName`, which existing files carry), the legacy paths the migrations read (`Documents/Zettel`, `legacySkillNames`), and the old-name fallbacks above. The Android, iOS and macOS bundle ids (`com.example.zettel_app` / `com.example.zettelApp`) are `flutter create` placeholders still to be set with the platform work. The Claude Code skill is `/ms` (`skillName` in `platform/claude_skill.dart`; user decision, December 2026): one folder with SKILL.md (router and ask mode) and one file per mode (add, remember, link, tidy, explain; texts from `buildClaudeSkills`, help in `skillHelp`, which a test checks covers every mode). Copies the app wrote under old names (`legacySkillNames`: zettel-vault, marksource, the six marksource-* commands) make the status stale (Settings offers Update), and installing removes them, so old and new never sit side by side. Backups go to `Documents/_marksourcebackups` (`VaultStore.backupsFolder`). The logo (`BrandMark`) is a line drawing over a fill colour (shapes are filled so nearer cards hide farther ones); pass `fill` matching what is behind it.

Wording: the interface says "reference note" (sidebar "Reference", page "Reference notes", "Add reference note"), never "source", for the note type (user decision, November 2026). Code names (`Section.sources`, `add_source_dialog.dart`, `SourcePdf`, `start-source`) are unchanged. "Source" still means the Markdown Source view, and the book or article itself ("What does the source say?"). The interface says "slipbox" for what the code calls a vault (user decision, November 2026): sidebar, Settings > Slipbox, dialogs, errors. Code names (`Vault`, `VaultStore`, `VaultRoot`, `vault.json`) are unchanged. The AI vault is called "AI slipbox" in the interface and in the files Claude reads (INDEX.md header, skill text) (user decision, November 2026); code names (`AiVault`, `ai_vault.json`, `Section.ai`, the `AI/` folder) are unchanged so existing exports keep working; the skill itself is `/ms` (see Name above).

## Market gaps (product context)

What existing apps get wrong, and therefore what this app is for. Use these to judge feature requests and design trade-offs.

- **No opinionated workflow.** Obsidian and Logseq are blank canvases; users tweak plugins instead of writing, and nothing stops the inbox becoming a graveyard. This app enforces the method pipeline in CLAUDE.md and keeps the inbox in front of the user.
- **Poor Folgezettel support.** Luhmann used alphanumeric branching ids (1, 1a, 1a1) to fix trains of thought; modern apps only offer flat wiki-links and tags, so users hack numbering by hand. Not yet in the data model: `Note.id` is timestamp-based and links are flat. Adding branching is an open design decision; raise it before implementing.
- **Lock-in versus sync friction.** Cloud apps (Notion, Roam, Bear) trap notes in proprietary formats that break links on export; local plain-text apps (Obsidian, The Archive) need paid add-ons or workarounds for mobile sync. Keep storage in an open, documented format with links that survive export, and treat the sync decision accordingly.
- **Graph views fail at scale.** They become unreadable past a few thousand notes. Retrieval runs on backlinks, keywords and 1-2 hop gathering, never on the graph. A global graph exists at the user's request (November 2026) for seeing clusters and gaps, kept readable with type filters, fleeting notes hidden by default, labels only when zoomed in, and colours by keyword. Do not make the graph a navigation dependency. Layout and painting (Barnes-Hut, a worker isolate above 1,000 nodes) are in [features/finding-notes.md](features/finding-notes.md) (The graph at scale).
- **Capture-to-synthesis friction.** Apps make clipping effortless but do little to turn material into original thought, and few resurface forgotten notes. The Promote screen addresses the first half; resurfacing old or weakly linked notes is a candidate feature, not yet planned.
- **Weak mobile experience.** The method relies on deep reading, side-by-side reference and keyboard linking, so mobile companions feel like stripped-down editors. On phones (Android first, then iOS), prioritise fast capture and inbox processing; keep heavy linking work desktop-first without making it impossible on phone.

## Android (set aside, December 2026)

Android was to be the next platform (user decision, December 2026) and is set aside for now; it still comes before Linux and iOS. Phone use follows the mobile market gap (Market gaps above): fast capture and inbox processing first, reading second, heavy linking possible but not optimised. The method rules do not relax on a phone; Promote still requires a reasoned link.

What blocks it in the current code (check each before building):

- Paths come from `HOME`/`USERPROFILE` (`VaultStore.documentsDir`, `AppConfig.system`, `claude_skill.dart`). Android sets neither usefully, so the default slipbox and config.json have no home. An app-private folder is the likely answer (`path_provider` is already a transitive dependency but not a direct one; adding it needs approval like any package). Where slipboxes live on Android ties into the undecided sync question: app-private storage is invisible to other apps and lost on uninstall, shared storage needs scoped-storage permissions or the system folder picker (SAF), which hands back content URIs rather than `dart:io` paths.
- Desktop-only pieces: `window_manager` and `nativeapi` (title bar, tray, launch at startup) are guarded by `Platform.isWindows` in `main.dart`, but `nativeapi`'s native-assets hook may still try to compile C++ for an Android build; check before anything else. Single-instance code is in the Windows runner only.
- `FileActions` (`platform/files.dart`) opens and reveals files through `explorer.exe`/`open`/`xdg-open`; on Android `canOpenExternally` is false, so opening a PDF in another app, Show in system explorer and Open folder need an Android path (intent or share sheet) or must hide.
- Layout: the shell assumes a desktop window (900x600 minimum, `_Zoom` never lays out below it, resizable side-by-side panes, hover-revealed row actions in the inbox). A phone needs a single-pane layout with navigation instead of seams, and touch targets for anything shown only on hover. Add phone sizes to `layout_sweep_test.dart`.
- Keyboard-first features (hotkeys, slash menu, Tab between table cells, Ctrl+Enter) need a touch path; the slash menu works with the soft keyboard but the hotkey hints should hide on touch.
- The Claude Code skill and AI slipbox export assume a desktop with `~/.claude`; on Android the AI slipbox can stay as data, but Settings > AI slipbox's install actions should hide.

Packages already used that support Android: `file_selector`, `pdfrx`, `flutter_math_fork`, `flutter_markdown_plus`. Confirm each still builds once the SDK is installed.

## Build order

1. `Note`, `Link`, `Vault` in `lib/core/vault.dart`, tested headless via `bin/try_vault.dart`. (Done)
2. Capture screen + Inbox. (Done)
3. Note view with links and backlinks. (Done)
4. Reference and literature notes, then Promote screen. (Done)
5. Keyword search, then Draft builder. (Both done; the draft builder is the Drafts page)
6. JSON persistence, then sync decision. (Persistence done; sync undecided)
7. Android: storage location, phone layout, touch paths (next major update).

## Environment

- Windows 11, Git Bash (MINGW64), editor is VSCodium (not VS Code) with the Dart Code Flutter extension.
- Flutter 3.50.1 stable, SDK at `C:\Users\ralph\flutter` (on user PATH).
- Visual Studio Community 2026 with "Desktop development with C++" for Windows builds. Chrome deliberately not installed (ignore that `flutter doctor` warning). The Android SDK is not installed yet; it is needed for the Android work (Android Studio or the command-line tools, then `flutter doctor --android-licenses`).
- iOS builds require a Mac; not available yet. Linux builds must be done on Linux.
- Only `windows/` is kept. `android/`, `ios/`, `linux/`, `macos/` and `web/` were removed while unused (December 2026); regenerate one with `flutter create --platforms=<name> .` when its work starts, then set its package id, label and icon to Marksource.

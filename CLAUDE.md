# Zettel app

A cross-platform Zettelkasten note app built with Flutter and Dart. Targets: Windows, Linux and iOS (Android and web are out of scope).

## The method (non-negotiable rules)

The app enforces the Zettelkasten workflow. Without these rules it is just a notes app.

Pipeline: fleeting -> literature (cites a reference) -> permanent -> keywords/index -> reassemble into writing.

- **Fleeting notes**: instant capture, body + timestamp only, zero required fields. Temporary; processed via an inbox (oldest first) where each is deleted or promoted.
- **Reference notes**: bibliographic record only (author, title, year, source type, page/URL, citation key). No interpretation. One source = one reference note; check for duplicates before creating.
- **Literature notes**: short, in the user's own words, tied to one source. Must not be saveable without a link to a reference note (provenance).
- **Permanent notes**: one idea per note, full sentences, standalone. Promotion creates a NEW note (never edits the original), links back to its source note ("derived from"), and requires at least one link to an existing note with a reason. Save is blocked until a link exists. One exception: when the vault has nothing linkable yet (only fleeting notes), the first permanent note may be saved without links, or the vault could never start (`Vault.hasLinkTargets`). Every later note must link.
- **Keywords**: chosen for future retrieval ("when would I want to find this?"), not topic description.
- **Reassemble**: pick a start note, gather notes 1-2 hops away via links, user reorders them, export joined bodies as a draft.

Friction at the promote-to-permanent step is a feature. Do not "simplify" it away.

## Commands

Run from `zettel_app/`.

- Run the app: `flutter run -d windows`
- Headless logic check: `dart run bin/try_vault.dart` (works only while nothing it imports pulls in Flutter)
- Tests: `flutter test`; single file: `flutter test test/core/vault_test.dart`; single test by name: `flutter test --plain-name "promote"`
- Lint/analyse: `flutter analyze` (rules from `flutter_lints`, platform folders excluded)
- Format: `dart format lib test bin`
- Dependencies: `flutter pub get`

`dart test` needs `package:test`, which is not a dependency. Use `flutter test` (it also runs pure-Dart tests) unless `test` is added as a dev dependency.

## Code layout

```
lib/
  main.dart            app entry: loads the vault from disk, or shows LoadErrorApp
  app_state.dart       ChangeNotifier around Vault + view state (section, open note, edit mode, pane sizes)
  core/                pure Dart: no Flutter or material_ui imports, ever
    vault.dart         Note, Link, Citation, Vault (all method rules)
  platform/
    files.dart         FileActions: PDF/image picker (file_selector), open in system app; faked in tests
    store.dart         VaultStore: vault.json load/save (atomic, .bak), import files into files/
  ui/
    theme.dart         Palette, TextStyles, buildTheme
    format.dart        note labels (Markdown stripped), type icons/names, dates
    colors.dart        note/keyword colour swatches, ColorMenu picker, displayColor
    shell.dart         desktop layout, global shortcuts, resize seams
    title_bar.dart     custom title bar (Windows): title, layout toggles, window buttons
    sidebar.dart
    pages/             one file per section page (capture, list/inbox/sources/notes, graph, search, settings, placeholder)
    note/              note pane, Markdown editor and renderer, graph widget (local and global)
    widgets/           shared pieces (page header, empty message, resize handle)
test/core/             Vault rules (no widgets)
test/ui/               widget tests
bin/try_vault.dart     headless smoke run of core/
```

Imports use `package:zettel_app/...`, not relative paths.

## Architecture

Two collections are the whole data model:

- `Note`: id (stable, timestamp-based, never changes), type (`NoteType` enum: fleeting, literature, reference, permanent), title, body, keywords, created, optional colour.

Colours are cosmetic metadata (no rule depends on them), allowed on every note type: `Vault.setNoteColor` for a note, `Vault.setKeywordColor` for a keyword (kept even when no note uses it). `Vault.colorOf` resolves the colour shown: the note's own, else its first coloured keyword, else none (UI grey). Stored as `0xRRGGBB` ints, saved as `"#rrggbb"`; malformed colours are dropped on load instead of refusing the vault. The UI offers a fixed swatch set (`ui/colors.dart`), not a free picker.
- `Link`: fromId, toId, reason. Stored separately from notes. Backlinks are a reverse lookup on links, never stored twice.

`Vault` is the single "brain": it owns both lists and every action (capture, inbox, addReference, addLiterature, promote, addKeywords, search, backlinks, gather for reassembly). All method rules are enforced in `Vault`, not in widgets. Screens call `Vault`; they never mutate data directly. Keep `Vault` pure Dart (no Flutter imports) so it can be checked with `dart run` and tested without a widget harness.

State: `Vault` emits on a plain Dart `Stream<void> changes` after every successful action. The UI layer wraps that in a `ChangeNotifier` so screens rebuild; `Vault` itself never imports Flutter.

Rule enforcement: a rule violation throws `VaultRuleError`. Internal link reasons `Vault.reasonCites` (literature -> reference) and `Vault.reasonDerivedFrom` (permanent -> source) carry meaning: the inbox treats a fleeting note with a derived-from backlink as processed, and `literatureFor` relies on cites links. Reference notes hold their bibliographic fields in `Note.citation`; duplicates are detected by citation key.

Persistence: the vault is a folder, by default `~/Documents/Zettel` (`VaultStore.defaultDir`): `vault.json` (format documented above `Vault.toJson`; `format`/`version` fields, bump the version on any breaking change and keep loading old versions) plus `files/` for imported PDFs and images, referenced by vault-relative paths (`files/x.pdf`) and resolved through `AppState.resolvePath`. `AppState` saves after every vault change (atomic temp-file rename, previous version kept as `vault.json.bak`); a save failure shows a banner, it does not crash. A file that fails to load (`VaultFormatError`) shows `LoadErrorApp` and is never overwritten. Preferences go in a separate `settings.json` in the same folder (`AppState.settingsToJson`/`applySettings`, `VaultStore.loadSettings`/`saveSettings`): written atomically when they change, never mid-drag, and a missing or broken file just means defaults (it never blocks startup or touches vault.json). Tests and `bin/try_vault.dart` run with no store (in memory). There is no demo data any more; first launch starts empty. Sync across devices is undecided and must be agreed before storage gets more complex (iOS cannot share a plain folder like desktop, and `defaultDir` has no iOS answer yet).

Unsaved drafts: `NoteEditor` and `PromoteView` register a dirty check with `AppState.registerDraft`. `open`, `closeNote`, `startEdit` and `startPromote` go through `_guard`, which parks the action in `pendingDiscard` when there is unsaved text; the shell then shows a Discard / Keep editing prompt. Explicit Cancel and Esc discard without asking.

Core lookups the app must answer: outgoing links, backlinks, notes by keyword, full-text search, unprocessed fleeting notes.

## Key features

What the app does today. Keep this list current: whenever a feature is added, changed or removed, update this section in the same change.

Capture and inbox
- Capture screen (opens first): type a thought, Ctrl+Enter saves it as a fleeting note. Ctrl+N jumps here from anywhere.
- Inbox: fleeting notes oldest first, count badge in the sidebar, Promote or Discard on each row.

Sources
- Add source dialog: author, title, year, type, citation key (suggested from surname + year); duplicate keys refused.
- Source PDF: optional on add, or attach later; copied into the vault; open in the system PDF app, replace, remove; warns if the file is missing.
- Write literature note from a source; it cites the source automatically.

Promote
- Promote view: original beside a blank rewrite, link picker with a reason per link, Save blocked with the reason shown until there is a rewrite and at least one reasoned link (except the vault's first permanent note, when nothing is linkable yet; the view says so). Creates a new permanent note; the source leaves the inbox.

Notes and links
- Note pane: Markdown reading view, type and dates, links shown reason first, backlinks, everything clickable.
- Add link dialog on permanent and literature notes, reason required per link. Fleeting notes are never offered as link targets. With no links yet, the Links section says how this note type gets links (fleeting: Promote button; source: write a literature note).
- Local graph of the open note (1 or 2 links out): hover highlights neighbours, drag nodes, click to open.
- Global graph (Graph in the sidebar, Ctrl+G): every note, filter by type (fleeting hidden at first) and hide unlinked notes; scroll to zoom, drag the background to pan, Fit to reset; labels show only when zoomed in or near the hovered note. Clicking a node opens the note in a resizable pane beside the graph.
- Colours: set a colour per note (palette button in the note pane) and per keyword (the dot on a keyword chip, or the keyword list beside the global graph). A note's own colour wins over its keywords'. Colours show in both graphs, list rows, the sidebar and the note header.
- Favourites and recent notes in the sidebar, remembered between runs.

Editing
- Markdown editor for fleeting, literature and permanent notes (not references): toolbar for bold, italic, heading, list, quote, code and image; live preview beside or below; Ctrl+E edit, Ctrl+S save, Esc cancel, Ctrl+B and Ctrl+I.
- Images inserted from a file are copied into the vault; a missing image shows a placeholder.
- Unsaved-text guard: leaving an edit or promotion with typed text asks Discard or Keep editing.

Retrieval
- Keywords on every note, shown between title and content in both reading and edit view (order: title, keywords, content; Tab follows it): add (commas for several), remove, click one to list every note with it. In the editor, keyword changes apply at once; Cancel only drops title and body edits.
- Search: full text, or `#word` for keywords. Ctrl+K.

Settings (sidebar gear, title bar gear, Ctrl+,)
- Reading text size (Small to Larger, scales note text but not the interface), screen to open on launch, Reset layout, vault location with Open folder and note counts, keyboard shortcut list. Changes apply and save at once.

Storage
- Auto-save after every change to `Documents/Zettel/vault.json` (open JSON format), atomic write, previous version in `vault.json.bak`; attachments in `files/`.
- Unreadable vault file: error screen, file left untouched. Failed save: banner, no crash.

Layout
- Grey-dark theme; serif for reading and writing, sans for the interface. Custom title bar on Windows, like VSCodium's: drag to move, double-click to maximise; centred "note - vault - Zettel" with a dot while there is unsaved text; toggles for sidebar, list pane (hides the list beside an open note) and Graph; app-drawn minimise, maximise (Windows 11 snap layouts) and close (asks first if there is unsaved text). Elsewhere, and if the window library fails, the native bar stays, forced dark in the sidebar grey (caption colour needs Windows 11).
- Drag to resize sidebar, list and editor/preview split; double-click a seam to reset; the sidebar folds to icons when dragged narrow or with Ctrl+.

Not built yet: Draft builder (reassemble), in-app PDF viewer, pasting or dragging images in, sync, iOS, Folgezettel ids, resurfacing forgotten notes, custom title bar on Linux (Windows only so far).

## Market gaps (product context)

What existing apps get wrong, and therefore what this app is for. Use these to judge feature requests and design trade-offs.

- **No opinionated workflow.** Obsidian and Logseq are blank canvases; users tweak plugins instead of writing, and nothing stops the inbox becoming a graveyard. This app enforces the pipeline above and keeps the inbox in front of the user.
- **Poor Folgezettel support.** Luhmann used alphanumeric branching ids (1, 1a, 1a1) to fix trains of thought; modern apps only offer flat wiki-links and tags, so users hack numbering by hand. Not yet in the data model: `Note.id` is timestamp-based and links are flat. Adding branching is an open design decision; raise it before implementing.
- **Lock-in versus sync friction.** Cloud apps (Notion, Roam, Bear) trap notes in proprietary formats that break links on export; local plain-text apps (Obsidian, The Archive) need paid add-ons or workarounds for mobile sync. Keep storage in an open, documented format with links that survive export, and treat the sync decision accordingly.
- **Graph views fail at scale.** They become unreadable past a few thousand notes. Retrieval runs on backlinks, keywords and 1-2 hop gathering, never on the graph. A global graph exists at the user's request (November 2026) for seeing clusters and gaps; it is kept readable with type filters, fleeting notes hidden by default, labels only when zoomed in, and colours by keyword. Repulsion is all-pairs up to 150 nodes, then neighbour-cells only (grid in `NoteGraph._repelNearby`), and labels are cached between frames; test covers 300 notes. Do not make the graph a navigation dependency.
- **Capture-to-synthesis friction.** Apps make clipping effortless but do little to turn material into original thought, and few resurface forgotten notes. The Promote screen addresses the first half; resurfacing old or weakly linked notes is a candidate feature, not yet planned.
- **Weak mobile experience.** The method relies on deep reading, side-by-side reference and keyboard linking, so mobile companions feel like stripped-down editors. On iOS, prioritise fast capture and inbox processing; keep heavy linking work desktop-first without making it impossible on phone.

## Build order

1. `Note`, `Link`, `Vault` in `lib/core/vault.dart`, tested headless via `bin/try_vault.dart`. (Done)
2. Capture screen + Inbox. (Done)
3. Note view with links and backlinks. (Done)
4. Reference and literature notes, then Promote screen. (Done)
5. Keyword search, then Draft builder. (Keyword search done; Draft builder not built)
6. JSON persistence, then sync decision. (Persistence done; sync undecided)

Current state: steps 1-4 and keyword search are done. Capture, inbox (promote or discard), sources (add source, PDF, write literature note), notes, search (`#word` searches keywords) all work; Drafts is a placeholder. Promote (`ui/note/promote_view.dart`) replaces the note pane body: original beside a blank rewrite (nothing copied across, on purpose), `LinkPicker` below, Save disabled with a stated reason until the body is written and there is at least one link with a reason. `LinkPicker` (`ui/note/link_picker.dart`) is shared with the "Add link" dialog on permanent and literature notes; it never offers fleeting notes as targets. Keywords are edited inline on every note (`ui/note/keyword_editor.dart`); clicking a chip searches `#keyword`. Favourites, recent, pane sizes, graph filters, reading size and start section live in `AppState` and are saved to `settings.json` (see Persistence). Both graphs use `NoteGraph` in `ui/note/graph.dart`, a hand-rolled force-directed `CustomPainter` (no package): `LocalGraph` feeds it the open note's 1- or 2-link neighbourhood, `GraphPage` the filtered whole vault with zoom and pan on. In the Graph section the shell lays out sidebar, graph, then the open note at `graphPaneWidth`. Pane sizes (sidebar, list, editor/preview split) live in `AppState` and change by dragging `ResizeHandle` seams, overlaid via `Stack` so they take no layout space; the note pane keeps a 380px minimum; dragging the sidebar below 130px folds it to icons.

Markdown: note bodies are Markdown. Fleeting, literature and permanent notes can be edited in place via `Vault.editNote` (reference notes cannot; fleeting notes never get a title); promotion still always creates a new note. `[[...]]` in a body is plain text and never creates a `Link`: links only come from the link picker, with a reason. Editor is `lib/ui/note/note_editor.dart` (source editing, toolbar, live preview side by side at 760px or wider, stacked below that); rendering is `lib/ui/note/markdown.dart` via `flutter_markdown_plus` (approved dependency). That package still imports the SDK's deprecated `package:flutter/material.dart`, a separate copy of Material that cannot see the `material_ui` theme, so `MarkdownView` wraps it in that library's own dark `Theme` plus a full style sheet, and uses `material_ui`'s `SelectionArea` instead of the package's `selectable` mode. Check this when upgrading Flutter or the package. `NoteLabel.label` strips Markdown for list and sidebar titles.

Images: the editor's image button inserts `![name](file:///...)` via `imageMarkdown` (file URIs, because raw Windows paths like `C:\x.png` break the Markdown parser). `NoteImage` in `ui/note/markdown.dart` replaces the package's image builder, which renders nothing for a missing file; ours shows "Image not found". Picked images are copied into the vault (`AppState.importFile`) and inserted with a vault-relative path; images inserted before persistence keep their absolute file URI. Paste-from-clipboard and drag-and-drop are not built (both need a new package; ask first).

Source PDFs: a reference note can hold one PDF (`Vault.attachPdf`/`detachPdf`; reference notes only, `.pdf` only). Sources has an "Add source" dialog (PDF optional, title from file name, citation key suggested from author surname + year). The PDF is copied into the vault's `files/` folder and opens in the system's default app. In-app viewing is planned with `pdfrx` 3.x (uses `material_ui`, so no theme workaround), deferred until 3.0.3 is at least two weeks old (about 6 December 2026); do not add it before then without asking. `file_selector` (approved) is a native plugin, so Windows builds need Developer Mode on (`start ms-settings:developers`); `flutter test` and `flutter analyze` work without it.

Title bar: `window_manager` (approved) pinned to exactly 0.7.0, with its native core `nativeapi`, `nativeapi_flutter` and `cnativeapi` pinned to 0.6.1, because newer versions were under two weeks old. Move to window_manager 0.7.1 / nativeapi 0.6.2 after 6 December 2026. 0.7 is built on nativeapi, a C++ library compiled during the build through native-assets hooks (uses the Visual Studio toolchain); there is no plugin code in the Windows runner. `main.dart` hides the native bar (`TitleBarStyle.hidden`) on Windows only and sets `AppState.customTitleBar`; the shell shows `TitleBar` only when that is true, so tests and other platforms keep the plain layout. Native calls throw in widget tests (no native library), so `TitleBar` wraps them; tests cover title, unsaved dot, toggles and the guarded close, not dragging or snap layouts. Not yet run on a real build (Developer Mode was off): check resize edges, drag, double-click maximise and snap layouts on first run.

Toolchain quirks: widgets are imported from `package:material_ui/material_ui.dart` (a pubspec dependency), not `package:flutter/material.dart`. Keep using that. The template also uses Dart dot shorthands (`.fromSeed(...)`, `.center`); the SDK constraint `^3.14.0` allows them.

## Environment

- Windows 11, Git Bash (MINGW64), editor is VSCodium (not VS Code) with the Dart Code Flutter extension.
- Flutter 3.50.1 stable, SDK at `C:\Users\ralph\flutter` (on user PATH).
- Visual Studio Community 2026 with "Desktop development with C++" for Windows builds; Android SDK and Chrome deliberately not installed (ignore those `flutter doctor` warnings).
- iOS builds require a Mac; not available yet. Linux builds must be done on Linux.
- The `android/` and `web/` folders are scaffolding left by `flutter create`; ignore them.

## Working conventions

- British English, metric, sentence-case headings. No emojis anywhere, including code and comments.
- Lead with the fix or answer; keep routine answers brief.
- Before adding any package, API or service, research options and present them with a recommendation and trade-offs. Do not add dependencies until approved.
- Flag missing context, unverified assumptions and risky trade-offs before editing.
- Push back if a change would weaken the method rules above.
- Keep the Key features section current in the same change that adds, changes or removes a feature.

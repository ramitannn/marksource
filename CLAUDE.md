# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Zettel app

A cross-platform Zettelkasten note app built with Flutter and Dart. Targets: Windows, Linux and iOS (Android and web are out of scope).

## The method (non-negotiable rules)

The app enforces the Zettelkasten workflow. Without these rules it is just a notes app.

Pipeline: fleeting -> literature (cites a reference) -> permanent -> keywords/index -> reassemble into writing.

- **Fleeting notes**: instant capture, body + timestamp only, zero required fields. Temporary; processed via an inbox (oldest first) where each is deleted or promoted.
- **Reference notes**: bibliographic record only (author, title, year, source type, page/URL, citation key). No interpretation. One source = one reference note; check for duplicates before creating.
- **Literature notes**: short, in the user's own words, tied to one source. Must not be saveable without a link to a reference note (provenance).
- **Permanent notes**: one idea per note, full sentences, standalone. Promotion creates a NEW note (never edits the original), links back to its source note ("derived from"), and requires at least one link to an existing note with a reason. Save is blocked until a link exists. One exception: when the vault has nothing linkable yet (only fleeting notes), the first permanent note may be saved without links, or the vault could never start (`Vault.hasLinkTargets`). Every later note must link.
- **Links**: every note type can link and be linked to, fleeting notes and sources included (user decision, November 2026), and every link needs a reason. Linking a fleeting note does not take it out of the inbox; only promotion does. Discarding a fleeting note deletes its links. Fleeting notes do not count as link targets for the first-note exception above, since a permanent note linked only to one would lose that link on discard.
- **Deleting**: any note type can be deleted (user decision, November 2026), always after a confirmation that counts the links going with it, flags permanent notes, and warns when literature notes would lose their source (`Vault.deleteNotes`, `AppState.deleteNotes`). Deleting a permanent note returns the fleeting note it came from to the inbox (its derived-from link is gone).
- **Keywords**: chosen for future retrieval ("when would I want to find this?"), not topic description.
- **Reassemble**: pick a start note, gather notes 1-2 hops away via links, user reorders them, export joined bodies as a draft.

Friction at the promote-to-permanent step is a feature. Do not "simplify" it away.

## Commands

Run from `zettel_app/`.

- Run the app: `flutter run -d windows`
- Run with the Calculus 1 demo vault: `flutter run -d windows --dart-entrypoint-args=--demo` (or the "Zettel (Calculus demo vault)" entry in `.vscode/launch.json`)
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
    sample_vault.dart  Calculus 1 sample for the --demo vault, built through the Vault API
    markdown_export.dart  vault -> one .md per note in folders (pure, no file access)
    ai_vault.dart      AI vault: entries kept for Claude, no method rules; inbox suggestions
    note_links.dart    inline note link syntax `[text](note:id)`
    ai_export.dart     AI/INDEX.md + AI/entries + inbox README; Claude Code skill text
  platform/
    files.dart         FileActions: PDF/image picker (file_selector), open in system app; faked in tests
    store.dart         VaultStore: vault.json load/save (atomic, .bak), import files into files/, copyVault
    markdown_mirror.dart  writes the Markdown copy to Notes/, touching only files it wrote
    claude_skill.dart  installs ~/.claude/skills/zettel-vault/SKILL.md (only its own)
    app_config.dart    remembers the chosen vault folder (%APPDATA%\Zettel\config.json)
  ui/
    theme.dart         AppTheme presets, Palette, TextStyles, buildTheme
    format.dart        note labels (Markdown stripped), type icons/names, dates
    colors.dart        note/keyword colour swatches, ColorMenu picker, displayColor
    color_wheel.dart   Custom colour picker (hue wheel, brightness, hex)
    ai_look.dart       AI vault kind colours, icons and mark
    app_shortcuts.dart app-wide shortcuts, installed via MaterialApp.builder
    shell.dart         desktop layout, resize seams, overlays
    quick_capture.dart quick capture popup (Ctrl+N)
    title_bar.dart     custom title bar (Windows): title, layout toggles, window buttons
    pdf_reader.dart    in-app PDF reader (pdfrx)
    sidebar.dart
    pages/             one file per section page (capture, list/inbox/sources/notes, folders, graph, search, settings, AI vault, add source dialog, placeholder)
    vault_root.dart    holds the open vault; swaps it when the vault folder changes
    note/              note pane, note editor, MarkdownWriter (markdown_writer.dart: Live/Source tabs + toolbar + text, shared by editor, Promote and the literature dialog), live editor (live_editor.dart), toolbar (markdown_tools.dart), renderer, math, graphs, promote view, link picker, AI entry pane
    widgets/           shared pieces (page_parts.dart: page header, empty message; resize handle; folder dialogs; note_menu.dart: right-click menus for notes and folders, delete confirmation)
test/core/             Vault and AI vault rules (no widgets)
test/platform/         store and Markdown export against a temp folder
test/ui/               widget tests, including layout_sweep_test.dart
bin/try_vault.dart     headless smoke run of core/
```

Imports use `package:zettel_app/...`, not relative paths.

## Architecture

Two collections are the whole data model:

- `Note`: id (stable, timestamp-based, never changes), type (`NoteType` enum: fleeting, literature, reference, permanent), title, body, keywords, created, optional colour, optional folder.

Folders: `Note.folder` is a "/"-separated path ("Calculus/Limits"); `Vault` keeps the folder list too, so empty folders exist (`createFolder`, `moveToFolder`, `renameFolder` moves subfolders and notes, `deleteFolder` moves notes up a level and never deletes a note). Names follow Windows' rules (`Vault.normaliseFolder`) because each folder is a real directory in the Markdown copy, and names differing only in case are the same folder. Folders are organisation only: no method rule depends on them; links and keywords still carry the structure.

Colours are cosmetic metadata (no rule depends on them), allowed on every note type: `Vault.setNoteColor` for a note, `Vault.setKeywordColor` for a keyword (kept even when no note uses it). `Vault.colorOf` resolves the colour shown: the note's own, else its first coloured keyword, else none (UI grey). Stored as `0xRRGGBB` ints, saved as `"#rrggbb"`; malformed colours are dropped on load instead of refusing the vault. The UI offers a fixed swatch set (`ui/colors.dart`), not a free picker.
- `Link`: fromId, toId, reason. Stored separately from notes. Backlinks are a reverse lookup on links, never stored twice.

`Vault` is the single "brain": it owns both lists and every action (capture, inbox, addReference, addLiterature, promote, addKeywords, search, backlinks, gather for reassembly). All method rules are enforced in `Vault`, not in widgets. Screens call `Vault`; they never mutate data directly. Keep `Vault` pure Dart (no Flutter imports) so it can be checked with `dart run` and tested without a widget harness.

State: `Vault` emits on a plain Dart `Stream<void> changes` after every successful action. The UI layer wraps that in a `ChangeNotifier` so screens rebuild; `Vault` itself never imports Flutter.

Rule enforcement: a rule violation throws `VaultRuleError`. Internal link reasons `Vault.reasonCites` (literature -> reference) and `Vault.reasonDerivedFrom` (permanent -> source) carry meaning: the inbox treats a fleeting note with a derived-from backlink as processed, and `literatureFor` relies on cites links. Reference notes hold their bibliographic fields in `Note.citation`; duplicates are detected by citation key.

Persistence: the vault is a folder, by default `~/Documents/Zettel` (`VaultStore.defaultDir`): `vault.json` (format documented above `Vault.toJson`; `format`/`version` fields, bump the version on any breaking change and keep loading old versions) plus `files/` for imported PDFs and images, referenced by vault-relative paths (`files/x.pdf`) and resolved through `AppState.resolvePath`. `AppState` saves after every vault change (atomic temp-file rename, previous version kept as `vault.json.bak`); a save failure shows a banner, it does not crash. A file that fails to load (`VaultFormatError`) shows `LoadErrorApp` and is never overwritten. Preferences go in a separate `settings.json` in the same folder (`AppState.settingsToJson`/`applySettings`, `VaultStore.loadSettings`/`saveSettings`): written atomically when they change, never mid-drag, and a missing or broken file just means defaults (it never blocks startup or touches vault.json). Markdown copy: after every save, `AppState.exportMarkdown` brings `<vault>/Notes/` in step: one .md per note in the app's folders (front matter with id, type, dates, keywords and citation; title as `#` heading; body with `files/` links rewritten to reach the vault's files/; `## Links` as Obsidian `[[path|name]]: reason`). Built by `core/markdown_export.dart` (pure) and written by `platform/markdown_mirror.dart`, which writes only changed files and only deletes or overwrites files listed in `Notes/.zettel-export.json` (ones it wrote); a file of the user's in the way is skipped and reported in a banner. Case-only renames are handled explicitly (Windows treats them as one file). It is one-way: vault.json is the master copy and edits to the .md files are not read back; two-way sync needs a design decision first. Vault location: `main` opens the folder remembered in `AppConfig` (`%APPDATA%\Zettel\config.json`; ignored with `--demo`), else `Documents/Zettel`; a remembered folder that is missing opens the default with a notice rather than creating an empty vault there. Settings > Files and vault > Change folder either switches to a folder that already holds a vault or copies the current vault into an empty one (`VaultStore.copyVault`, refuses if any vault entry already exists; the old copy is kept). `ui/vault_root.dart` swaps in a fresh `AppState` without a restart. Tests and `bin/try_vault.dart` run with no store (in memory). The real vault starts empty. `--demo` opens a separate vault, `~/Documents/Zettel Demo`, seeded with `addCalculusSample` only when it has no vault.json yet; it never touches the real vault (sample notes must never be mixed into a real vault). Delete that folder to reset the demo. Sync across devices is undecided and must be agreed before storage gets more complex (iOS cannot share a plain folder like desktop, and `defaultDir` has no iOS answer yet).

Unsaved drafts: `NoteEditor` and `PromoteView` register a dirty check with `AppState.registerDraft`. `open`, `closeNote`, `startEdit` and `startPromote` go through `_guard`, which parks the action in `pendingDiscard` when there is unsaved text; the shell then shows a Discard / Keep editing prompt. Explicit Cancel and Esc discard without asking.

Core lookups the app must answer: outgoing links, backlinks, notes by keyword, full-text search, unprocessed fleeting notes.

## Key features

What the app does today. Keep this list current: whenever a feature is added, changed or removed, update this section in the same change.

Capture and inbox
- Quick capture: Ctrl+N or the bolt in the title bar opens a small box over any screen; Enter saves to the inbox and clears it for the next thought, Esc closes, "More options" carries the text to the Capture page.
- Capture page (detailed): Markdown toolbar, Figure (image placed in the text with an optional caption), PDF (inserted as a link that opens the file), optional keywords, Ctrl+Enter saves. Live tab (default): every paragraph renders as it will read except the one being edited, which is styled as you type (`# hello` becomes a heading at once, markers dimmed); click a paragraph to edit, Enter on an empty line starts the next, Esc renders, Up/Down move between paragraphs; click a figure to edit its caption or remove it. Source tab: plain Markdown. Ctrl+/ switches. Still a fleeting note: no title, nothing required. The draft survives moving to another screen (not a restart).
- Inbox: fleeting notes oldest first, count badge in the sidebar; each row is one line with the date, Promote and Discard side by side.
- Note lists (Inbox, Sources, Literature, Permanent, Folders, Search) select like a file manager: click opens; Ctrl+click adds or removes (the open note joins the selection); Shift+click selects a range from the last clicked note; Ctrl+A selects all; Esc clears; Delete asks to delete the selection (or the open note). `AppState.selectedIds`/`clickNote`; cleared when the section changes.
- Right-click a note (acts on the selection if the note is in it, else on that note): Open and Promote (one note), Move to folder (or New folder), Colour, Add keyword, Add/Remove favourites, Copy link (`[title](note:id)`, one per line), Show in system explorer (the note's .md in `Notes/`, via `exportPathOf` and `FileActions.reveal`), Delete (any type, confirmed).

Sources
- Add source dialog: author, title, year, type, citation key (suggested from surname + year); duplicate keys refused.
- Source PDF: optional on add, or attach later; copied into the vault; Read opens it in the in-app reader, PDF app opens the system viewer; replace, remove; warns if the file is missing.
- PDF reader (pdfrx): covers the content area (sidebar stays usable), draggable scroll thumb showing the page number, page count, zoom buttons, PDF app button, Esc or close to leave. PDF links in note text open here too; web and other links go to the system.
- Write literature note from a source; it cites the source automatically.

Promote
- Promote view: original beside a blank rewrite, link picker with a reason per link, Save blocked with the reason shown until there is a rewrite and at least one reasoned link (except the vault's first permanent note, when nothing is linkable yet; the view says so). Creates a new permanent note; the source leaves the inbox.

Notes and links
- Separate lists: Literature (own words on a source, with Promote on each row) and Permanent (one idea each). `Section.notes` is the permanent list.
- No note open: start actions in the style of Obsidian's empty tab (pill buttons with shortcut chips): Process inbox (with the waiting count, opens the oldest; only when the inbox has notes), Quick capture, Add source, Search notes, Open graph.
- Note pane: Markdown reading view, type and dates, everything clickable. Links and Backlinks fold into one line under the text ("Links 2 · Backlinks 1", `AppState.linksExpanded`, not saved); click to unfold, links shown reason first. Adding a link through Add link unfolds it. The internal "derived from" link is not listed (it still exists and drives the inbox).
- Add link dialog on every note type (fleeting and sources too), reason required per link; every note type can be a target.
- Inline note links: Link note in the editor toolbar puts `[text](note:id)` in the text, using the selection as the text (else the target's title); clicking it opens the note; the Markdown copy turns it into a relative .md link. In any note it offers notes this one already links to, or a new note with a required reason, linked at once (stays linked if the edit is cancelled). On Capture there is no note yet, so the link is a draft (no reason, no `Link`). Not in the AI vault.
- Promote pre-fills its link picker with what the original connects to: its own links with their reasons (editable), plus draft links in its text with an empty reason to fill in; any can be removed.
- Local graph of the open note (1 or 2 links out): hover highlights neighbours, drag nodes, click to open.
- Global graph (Graph in the sidebar, Ctrl+G): every note, filter by type (fleeting hidden at first) and hide unlinked notes; scroll to zoom, drag the background to pan, Fit to reset; labels show only when zoomed in or near the hovered note. Clicking a node opens the note in a resizable pane beside the graph.
- Colours: set a colour per note (palette button in the note pane) and per keyword (the dot on a keyword chip, or the keyword list beside the global graph). Nine preset swatches plus Custom: a colour wheel (hue by angle, saturation by distance, brightness slider, hex box), no package; the wheel's layers share one circular clip so no hue fringe shows at low brightness, and hues stay faintly visible at zero brightness (marker and preview show the true colour). A note's own colour wins over its keywords'. Colours show in both graphs, list rows, the sidebar and the note header.
- Favourites and recent notes in the sidebar, remembered between runs.

Editing
- Markdown editor for fleeting, literature and permanent notes (not references): Live tab by default (formatted as you type, like Capture), Source tab with a live preview beside or below; Ctrl+/ switches, and the choice is shared by every editor and remembered (`AppState.sourceMode`, settings.json). Promote's rewrite and the literature note dialog use the same Live/Source writer. Toolbar for bold, italic, heading, list, quote, code, Link note, Figure (with caption), PDF link and Math; Ctrl+E edit, Ctrl+S save, Esc cancel (Esc in Live first finishes the paragraph), Ctrl+B and Ctrl+I.
- Images inserted from a file are copied into the vault; a missing image shows a placeholder.
- Math (LaTeX): `$...$` inline, `$$...$$` as a centred block (one line or several), rendered everywhere notes render. Toolbar Math menu: inline formula, formula on its own line, and a grid of common symbols (fraction, root, power, integral, sum, limit, Greek letters...) drawn as math, each inserting LaTeX with the cursor where you type next. In the live editor, LaTeX is coloured while typed and a live preview appears under the paragraph while it holds a `$`. Bad LaTeX shows its source in red with the error on hover. Prices like "$5 and $6" stay text.
- Unsaved-text guard: leaving an edit or promotion with typed text asks Discard or Keep editing.

Retrieval
- Keywords on every note, shown between title and content in both reading and edit view (order: title, keywords, content; Tab follows it): add (commas for several), remove, click one to list every note with it. In the editor, keyword changes apply at once; Cancel only drops title and body edits.
- Search (Ctrl+K): every word must appear somewhere in the note, any order, part of a word is enough; case and accents ignored; searches title, keywords, a source's author/title/citation key, and body; title hits rank first. `#part` alone finds keywords containing it; `#part` among other words filters by keyword (`Vault.search`, `Vault.searchKeyword`). Search in folder (folder right-click) limits results to a folder and its subfolders, shown as a removable chip; with no query it lists the whole folder (`AppState.searchFolder`, cleared when leaving Search).

Settings (sidebar gear, title bar gear, Ctrl+,) opens as a window over the app, like Obsidian's: its own title bar and close button, the app dimmed behind, Esc or a click outside closes it (`AppState.settingsOpen`; `Section.settings` is never a page). Inside: categories and a settings search on the left, a card of rows on the right; in a small window the category list narrows and wide controls scroll sideways. A true second OS window would need Flutter multi-window (experimental).
- General: screen to open on launch. Appearance: colour theme (Grey, Midnight, Slate, Ember, Daylight; previews as small tiles), accent colour (any swatch or the wheel, or Theme default), reading text size (scales note text, not the interface), Reset layout. Keywords: every keyword with its note count and a colour button. Files and vault: location, Open folder, counts, what each file is. Hotkeys. About. Changes apply and save at once.

Shortcuts: app-wide ones (Ctrl+N, K, G, comma, backslash, E) live in `ui/app_shortcuts.dart`, installed through `MaterialApp.builder` above the navigator. Registered on the shell they died whenever a text field gave focus back to the route scope (which sits above the shell). They are skipped while a dialog or the discard prompt is open.

Demo
- `--demo` opens a separate Calculus 1 vault (3 sources, 6 literature, 6 permanent notes with reasoned links, 5 inbox items, coloured exam keywords). The real vault is untouched; delete `Documents/Zettel Demo` to reset it.

Folders
- Folders page (sidebar): breadcrumb, subfolders with note counts, notes in the folder; New folder (a name or a path like Calculus/Limits), Rename or move, Delete (notes move up a level, never deleted). Right-click a folder: Open, New folder in here, Search in folder, Show in system explorer, Rename or move, Delete folder. Folder button in a note's header moves it ("No folder", any folder, New folder...); the header says which folder it is in. Names that cannot exist on disk are refused with the reason.

AI vault (sidebar)
- Separate from the notes and free of the method rules: short entries (Knowledge, Rule, About me, Project, Reference) with a required one-line "when to use" hook, tags, Markdown body, and image/PDF/video attachments that each need a text summary (PDFs can list the pages worth opening; video summary is all Claude gets). Edit and delete freely; saving counts as a check; entries unchecked for 90 days are marked stale.
- Written for Claude to `<vault>/AI/`: `INDEX.md` (one line per entry, grouped by folder with "No folder" last, read first; token estimate shown, budget 2,000), `entries/<folder>/*.md`, `inbox/` where Claude writes suggestions that appear in the app to accept or discard (handled files move to `inbox/done/`). Link paths are percent-encoded because folder names may hold spaces.
- Folders: "/"-separated paths with the same naming rules as note folders (`Vault.normaliseFolder`), kept in `AiVault` so empty ones exist. The list groups entries under folder headers (rename or move, delete moves entries up a level); search shows a flat list. The folder pill beside the kind pill moves an entry at once (a new entry moves on first save). Suggestions may name a `folder`.
- Links: "Related entries" under Attachments, "Link an entry" picks one with an optional reason (e.g. a key feature and the method it implements). Stored one way on the entry (`AiEntry.links`); "Linked from" is the reverse lookup, never stored. Exported as a `## Related` list that Claude follows only when it helps; deleting an entry removes links to it; split parts link to their parent ("part of"). Suggestions may list `related` titles, linked on accept when they match.
- Tags work like note keywords: chips with a colour dot (preset or wheel), click to filter the list (`#tag`, also in search), x to remove. Entries take their first coloured tag's colour, else their kind's (Knowledge blue, Rule amber, About me pink, Project green, Reference teal).
- Graph (button in the AI vault header, or the Notes | AI vault switch on the Graph page): entries joined through small tag nodes and directly by their links; click an entry to open it, a tag to filter.
- Body edits in the Live editor (formatted as you type, Source tab for raw Markdown) with the formatting and Math toolbar; Figure and PDF are left out because files belong in Attachments with a summary. Under "when to use", a live preview of the exact INDEX.md line Claude reads. Pasted Windows line endings are normalised (they broke heading detection).
- Polish: sticky Save bar, token cost in amber over 1,000 and red over 3,000, a hint when "when to use" is a bare name, Split by headings (one entry per "## " section, first sentence as the hook; the original keeps its intro and a list). The vault's mark is a neutral sparkle: the Claude logo is Anthropic's trademark and is not used.
- Settings > AI vault: folder, index size, Install skill (writes the Claude Code skill after confirmation; use as `/zettel-vault <question>`) or copy its text.

Storage
- Markdown copy in `<vault>/Notes/`: every note as a .md file in the app's folders (empty folders too), updated after every save; front matter, figures, PDFs and links work in Obsidian or Typora. One-way. Your own files in Notes/ are never touched; one in the way of an export file is skipped with a notice.
- Vault folder can be changed in Settings > Files and vault: switch to a folder holding a vault, or move (copy) the vault into an empty folder; the old copy stays. Remembered between runs; a missing folder (unplugged drive) opens the default with a notice.
- Auto-save after every change to `Documents/Zettel/vault.json` (open JSON format), atomic write, previous version in `vault.json.bak`; attachments in `files/`.
- Unreadable vault file: error screen, file left untouched. Failed save: banner, no crash.

Layout
- Five colour themes, Grey (dark) by default, one light (Daylight); serif for reading and writing, sans for the interface. Theme and accent are per vault (settings.json) and apply at once without losing open notes or typed text. The native fallback title bar (only when the custom one fails) stays Grey. Dropdown menus use a global `menuTheme` (raised grey, no surface tint, which had turned them yellow) and open 6px below their button. Custom title bar on Windows, like VSCodium's: drag to move, double-click to maximise; centred "note - vault - Zettel" with a dot while there is unsaved text; toggles for sidebar, list pane (hides the list beside an open note) and Graph; app-drawn minimise, maximise (Windows 11 snap layouts) and close (asks first if there is unsaved text). Elsewhere, and if the window library fails, the native bar stays, forced dark in the sidebar grey (caption colour needs Windows 11).
- Full pages (Capture, Graph, Drafts) keep the wide middle; an open note sits in a resizable pane to their right instead of squeezing them into the list column. List pages (Inbox, Sources, Literature, Permanent, Folders, Search) show list then note.
- Narrow panes adapt instead of squeezing: toolbars stay one line (icons only below 520px, scroll sideways if needed), page-header buttons move under the title below 340px, list rows put date and actions under the text below 300px, the source PDF row puts its buttons on their own line below 460px, the note pane uses smaller margins and title below 620px, Capture stacks Live/Source over the toolbar below 560px. List previews and untitled labels show plain text with math in a short readable form (`plainPreview`, `plainTex`).
- Drag to resize sidebar, list and editor/preview split; double-click a seam to reset; the sidebar folds to icons when dragged narrow or with Ctrl+.

Not built yet: Draft builder (reassemble), PDF highlights or annotations, pasting or dragging images in, sync, iOS, Folgezettel ids, resurfacing forgotten notes, custom title bar on Linux (Windows only so far).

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

Current state: steps 1-4 and keyword search are done. Capture, inbox (promote or discard), sources (add source, PDF, write literature note), notes, search (`#word` searches keywords) all work; Drafts is a placeholder. Promote (`ui/note/promote_view.dart`) replaces the note pane body: original beside a blank rewrite (nothing copied across, on purpose), `LinkPicker` below, Save disabled with a stated reason until the body is written and there is at least one link with a reason. `LinkPicker` (`ui/note/link_picker.dart`) is shared with the "Add link" dialog and `NoteLinkDialog`; it offers every note type as a target. Keywords are edited inline on every note (`ui/note/keyword_editor.dart`); clicking a chip searches `#keyword`. Favourites, recent, pane sizes, graph filters, reading size and start section live in `AppState` and are saved to `settings.json` (see Persistence). All graphs use `ForceGraph` in `ui/note/graph.dart` (generic `GraphItem` nodes and `GraphLink` pairs, `onOpen` callback); `NoteGraph` adapts notes to it and `ui/note/ai_graph.dart` adapts AI vault entries and tags. Note graphs: a hand-rolled force-directed `CustomPainter` (no package): `LocalGraph` feeds it the open note's 1- or 2-link neighbourhood, `GraphPage` the filtered whole vault with zoom and pan on. In the Graph section the shell lays out sidebar, graph, then the open note at `graphPaneWidth`. Pane sizes (sidebar, list, editor/preview split) live in `AppState` and change by dragging `ResizeHandle` seams, overlaid via `Stack` so they take no layout space; the note pane keeps a 380px minimum; dragging the sidebar below 130px folds it to icons.

Markdown: note bodies are Markdown. Fleeting, literature and permanent notes can be edited in place via `Vault.editNote` (reference notes cannot; fleeting notes never get a title); promotion still always creates a new note. `[[...]]` in a body is plain text and never creates a `Link`: links only come from the link picker, with a reason. Inline note links (`[text](note:id)`, `core/note_links.dart`) are clickable but are placed only through the toolbar's `NoteLinkDialog`. From a note it reuses an existing `Link` or creates one with a reason first. From Capture they are drafts with no `Link`; `PromoteView` pre-fills its `LinkPicker` from the source's links and `noteLinkIds(source.body)`, so a draft still gets its reason at promotion. The body syntax itself never creates or removes a `Link`, so deleting the text leaves the link in place. `AppState.openLink` routes `note:` targets to `open`; `buildMarkdownExport` rewrites them to relative .md paths. Editor is `lib/ui/note/note_editor.dart` (source editing, toolbar, live preview side by side at 760px or wider, stacked below that); rendering is `lib/ui/note/markdown.dart` via `flutter_markdown_plus` (approved dependency). That package still imports the SDK's deprecated `package:flutter/material.dart`, a separate copy of Material that cannot see the `material_ui` theme, so `MarkdownView` wraps it in that library's own dark `Theme` plus a full style sheet, and uses `material_ui`'s `SelectionArea` instead of the package's `selectable` mode. Check this when upgrading Flutter or the package. `NoteLabel.label` strips Markdown for list and sidebar titles.

Live editor (`ui/note/live_editor.dart`, used on Capture): the text controller holds the whole Markdown and stays the source of truth; `splitBlocks`/`joinBlocks` turn it into paragraphs (blank-line separated, an image-only line is always its own paragraph, code fences never split). Inactive paragraphs render through `MarkdownView(selectable: false)` so a click means edit; the active one is a `TextField` with `MarkdownSyntaxController`, which only styles spans and never changes the text, so cursor and selection stay exact. The toolbar takes an `EditTarget` callback so it acts on the active paragraph. Known limits: undo history is per paragraph, and Up/Down use logical lines (not wrapped ones). Used on Capture and, through `MarkdownWriter`, in the note editor, Promote and the literature dialog.

Math: `ui/note/math.dart` adds `InlineMathSyntax` and `BlockMathSyntax` to `MarkdownView` and draws with `flutter_math_fork` (approved, Apache-2.0, plain Dart, offline). That package imports the deprecated Material copy, so colours are passed explicitly. Pinned: `flutter_math_fork` 0.7.4, and its fresh transitive `flutter_svg` 2.4.0, `vector_graphics_compiler` 1.3.6, `cli_util` 0.6.0 (newer were under two weeks old); `markdown` 7.3.1 is listed directly because math.dart extends its parser.

AI vault: `core/ai_vault.dart` (`AiVault`, `AiEntry`, `AiProposal`) is stored in `ai_vault.json` (lenient load: unreadable means empty, never blocks startup) and exported by `core/ai_export.dart` through the same `MarkdownMirror` (root `AI`). `AppState.ai` saves and exports on every change; `refreshProposals` reads `AI/inbox/`. Design goal is low token use: only the index is read up front, entries are short, attachments carry summaries.

Images and file links: the shared `MarkdownToolbar` (`ui/note/markdown_tools.dart`, used by the editor and Capture) has Figure and PDF. Figure inserts `![name](files/x.png "Caption")` via `imageMarkdown` as its own paragraph (`insertBlock` adds blank lines around it, or Markdown would put the image inside the neighbouring sentence); `MarkdownView` also runs `isolateImages` so older notes with an image line between text lines render it as a block; the caption is the Markdown image title, shown in italics under the image, so older images without a title show no caption. PDF inserts `[PDF: name.pdf](files/name.pdf)` via `fileLinkMarkdown`; `MarkdownView.onOpen` opens clicked links (web, file URI or vault-relative) through `FileActions.open`. A PDF in a note body is only a link: a source's own PDF still belongs on its reference note (`attachPdf`). Paths go through `Uri.file` because raw Windows paths like `C:\x.png` break the Markdown parser. `NoteImage` in `ui/note/markdown.dart` replaces the package's image builder, which renders nothing for a missing file; ours shows "Image not found". Picked images are copied into the vault (`AppState.importFile`) and inserted with a vault-relative path; images inserted before persistence keep their absolute file URI. Paste-from-clipboard and drag-and-drop are not built (both need a new package; ask first).

Source PDFs: a reference note can hold one PDF (`Vault.attachPdf`/`detachPdf`; reference notes only, `.pdf` only). Sources has an "Add source" dialog (PDF optional, title from file name, citation key suggested from author surname + year). The PDF is copied into the vault's `files/` folder. The in-app reader (`ui/pdf_reader.dart`) uses `pdfrx` (approved) pinned to 2.12.1, which already uses `material_ui` (no theme wrapper); its fresh transitive packages are pinned too (`pdfrx_engine` 0.9.2, `pdfium_flutter`/`pdfium_dart` 0.4.2, `jni` 1.1.2, `jni_flutter` 1.0.4+1) because newer ones were under two weeks old. Move to pdfrx 3.x after 3 December 2026 and drop those pins. PDFium binaries are fetched by the plugin during the Windows build. Widget tests never construct `PdfViewer` (no PDFium in the test VM): the reader shows "PDF not found" for paths that do not exist, which is what tests use. `file_selector` (approved) is a native plugin, so Windows builds need Developer Mode on (`start ms-settings:developers`); `flutter test` and `flutter analyze` work without it.

Title bar: `window_manager` (approved) pinned to exactly 0.7.0, with its native core `nativeapi`, `nativeapi_flutter` and `cnativeapi` pinned to 0.6.1, because newer versions were under two weeks old. Move to window_manager 0.7.1 / nativeapi 0.6.2 after 6 December 2026. 0.7 is built on nativeapi, a C++ library compiled during the build through native-assets hooks (uses the Visual Studio toolchain); there is no plugin code in the Windows runner. `main.dart` hides the native bar (`TitleBarStyle.hidden`) on Windows only and sets `AppState.customTitleBar`; the shell shows `TitleBar` only when that is true, so tests and other platforms keep the plain layout. Native calls throw in widget tests (no native library), so `TitleBar` wraps them; tests cover title, unsaved dot, toggles and the guarded close, not dragging or snap layouts. Not yet run on a real build (Developer Mode was off): check resize edges, drag, double-click maximise and snap layouts on first run.

Colour themes: `ui/theme.dart` holds `AppTheme` presets and `Palette`, whose colours are getters on the active theme (as are `TextStyles`). So never put `Palette` or `TextStyles` in a `const` expression, a default parameter, or a cached top-level/static `final`: the analyser catches the first two, not the last. Anything that caches drawn colours keys on `Palette.version` (graph labels, the Markdown style sheet). `AppState` keeps only `themeId` and `accent` (no UI imports); `ZettelApp` applies them to `Palette` and, on a change, marks every element for rebuild so const widgets pick up the new colours. Error and warning colours are `Palette.danger` and `Palette.warning`; washes (`hover`, `selected`) flip between white and black by brightness; text on an accent fill uses `Palette.onAccent`.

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
- `test/ui/layout_sweep_test.dart` renders every section at the minimum window (900x600) and 1280x800, sidebar open and folded, list and side panes at their narrowest, with and without an open note, in every note mode and overlay; it fails on any overflow or any word split across lines. Add new screens and modes to it. Single-line labels need `maxLines: 1` with the ellipsis, or they wrap instead of truncating.

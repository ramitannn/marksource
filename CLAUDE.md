# Zettel app

A cross-platform Zettelkasten note app built with Flutter and Dart. Targets: Windows, Linux and iOS (Android and web are out of scope).

## The method (non-negotiable rules)

The app enforces the Zettelkasten workflow. Without these rules it is just a notes app.

Pipeline: fleeting -> literature (cites a reference) -> permanent -> keywords/index -> reassemble into writing.

- **Fleeting notes**: instant capture, body + timestamp only, zero required fields. Temporary; processed via an inbox (oldest first) where each is deleted or promoted.
- **Reference notes**: bibliographic record only (author, title, year, source type, page/URL, citation key). No interpretation. One source = one reference note; check for duplicates before creating.
- **Literature notes**: short, in the user's own words, tied to one source. Must not be saveable without a link to a reference note (provenance).
- **Permanent notes**: one idea per note, full sentences, standalone. Promotion creates a NEW note (never edits the original), links back to its source note ("derived from"), and requires at least one link to an existing note with a reason. Save is blocked until a link exists.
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
  main.dart            app entry, seeds demo vault
  app_state.dart       ChangeNotifier around Vault + view state (section, open note, edit mode, pane sizes)
  core/                pure Dart: no Flutter or material_ui imports, ever
    vault.dart         Note, Link, Citation, Vault (all method rules)
    demo_data.dart     sample notes until persistence lands
  platform/
    files.dart         FileActions: PDF picker (file_selector), open in system app; faked in tests
  ui/
    theme.dart         Palette, TextStyles, buildTheme
    format.dart        note labels (Markdown stripped), type icons/names, dates
    shell.dart         desktop layout, global shortcuts, resize seams
    sidebar.dart
    pages/             one file per section page (capture, list/inbox/sources/notes, search, placeholder)
    note/              note pane, Markdown editor and renderer, local graph
    widgets/           shared pieces (page header, empty message, resize handle)
test/core/             Vault rules (no widgets)
test/ui/               widget tests
bin/try_vault.dart     headless smoke run of core/
```

Imports use `package:zettel_app/...`, not relative paths.

## Architecture

Two collections are the whole data model:

- `Note`: id (stable, timestamp-based, never changes), type (`NoteType` enum: fleeting, literature, reference, permanent), title, body, keywords, created.
- `Link`: fromId, toId, reason. Stored separately from notes. Backlinks are a reverse lookup on links, never stored twice.

`Vault` is the single "brain": it owns both lists and every action (capture, inbox, addReference, addLiterature, promote, addKeywords, search, backlinks, gather for reassembly). All method rules are enforced in `Vault`, not in widgets. Screens call `Vault`; they never mutate data directly. Keep `Vault` pure Dart (no Flutter imports) so it can be checked with `dart run` and tested without a widget harness.

State: `Vault` emits on a plain Dart `Stream<void> changes` after every successful action. The UI layer wraps that in a `ChangeNotifier` so screens rebuild; `Vault` itself never imports Flutter.

Rule enforcement: a rule violation throws `VaultRuleError`. Internal link reasons `Vault.reasonCites` (literature -> reference) and `Vault.reasonDerivedFrom` (permanent -> source) carry meaning: the inbox treats a fleeting note with a derived-from backlink as processed, and `literatureFor` relies on cites links. Reference notes hold their bibliographic fields in `Note.citation`; duplicates are detected by citation key.

Persistence (initial): serialise both lists to one JSON file per vault, write on change, load on launch. Sync across devices is undecided and must be agreed before storage gets more complex (iOS cannot share a plain folder like desktop).

Core lookups the app must answer: outgoing links, backlinks, notes by keyword, full-text search, unprocessed fleeting notes.

## Screens (planned)

Capture (default/first screen), Inbox, Source (reference + its literature notes), Promote (original vs rewrite side by side, link picker with reason field, save disabled until a link exists), Note view (body, links, backlinks, all tappable), Draft builder (reorderable list + export).

## Market gaps (product context)

What existing apps get wrong, and therefore what this app is for. Use these to judge feature requests and design trade-offs.

- **No opinionated workflow.** Obsidian and Logseq are blank canvases; users tweak plugins instead of writing, and nothing stops the inbox becoming a graveyard. This app enforces the pipeline above and keeps the inbox in front of the user.
- **Poor Folgezettel support.** Luhmann used alphanumeric branching ids (1, 1a, 1a1) to fix trains of thought; modern apps only offer flat wiki-links and tags, so users hack numbering by hand. Not yet in the data model: `Note.id` is timestamp-based and links are flat. Adding branching is an open design decision; raise it before implementing.
- **Lock-in versus sync friction.** Cloud apps (Notion, Roam, Bear) trap notes in proprietary formats that break links on export; local plain-text apps (Obsidian, The Archive) need paid add-ons or workarounds for mobile sync. Keep storage in an open, documented format with links that survive export, and treat the sync decision accordingly.
- **Graph views fail at scale.** They become unreadable past a few thousand notes. Do not build a global graph; retrieval runs on backlinks, keywords and 1-2 hop gathering. A local neighbourhood view of the open note is the most that is justified.
- **Capture-to-synthesis friction.** Apps make clipping effortless but do little to turn material into original thought, and few resurface forgotten notes. The Promote screen addresses the first half; resurfacing old or weakly linked notes is a candidate feature, not yet planned.
- **Weak mobile experience.** The method relies on deep reading, side-by-side reference and keyboard linking, so mobile companions feel like stripped-down editors. On iOS, prioritise fast capture and inbox processing; keep heavy linking work desktop-first without making it impossible on phone.

## Build order

1. `Note`, `Link`, `Vault` in `lib/core/vault.dart`, tested headless via `bin/try_vault.dart`. (Done)
2. Capture screen + Inbox.
3. Note view with links and backlinks.
4. Reference and literature notes, then Promote screen.
5. Keyword search, then Draft builder.
6. JSON persistence, then sync decision.

Current state: step 1 is done. The desktop shell works: capture, inbox (with discard), sources, notes and search; Drafts is a placeholder; Promote is not built. Favourites and recent are UI-only state in `AppState`, not persisted. The local graph (`ui/note/local_graph.dart`) is a hand-rolled force-directed `CustomPainter` of the open note's 1- or 2-link neighbourhood, no package. Pane sizes (sidebar, list, editor/preview split) live in `AppState` and change by dragging `ResizeHandle` seams, overlaid via `Stack` so they take no layout space; the note pane keeps a 380px minimum; dragging the sidebar below 130px folds it to icons. Nothing is persisted yet.

Markdown: note bodies are Markdown. Fleeting, literature and permanent notes can be edited in place via `Vault.editNote` (reference notes cannot; fleeting notes never get a title); promotion still always creates a new note. `[[...]]` in a body is plain text and never creates a `Link`: links only come from the link picker, with a reason. Editor is `lib/ui/note/note_editor.dart` (source editing, toolbar, live preview side by side at 760px or wider, stacked below that); rendering is `lib/ui/note/markdown.dart` via `flutter_markdown_plus` (approved dependency). That package still imports the SDK's deprecated `package:flutter/material.dart`, a separate copy of Material that cannot see the `material_ui` theme, so `MarkdownView` wraps it in that library's own dark `Theme` plus a full style sheet, and uses `material_ui`'s `SelectionArea` instead of the package's `selectable` mode. Check this when upgrading Flutter or the package. `NoteLabel.label` strips Markdown for list and sidebar titles.

Images: the editor's image button inserts `![name](file:///...)` via `imageMarkdown` (file URIs, because raw Windows paths like `C:\x.png` break the Markdown parser). `NoteImage` in `ui/note/markdown.dart` replaces the package's image builder, which renders nothing for a missing file; ours shows "Image not found". Images are referenced in place, not copied. Paste-from-clipboard and drag-and-drop are deferred until persistence gives the vault a folder to store them in (both need a new package; ask first).

Source PDFs: a reference note can hold one PDF (`Vault.attachPdf`/`detachPdf`; reference notes only, `.pdf` only). Sources has an "Add source" dialog (PDF optional, title from file name, citation key suggested from author surname + year). For now only the original file's path is stored and PDFs open in the system's default app; at persistence (step 6) the file should be copied into the vault folder. In-app viewing is planned with `pdfrx` 3.x (uses `material_ui`, so no theme workaround), deferred until 3.0.3 is at least two weeks old (about 6 December 2026); do not add it before then without asking. `file_selector` (approved) is a native plugin, so Windows builds need Developer Mode on (`start ms-settings:developers`); `flutter test` and `flutter analyze` work without it.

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

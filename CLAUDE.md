# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Marksource

Marksource (formerly Zettel) is a Zettelkasten note app in Flutter and Dart. Windows only for now; Android is set aside (December 2026), then Linux and iOS; web is out of scope.

Read before changing things:
- [docs/HANDOFF.md](docs/HANDOFF.md): where the work stands and what is next.
- [docs/features/](docs/features/README.md): what each feature does and how it is built, one file per area. Read the area's file before changing a feature.
- [docs/architecture.md](docs/architecture.md): code layout, data model, persistence detail, naming history, market gaps, Android blockers, environment.

## The method (non-negotiable)

Pipeline: fleeting -> literature (cites a reference) -> permanent -> keywords -> reassemble into writing. Without these rules it is just a notes app.

- **Fleeting**: body + timestamp, nothing required. Processed in the inbox (oldest first): deleted or promoted.
- **Reference**: bibliographic record only, no interpretation. One source, one note; duplicates caught by citation key.
- **Literature**: short, own words, one source. Cannot save without a link to its reference note.
- **Permanent**: one standalone idea. Promotion creates a NEW note linked "derived from" its source, and needs at least one reasoned link to an existing note. Only exception: the very first permanent note when nothing linkable exists (`Vault.hasLinkTargets`; fleeting notes do not count).
- **Links**: any type to any type, always with a reason. Linking a fleeting note does not clear it from the inbox; only promotion does.
- **Deleting**: any type, after a confirmation that counts links, flags permanent notes and warns when literature loses its source. Deleting a permanent note returns its fleeting source to the inbox.
- **Keywords**: for retrieval ("when would I want to find this?"), not topic labels.

Friction at promote is a feature. Do not simplify it away. Push back on any change that weakens these rules.

Claude (the `/ms` skill, through `Capture/`) may add fleeting and reference notes directly; literature and permanent notes only as drafts the owner saves in the app. Edits, moves and deletes of existing notes need the owner's OK in chat; the old version is kept as `Capture/done/<file>.previous.md`.

## Commands

Run from the repo root. Flutter is at `C:\Users\ralph\flutter\bin` (add it to PATH in Git Bash if `flutter` is not found).

- Run: `flutter run -d windows`; demo vault: add `--dart-entrypoint-args=--demo`
- Build: `flutter build windows` (needs Windows Developer Mode for the native plugins; fails with LNK1104 while Marksource.exe is running, so quit it from the tray first)
- Test: `flutter test`; one file: `flutter test test/core/vault_test.dart`; by name: `flutter test --plain-name "promote"`. Not `dart test` (no `package:test`).
- Analyse: `flutter analyze`; format: `dart format lib test bin`
- CLI (own package, no deps, so no build hooks): `dart tool/ms_cli/bin/ms.dart add|find ...`. Keep it free of `package:marksource` imports, or the hooks come back.
- Headless core check: `dart run bin/try_vault.dart`; large slipbox for speed: `dart run bin/stress_vault.dart [notes]`
- Windows icon from the in-app mark: `flutter test tool/app_icon_test.dart` (kept out of `test/` so it never runs by accident)

## Architecture in brief

- `lib/core/` is pure Dart, never Flutter. `Vault` (`core/vault.dart`) owns notes and links and enforces every method rule, throwing `VaultRuleError`. Screens call `Vault`; they never mutate data.
- Data model: `Note` (stable timestamp id, `NoteType`, title, body, keywords, optional colour and folder) and `Link` (from, to, reason), stored apart; `Outline` (a draft: permanent notes in order, with bridge lines) points at notes and never changes them. Backlinks are a lookup, never stored. The reasons `Vault.reasonCites` and `Vault.reasonDerivedFrom` carry meaning.
- `AppState` wraps `Vault.changes` in a `ChangeNotifier`, holds view state as plain values, and saves after every action (atomic, `vault.json.bak`, one save per event-loop turn).
- A slipbox is a folder: `vault.json` (master), `files/`, `settings.json`, `ai_vault.json`, `Capture/` (drops from Claude), `AI/` (AI slipbox export), `Notes/` (one-way Markdown copy, written on a background isolate) and `Writing/` (drafts exported from the Drafts page, never overwritten).
- `platform/` holds file access; `ui/` has one folder per feature (`capture`, `notes`, `references`, `folders`, `search`, `graph`, `drafts`, `ai_slipbox`, `settings`) plus `shell` (window frame), `theme`, `editor` and `shared`.
- Only `windows/` is a platform folder; the others were removed while unused (regenerate with `flutter create --platforms=<name> .`).

Persistence rules:
- Bump vault.json `version` on breaking changes and keep loading old versions.
- Call `AppState.flushSaves` before reading files on disk (backup, copy, switch).
- A file that fails to load is never overwritten; a failed save shows a banner, never a crash.
- `MarkdownMirror` only touches files listed in `Notes/.marksource-export.json`.
- Keep `buildMarkdownExport` linear: no per-note link scans, no `RegExp` in loops.
- `--demo` never touches a real slipbox.
- Sync is undecided: agree it before storage gets more complex.

Naming: the interface says "slipbox" (code: vault), "reference note" (code: source) and "AI slipbox" (code: `AiVault`). Keep the code names. "Zettel" survives only in file format ids and legacy migration paths.

## Gotchas

- Import widgets from `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`. `flutter_markdown_plus` and `flutter_math_fork` use the old Material copy, so `MarkdownView` themes them itself.
- `Palette` and `TextStyles` are theme getters: never in `const`, default parameters or cached statics. Cached colours key on `Palette.version`. Monospace is `TextStyles.mono`.
- A component's own `textStyle` (button, segment, menu) replaces the text theme and drops the font: start it from `TextStyles.ui` (`.copyWith(...)`), never a bare `TextStyle`.
- Style with the tokens in `ui/theme/theme.dart` (`TextSize`, `Radii`, `Palette.line`, `Palette.scrim`), never literals; component defaults live in `buildTheme`.
- Body text never creates a `Link`. `[[...]]` is plain text; `[text](note:id)` is placed only through `NoteLinkDialog`, which makes the reasoned link first.
- Live editor: the controller holds the whole Markdown. Paragraph fields share one `FocusNode`, and `_activate` must unfocus before moving, or typing goes nowhere. Widget tests do not catch this.
- Never bind a key directly: use `HotkeyAction`/`Hotkeys`; app-wide bindings live in `ui/shell/app_shortcuts.dart`.
- Native calls (`window_manager`, `nativeapi`, tray) throw in tests, so guard them. Tests never build `PdfViewer`.
- Markdown file paths go through `Uri.file`. A figure is its own paragraph (`insertBlock`).
- Dependencies are pinned to versions at least two weeks old, transitive ones too. Add none without approval.
- Single-line labels need `maxLines: 1`, or the layout sweep fails.
- Animation durations go through `motion(context, ms)` (`ui/theme/theme.dart`), which is zero when Settings > Display > Animations is off; never a bare `Duration` on an implicit animation.
- The AI slipbox's icon is the app's own `AiMark` (`ui/theme/ai_mark.dart`); in `IconData` slots pass `aiSlipboxIcon` and draw with `sectionGlyph`. Never use the Claude logo (Anthropic's trademark).
- The interface is minimal and macOS-like by user decision: list rows are one line (preview in a tooltip), no pills or chips where plain text works; sidebar rows carry an accent icon; Settings groups are inset cards (`_Card`); soft radii from `Radii`; system font Segoe UI Variable (`Fonts.systemInterface`; Apple's SF may not be bundled). Match it in new screens.

## Conventions

- Branches: `main` and `release/1.3.0` (kept identical until 1.3.0 ships). The version stays 1.3.0 until the owner says otherwise; never bump it unasked.
- README images live in `docs/assets/`; keep the version badge in step with `pubspec.yaml`.

- British English, sentence-case headings, no emojis anywhere.
- Before adding a package, API or service, present options with a recommendation and wait for approval.
- Update the area's file in docs/features/ in the same change as a feature. Cross-cutting rules go here under Gotchas.
- `test/ui/layout_sweep_test.dart` renders every section at 900x600 and 1280x800 in every mode and fails on overflow or split words. Add new screens and modes to it.
- Imports use `package:marksource/...`.

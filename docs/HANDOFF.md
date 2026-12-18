# Handoff

Where the work stands, for whoever picks it up next. Last updated 18 December 2026. Update this file at the end of a working session; keep it short and delete what is done.

## State

Version 1.3.0 (`pubspec.yaml`, `lib/version.dart`). Tests (302) pass, `flutter analyze` is clean, and the release build succeeds. Everything below is committed on `main` (18 December 2026).

Earlier commits this session:
1. **One `/ms` skill** replaces the seven `/marksource*` commands: `/ms <question>` answers; `add`, `remember`, `link`, `tidy` and `explain` are modes chosen by the first word. One folder, `~/.claude/skills/ms/`: `SKILL.md` (router and ask mode) plus one file per mode. Claude asks in chat before writing. `add` carries a note-writing guide (`craftGuide`: claim titles for permanent notes, first line as label for literature and fleeting, skeletons; from Ahrens, zettelkasten.de, Matuschak). `remember` and `AI/inbox/README.md` carry rules for entries read cold in few tokens (answer first, subject named in full, only what Claude cannot know, dense bullets, rules with Why/How to apply). Code: `lib/core/ai_export.dart`, `lib/platform/claude_skill.dart`.
2. **Minimal UI** (user decisions from supplied mockups): Paper default theme and Ink (dark, one tone, amber accent); sidebar with search box and plain text sections in two groups (Capture, Inbox, Drafts; then the library), even weight, Recent without icons, footer with save state; quiet note pane with a right rail on wide panes; Capture capped and centred, quiet Save button over a faint hairline; boxes, pills and outlines removed across pages; Folders page with quiet headings and Fleeting folded at start; keyword chips centred.
3. **Docs**: CLAUDE.md cut down, detail in [architecture.md](architecture.md).

Latest commits:
4. **Drafts page (the reassemble step)**: an `Outline` in vault.json (optional `outlines` list, format version unchanged) holds permanent notes in order with bridge lines; it never changes notes. Start from a permanent note, add the permanent notes linked to the draft (with their reasons) or any permanent note, drag to reorder, Copy Markdown or Export to `Writing/` (never over an existing file). Export: title, bridges, note titles as headings, note links as plain text, `files/` paths fixed, Sources from the references behind the notes. Code: `lib/core/vault.dart` (Outline), `lib/core/draft_export.dart`, `lib/ui/drafts/drafts_page.dart`, `VaultStore.exportDraft`, `AppState.exportOutline`. An older build would drop drafts if it saved the slipbox.
5. **UI polish**: one-line rows on every list page except Search (preview as tooltip, dot for the note's colour, Promote and Discard on hover in the Inbox) and in the AI slipbox list; Settings > Display > Animations (off: `MediaQuery.disableAnimations` app-wide plus `motion()` for the app's fades; Flutter's dialog and tooltip fades follow only the Windows setting); the AI slipbox's own icon `AiMark` (a note slip with a spark), replacing the sparkle; a minimal About page (no chips or box, guide only under General).

Uncommitted work (18 December 2026, later):
6. **CLI** `tool/ms_cli/` (`ms add`, `ms find`): its own package with no dependencies, so no build hooks; writes drops to `Capture/`. Settings > Slipbox > Command line lists it. `ms.cmd` in `%USERPROFILE%\bin` (on the user's PATH, outside the repo) runs it with the SDK's `dart.exe`.
7. **Watcher fix**: the Capture and AI inbox watchers now see a temp file renamed to `.md` (Windows reports a move), so CLI notes show live.
8. **Daily automatic backup** on slipbox open, newest 7 kept (`VaultStore.autoBackup`).
9. **Dependency pins**: pdfrx 3.2.0 (pdfrx_engine 0.10.0, pdfium 0.4.4), window_manager 0.7.2, nativeapi 0.6.3. The jni pins stay: pdfrx 3.x reaches jni through path_provider_android. pdfrx 3 removed `margin`; the reader uses `SequentialPagesLayout(margin: 16, spacing: 16)` to look as before.
10. **macOS-like restyle** (user decision, 18 December 2026; first pass: tokens, sidebar, Settings): radii 6/8/12, Segoe UI Variable, 24 px bold page titles; Paper now neutral greys with a darker sidebar and system blue; sidebar rows with accent icons and a filled search field; Settings groups as inset cards. Ink keeps its colours. Other pages only picked up the tokens; a second pass could bring lists, dialogs and the note pane in line.
11. **Tidier repo** (branch `tidy-structure`): `lib/ui/` regrouped by feature (`capture`, `notes`, `references`, `folders`, `search`, `graph`, `drafts`, `ai_slipbox`, `settings`, plus `shell`, `theme`, `editor`, `shared`); `android/`, `ios/`, `linux/`, `macos/` and `web/` removed while unused; README rewritten with logo, badges and screenshot (`docs/assets/`). Fixed on the way: buttons with their own `textStyle` dropped the interface font (now `TextStyles.ui`).

## Not yet verified

- Nothing since the redesign was looked at in the running exe: only test renders, mostly in Ink. Look over Paper and the other themes, button labels, and dragging to reorder in a draft.
- `/ms` has not been tried in a live Claude Code session. The installed skill updates only after Settings > AI slipbox > Update and a Claude Code restart.

## Next

- A "needs links" view: permanent notes with one link or none, and notes nothing links to.
- Cut the `INDEX.md` header to two lines (read on every `/ms` question).
- Look at the PDF reader in the running exe after pdfrx 3 (page gaps, zoom, scroll thumb).
- The config and export-manifest migration is described as "1.4" while the app is 1.3.0. Either bump the version at release or correct the docs.
- Android is set aside for now (user decision, 18 December 2026). When it resumes: The Android SDK is not installed. Blockers are listed in [architecture.md](architecture.md) (Android).

## Decided against, for now

From a design critique of the Capture page (17 December):
- **Card frame around the editor:** clashes with the minimal restyle.
- **Word count:** nobody asked for it.
- **Bundling Inter or Geist:** the interface font is already sans and chosen in Settings, and a new font is a dependency.
- **Smaller placeholder:** it would make the line jump when typing starts.

# Handoff

Where the work stands, for whoever picks it up next. Last updated 18 December 2026. Update this file at the end of a working session; keep it short and delete what is done.

## State

Version 1.3.0 (`pubspec.yaml`, `lib/version.dart`). Tests (292) pass, `flutter analyze` is clean, and the release build succeeds. Committed on `main` on 18 December 2026 as three commits:

1. **One `/ms` skill** replaces the seven `/marksource*` commands: `/ms <question>` answers; `add`, `remember`, `link`, `tidy` and `explain` are modes chosen by the first word. One folder, `~/.claude/skills/ms/`: `SKILL.md` (router and ask mode) plus one file per mode. Claude asks in chat before writing. `add` carries a note-writing guide (`craftGuide`: claim titles for permanent notes, first line as label for literature and fleeting, skeletons); `remember` and `AI/inbox/README.md` carry rules for entries read cold in few tokens. Code: `lib/core/ai_export.dart`, `lib/platform/claude_skill.dart`.
2. **Minimal UI** (user decisions, 18 December, from mockups the user supplied): Paper default theme and Ink (dark, one tone); sidebar with search box, plain text sections in two groups (Capture, Inbox, Drafts; then the library), Recent without icons, footer with save state; quiet note pane with a right rail on wide panes; Capture capped and centred with a quiet Save button; boxes, pills and outlines removed across pages (start actions, Promote, inbox count, Settings groups); Folders page with one-line rows, quiet headings and Fleeting folded at start; keyword chips centred.
3. **Docs**: CLAUDE.md cut down, detail moved to [architecture.md](architecture.md), features.md updated, this file.

## Next

- Draft builder first: it finishes the method (see below).
- Automatic daily backup on launch, keeping 7 (reuses `backupFolder`).
- A "needs links" view: permanent notes with one link or none, and notes nothing links to.
- Cut the `INDEX.md` header to two lines (read on every `/ms` question).
- Dependency pins are overdue: pdfrx 3.x (eligible since 3 December; then drop the pdfium and jni pins), window_manager 0.7.1 and nativeapi 0.6.2 (since 6 December).
- The config and export-manifest migration is described as "1.4" while the app is 1.3.0. Either bump the version at release or correct the docs.
- Draft builder (reassemble) is still unbuilt: build order step 5.
- Android is the next major update. The Android SDK is not installed. Blockers are listed in [architecture.md](architecture.md) (Android).

## Decided against, for now

From a design critique of the Capture page (17 December):
- **Card frame around the editor:** clashes with the minimal restyle.
- **Word count:** nobody asked for it.
- **Bundling Inter or Geist:** the interface font is already sans and chosen in Settings, and a new font is a dependency.
- **Smaller placeholder:** it would make the line jump when typing starts.

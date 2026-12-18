# The Capture folder and the `ms` command line

Two ways for things outside the app to add to your notes.

The Capture folder (`<slipbox>/Capture/`) accepts Markdown files and applies each one through the same rules as the app. The `/ms` skill writes here, and so can any script or tool. Because the app does the applying, nothing that drops a file can skip the method: literature and permanent notes arrive only as drafts for you to finish and save.

The `ms` command line is a small program that adds a fleeting note or searches your notes from Command Prompt. It writes to the Capture folder too.

## Dropping a file into Capture

Using it:
- A Markdown file with no `action:` line becomes a fleeting note in the inbox. Front matter can set `keywords` and `folder`; `#tags` in the text become keywords too.
- The app applies a file within about a second while it runs, or at its next start.
- Handled files move to `Capture/done/`. Refused ones move to `Capture/failed/` with a `.reason.txt` beside them. A banner says what happened.
- The folder carries a `README.md` explaining every action. An older README the app wrote is refreshed; one you changed is left alone.

The actions:
- `reference`: a new reference note (author, `source_title` or `title`, year, `source_type`, `locator`, `citation_key`; without a key, surname + year from `suggestCitationKey`). A body is refused, since a reference holds no interpretation, and so is a citation key already in use.
- `promote`: a draft permanent note from a fleeting or literature note (`from:` its id), with a title, text and links under a closing `## Links` as `- <id>: reason`. Without `from:`, the text first goes into the inbox as its fleeting source.
- `literature`: a draft literature note on a reference (`reference:` its id or citation key).
- `organise` (`note: <id>`): move a note, add or remove keywords (`remove_keywords`), set its colour.
- `edit`: replace a note's text and/or title (fleeting notes have none; leaving the body out keeps the text), or a reference's details.
- `link`: link two notes with a reason. Empty reasons, the app's own wording and existing links are refused.
- `folder`: create (`to`), or rename and move (`from`, `to`).
- `delete` (`notes: [...]`): delete notes with their links, as the app's Delete does.

Drafts (promote and literature) are checked, then parked in `Capture/drafts/`. They show above the Inbox with Review and x. Review opens Promote or the literature dialog pre-filled, labelled "Claude's draft: make it yours, then save". Saving applies the draft's keywords and folder and files it in `done/`; Cancel keeps it.

Organise, edit and delete keep the note as it was, links both ways included, as `Capture/done/<file>.previous.md`, so a change can be undone by hand.

How it is built:
- `core/capture_drops.dart` (user decision, December 2026), applied through `Vault`, so every rule holds. The README text is `captureReadme`.
- Watched by `VaultRoot._watchCapture` while the app runs, imported at start by `AppState.importDrops`.
- Drafts are `NoteDraft`, listed by `AppState.noteDrafts` (`refreshDrafts`; a draft whose note is gone goes to `failed/`) and shown by `NoteDrafts` in `ui/capture/note_drafts.dart`. Review is `AppState.reviewDraft` (`reviewing`) or the literature dialog with `draft:`; saving is `finishNoteDraft`. Draft links are split out by `splitDraftLinks`.
- Reference edits go through `Vault.editCitation`, which keeps keys unique and the title in step with the source's.
- Snapshots are `noteSnapshot`, kept by `VaultStore.finishDrop`'s `previous`.

## The `ms` command line

Using it, from Command Prompt:

```bat
ms add "Rewriting forces understanding."
ms find washer
```

- `ms add` puts the text in the inbox as a fleeting note. It shows within about a second while the app is open, or at its next start.
- `ms find` lists the notes whose text contains the word, any case, as paths under `Notes/`. It prints nothing when nothing matches.
- It always works on the slipbox the app has open.
- Settings > Slipbox > Command line lists both commands with a copy button.

Setting it up: `ms.cmd` in a folder on your PATH runs the script with the Dart SDK's own `dart.exe`:

```bat
@"%USERPROFILE%\flutter\bin\cache\dart-sdk\bin\dart.exe" "%USERPROFILE%\Documents\marksource\tool\ms_cli\bin\ms.dart" %*
```

On the owner's machine this file is `%USERPROFILE%\bin\ms.cmd`, outside the repo.

How it is built:
- `tool/ms_cli/bin/ms.dart` (user decision, December 2026), its own package with no dependencies. Inside the app's package, `dart run` built the app's native hooks (pdfium, cnativeapi) first, taking minutes; on its own it starts in about a second. Flutter's `dart.bat` wrapper adds about 2.7 s, hence the SDK's `dart.exe`.
- It must never import `package:marksource`, or the hooks come back. So `slipboxDir` copies `AppConfig.vaultPath` and `VaultStore.defaultDir`, and `test/platform/ms_cli_test.dart` checks the two still agree.
- `add` writes to a temp name, then renames it to `.md`, so the app never reads half a file. It never writes `vault.json`.
- `find` reads the Markdown copy, so it can lag the app by a save.
- Windows reports that rename as a `FileSystemMoveEvent` whose `.md` name is only in `destination`. The Capture and AI inbox watchers check both names (`_touchesMd` in `ui/shell/vault_root.dart`), so CLI notes show live.

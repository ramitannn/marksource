# Drafts

The last step of the method: reassembling permanent notes into writing. A draft is an ordered outline of permanent notes with short bridge lines between them, which you then export as one Markdown document to finish elsewhere. It points at notes and never changes them, so the slipbox stays the source and a draft can be thrown away freely.

## Using it

- Drafts sits in the sidebar with Capture and Inbox.
- New draft asks for a starting permanent note (a searchable picker) and takes its title.
- On the left, the outline: each note's number, title and first two lines, a drag handle to reorder, and an x to take it out. Above each note is a bridge field ("Opening line" for the first).
- On the right (underneath when narrower than 760px): permanent notes linked to any note in the draft but not in it yet, each with its link reason and a + to append. Then Add any permanent note.
- Copy Markdown, or Export to `Writing/`, which never overwrites a file (it adds a number) and shows the file in Explorer.
- Deleting a note takes it out of every draft. Deleting a draft keeps its notes and any exported files.

## What the export contains

`# title`, then for each note its bridge line, `## note title` and the note's text. Note links become plain text, and `files/` paths are fixed to work from `Writing/`. It ends with `## Sources`: the references the notes link to, directly or through literature notes they link to or derive from.

## How it is built

- User decision, 18 December 2026: an outline that exports, stored in vault.json.
- A draft is an `Outline` in the vault (`core/vault.dart`): a title and permanent notes in order, each with an optional bridge line. Stored as an optional `outlines` list; the format version is unchanged, but an older build that saves the slipbox would drop drafts.
- Only permanent notes go in, once each (`Vault.addToOutline` refuses others).
- The page is `ui/drafts/drafts_page.dart`. Export is `AppState.exportOutline` and `VaultStore.exportDraft`. The Markdown is `buildDraftMarkdown` in `core/draft_export.dart`, with the sources from `draftSources`.

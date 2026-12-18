# The AI slipbox and `/ms`

Two things that connect Marksource to Claude Code.

The AI slipbox is a separate store of short entries written for Claude to read: facts, rules, projects and references it should know when working with you. It is free of the method rules, because these are not your thinking, just context.

`/ms` is a Claude Code skill the app installs. It lets Claude answer from your notes, add to them, propose links and tidy, always asking you in chat before it writes.

In the interface it is the "AI slipbox"; in the code it is `AiVault` (`ai_vault.json`, `Section.ai`, the `AI/` folder), kept so existing exports still work.

## Entries

Using it:
- Each entry has a kind (Knowledge, Rule, About me, Project, Reference), a required one-line "when to use" hook, tags, a Markdown body, and optional image, PDF or video attachments. Every attachment needs a text summary (a PDF can list the pages worth opening; for a video the summary is all Claude gets).
- Edit and delete freely. Saving counts as a check; entries unchecked for 90 days are marked stale.
- Rows are one line: a dot in the entry's colour, the title, attachment icons and a stale mark. The hook is the tooltip.
- Folders work like note folders: a tree, click to fold, right-click or "..." for New subfolder, Rename or move, Delete (entries move up a level), and drag an entry onto a folder or the "take out of folders" zone. The folder pill beside the kind pill moves an entry at once. Search shows a flat list.
- Related entries: Link an entry picks one with an optional reason. "Linked from" is the reverse. Deleting an entry removes links to it.
- Tags work like keywords: coloured chips, click to filter (`#tag`, also in search). An entry takes its first coloured tag's colour, else its kind's (Knowledge blue, Rule amber, About me pink, Project green, Reference teal).
- Graph (in the header, or the Notes | AI slipbox switch on the Graph page): entries joined through small tag nodes and by their links. Click an entry to open it, a tag to filter.
- Split by headings turns each `## ` section into its own entry, with its first sentence as the hook. The original keeps its intro and a list of the parts, which link back ("part of").

The editor:
- As quiet as the note editor: Live text that grows with the form, the `/` menu and bubble, and a "..." (`ai-more`) for Formula, Table, Math symbols and Source. No Figure, PDF or Link note, because files belong in Attachments with a summary and there are no notes to link.
- A word count turns amber over 1,000 tokens and red over 3,000 (`tokenColor`).
- The index card holds Title and When to use, with the exact `INDEX.md` line as a faint footer (`ai-index-preview`) and one amber line of advice only when the hook is weak (for example a bare name).
- A sticky Save bar; a new entry's button says "Add to AI slipbox". Pasted Windows line endings are normalised (they broke heading detection).

## What Claude reads

The app writes the AI slipbox to `<slipbox>/AI/`:
- `INDEX.md`: one line per entry, grouped by folder with "No folder" last. Claude reads it first. Its token estimate shows in the app, against a budget of 2,000.
- `entries/<folder>/*.md`: one file per entry, with `id:` in the front matter so Claude can name it, and a `## Related` list Claude follows only when useful.
- `inbox/`: where Claude writes suggestions and changes (below).

Link paths are percent-encoded, because folder names may hold spaces. The design goal is low token use: only the index is read up front, entries are short, and attachments carry summaries.

## Suggestions and changes from Claude

Files Claude writes to `AI/inbox/` come in two kinds:
- A file without an `action:` line is a suggestion. It shows in the app to accept or discard. A suggestion may name a `folder` and list `related` titles, which are linked on accept when they match.
- A file with an `action:` line changes an existing entry and is applied at once, like a Capture drop, since the command asked you in chat first. Actions: `organise` (`entry: <id>`, folder, tags added or removed with `remove_tags`, kind), `link` (`from`, `to`, optional reason), `edit` (title, `when_to_use` and/or the body; allowed on any entry, as entries are Claude's notes, not your own words), `folder` (`from`/`to` to rename or move, `to` alone to create), `delete` (`entries: [...]`, with their links).

Organise, edit and delete keep the entry as it was in `done/<file>.previous.md`. Handled files move to `AI/inbox/done/`, refused ones to `AI/inbox/failed/` with a `.reason.txt`, and a notice says what happened. `AI/inbox/README.md` documents all of this.

## Settings > AI slipbox

Claude Code first: the state of the installed skill and the one action that fixes it (Install, Update or Reinstall, confirmed), plus a copy-text icon. Then one row per command, in "AI slipbox commands" and "Notes commands", each with what it does and an example to try, with a copy button. Then the AI folder, with its entry count and index tokens.

Claude Code reads skills only when a session starts, so every message says to restart it. The skill points at one slipbox, so switching slipboxes shows Update.

## The `/ms` skill

One skill, `/ms`, in `~/.claude/skills/ms/` (user decision, December 2026). It replaced `/marksource` and six `/marksource-*` commands; an install removes those when the app wrote them (`legacySkillNames`).

The first word picks the mode:
- **(none) ask**: reads the AI slipbox index first, then the `Notes/` copy, ranking files by distinct terms matched, then answers with sources and gaps. Read-only.
- **add**: adds fleeting notes, reference notes, and drafts of literature and permanent notes, choosing the type from the request and checking for duplicates first. Drafts are never saved by Claude; you save them in the app.
- **remember**: writes suggestions to `AI/inbox/`.
- **link**: proposes links with a one-sentence reason, at most 10 at a time, and writes only the ones you approve or reword.
- **tidy**: plans changes to notes or AI entries (folder, keywords, colour, title, text, reference details, folder rename or move, delete, with link counts and what a delete affects), shows the plan with each new text in full, waits for approval, then writes the changes.
- **explain**: explains a note or entry, or gives an overview and asks when nothing is named. Read-only.

The old words fetch, ai-add, connect and organize still route. `link` and `tidy` work on notes and on the AI slipbox, asking which when unclear.

Claude may use the skill without being asked, but it must not write without your OK in chat. A typed `/ms add ...` or `/ms remember ...` that says what to write counts as that OK.

How Claude is told to write:
- **Notes** (`craftGuide`, from Ahrens, zettelkasten.de's anatomy of a Zettel, and Matuschak's evergreen notes): a permanent note's title is its claim as a short affirmative sentence, never a topic (a title needing "and" means split it). Literature and fleeting notes have no title, so their first line carries the claim. Text is in its own words for a reader without the context; quotes are short with the page. Permanent notes run claim, why, example, limits in 3 to 8 sentences. Type choice is `typesGuide`; shared writing rules are `writingGuide`.
- **Files** (`filesGuide`, shared by add and tidy): images (png, jpg, gif, webp, bmp, svg) that show, PDFs, and other files as `[File: name.ext](files/name.ext)`, each with a 2 to 5 line summary written after reading the file.
- **AI entries** (`remember`, from Anthropic's context engineering and contextual retrieval posts, llms.txt and CLAUDE.md guidance): written to be read cold in few tokens. The answer on the first line, the subject named in full (no "it" or "this project"), changing facts dated, only what Claude cannot already know, dense bullets or `key: value` lines rather than tables or JSON, rules with Why: and How to apply:, usually 50 to 200 words. `when_to_use` holds the words a future request would contain, since it is what gets searched.

## How it is built

- Data: `core/ai_vault.dart` (`AiVault`, `AiEntry`, `AiProposal`), stored in `ai_vault.json`. Loading is lenient: unreadable means empty and never blocks startup.
- Folders are "/"-separated paths kept in `AiVault`, so empty ones exist; same naming rules as note folders (`Vault.normaliseFolder`). Links are stored one way on the entry (`AiEntry.links`); "Linked from" is a lookup.
- Export: `core/ai_export.dart`, written through the same `MarkdownMirror` as the notes (root `AI`). `AppState.ai` saves and exports on every change; the export is built once per change and cached (`AppState.aiExport`, `aiEntryFile`, `aiIndexTokens`), so pages and the entry pane never rebuild it per frame or keystroke. `VaultStore.exportAi` takes the built export.
- Inbox: `AppState.refreshProposals` reads `AI/inbox/` and applies changes (`_applyAiChanges`, `core/ai_changes.dart`) when the watcher sees a file, at start, or when the AI page opens. The front-matter parser (`parseFrontMatter`, `frontMatterList`) is shared with Capture drops.
- Drag uses its own type (`_AiDrag`), so note lists never take an entry. Folding is `AppState.collapsedListFolders` under `Section.ai`.
- The skill: `platform/claude_skill.dart` (`skillFiles`, `skillsStatus`, `skillHelp`), with the texts from `buildClaudeSkills` in `core/ai_export.dart`. `SKILL.md` routes on the first word and holds ask mode itself, so a question costs no extra read. Each other mode is its own file with no front matter, read only when used; its first line is `skillFileMarker`, which marks it as the app's. There is no `disable-model-invocation`.
- Skill status: missing, current, stale (made by this app but for another slipbox, an older version, some files missing, or an old `/marksource*` copy still there), or foreign (a file in one slot is not the app's; it is never overwritten, while the others still install). A test keeps `skillHelp` in step with the mode files.
- The mark: the AI slipbox's icon is the app's own drawing (user decision, 18 December 2026), a note slip with a four-point spark at its corner, cut apart by a clear ring (`AiMark` in `ui/theme/ai_mark.dart`, painted, not a font glyph; `AiBadge` puts it in a rounded square). Slots that take `IconData` pass `aiSlipboxIcon` and draw through `sectionGlyph`. The Claude logo is Anthropic's trademark and is not used.

# Capture and inbox

The first step of the method. A thought goes down as a fleeting note with nothing required, and waits in the inbox until it is either promoted or deleted. Capture has to be fast enough that nothing is lost; the inbox has to stay in sight so it never becomes a graveyard.

## Quick capture

Ctrl+N, or the bolt in the title bar, opens a small box over any screen. Enter saves to the inbox and clears the box for the next thought. Esc closes it. "More options" carries the text over to the Capture page. `#word` becomes a keyword, as on the Capture page.

## The Capture page

A quiet page for a longer fleeting note: a title, then text that grows as you write and is ready for typing on arrival. No toolbar and no form fields.

Using it:
- Type `/` for the insert menu (figures, PDF links, note links, formulas, headings, lists, quotes, code, tables). See [editor.md](editor.md) for the menu, tables and maths.
- Select text for the formatting bubble.
- `#word` in the text becomes a keyword on save and shows in the accent colour; `# Heading` with a space stays a heading.
- The "..." button holds the same inserts and the switch to Source.
- Save to inbox sits bottom right, with Ctrl+Enter shown inside it (as a tooltip when narrow). Ctrl+/ switches Live and Source. After Esc the page keeps focus, so both shortcuts still work.
- The draft survives moving to another screen, not a restart.

How it is built:
- Text is capped at about 720px wide and centred; the header is capped to match (`_narrow`).
- No line numbers in Live (`LiveMarkdownEditor.lineNumbers: false`); Source keeps them.
- A hairline sits above the footer. The Save button is a raised tint with no border until there is text, then fills with the accent. Its shortcut shows as plain faint text.

## The inbox

Fleeting notes, oldest first. The sidebar shows the count, and the page header shows it in the accent colour (`PageHeader.countAccent`, no pill).

Using it:
- Each row is one line: the note's label, and how long it has waited instead of a date (today, 3 days, 2 wk; the full date on hover). The rest of the text is the row's tooltip.
- After a week (`staleInboxDays`, 7) the age turns amber with a dot, because the inbox is a queue to empty.
- Promote and Discard appear when the pointer is over a row, or when it is open or selected (which covers touch screens). Promote is in the accent colour; Discard turns red when aimed at.
- The open note's row has an accent bar on its left edge.

How it is built:
- One-line rows everywhere (user decision, 18 December 2026); the tooltip text is `NoteLabel.afterLabel`, the age is `waitedFor`.
- Age and actions share one slot sized to the wider of the two, so nothing reflows when the actions fade in.
- The type icon's tooltip says where its colour comes from (its own colour or which keyword), since a coloured bolt is the user's colour coding, not a status.
- Folders in the inbox and their stale dot are described in [finding-notes.md](finding-notes.md).

## Selecting notes

Every note list (Inbox, Reference, Literature, Permanent, Folders, Search) selects like a file manager:
- Click opens. Ctrl+click adds or removes (the open note joins the selection). Shift+click selects a range from the last clicked note. Ctrl+A selects all. Esc clears.
- Delete asks to delete the selection, or the open note.

Built on `AppState.selectedIds` and `clickNote`; the selection clears when the section changes.

## Right-click on a note

Acts on the selection if the note is in it, otherwise on that note alone:
- Open and Promote (one note only).
- Move to folder (or New folder), Colour, Add keyword, Add to or Remove from favourites.
- Copy link: `[title](note:id)`, one per line.
- Show in system explorer: the note's `.md` file in `Notes/` (`exportPathOf`, `FileActions.reveal`).
- Delete (any type, confirmed; see the delete rules in CLAUDE.md).

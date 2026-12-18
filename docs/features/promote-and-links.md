# Promote, the note pane and links

Promotion is where a fleeting or literature note becomes a permanent note: one idea, rewritten in full sentences, and connected to at least one existing note with a stated reason. The friction is deliberate. Rewriting forces understanding, and the required link is what builds a network instead of a pile.

## Promote

Using it:
- The original sits beside a blank rewrite. Nothing is copied across, on purpose.
- Below it, a link picker: choose notes to link and give each a reason.
- Save stays disabled, with the reason shown, until there is a rewrite and at least one reasoned link. The one exception is the slipbox's first permanent note, when nothing is linkable yet; the view says so.
- The picker starts pre-filled with what the original connects to: its own links with their reasons (editable), and links drafted in its text with an empty reason to fill in. Any of them can be removed.
- Saving creates a new permanent note, linked "derived from" the original. The original leaves the inbox.

How it is built:
- `ui/notes/promote_view.dart` replaces the note pane's body. The rewrite is written like the note editor: borderless Live text, `/` menu and bubble, a "..." beside "Your rewrite" for inserts and Source, `#word` as a keyword of the new note.
- The links hint is one line. The picker offers three recent notes until a search is typed (`LinkPicker.idleLimit`; six elsewhere). A faint line parts the header from the page once it scrolls.
- The pre-fill comes from the source's links plus `noteLinkIds(source.body)`, so a link drafted on Capture still gets its reason here.
- `LinkPicker` (`ui/notes/link_picker.dart`) is shared with Add link and `NoteLinkDialog`, and offers every note type as a target.

## The note pane

The reading view of one note, with everything clickable.

Layout:
- One quiet line on top (type, date, edited, folder), a large serif title, the text, then the keyword chips, in a column centred in the pane.
- Header: Promote (accent text, for fleeting and literature notes) and Edit in sight, then a "..." menu (`_NoteMenu`) with Local graph, Move to folder, Colour (swatches and wheel) and Favourites, then Close. While the local graph shows, its 1/2 links switch and a Show note button stay in the header.
- On a wide pane (920px and up) links move to a rail on the right (`links-rail`): a small local graph of direct neighbours in quiet mode (`ForceGraph.quiet`: dots and lines, names on hover), Add link, then Links and Linked from.
- Narrower, links fold into one line under the text ("Links 2 · Linked from 1", `AppState.linksExpanded`, not saved), with Add link beside the counts. Click to unfold; links show their reason first. Adding a link unfolds it.

With no note open, the pane shows start actions as quiet rows (icon, label, faint shortcut on the right): Process inbox (in the accent colour with the waiting count; only when the inbox has notes; opens the oldest), Quick capture, Add reference, Search notes, Open graph.

## Links

Every link has a reason. Any note type can link to any other, including fleeting and reference notes.

Using it:
- Add link on any note opens the picker; a reason is required per link.
- Edit a reason in place: hover the link, click the pencil, Enter saves, Esc cancels. An empty reason is refused (`Vault.setLinkReason`).
- The x beside a link removes it (`Vault.unlink`), except the app's own links and a permanent note's last link. The disabled button's tooltip says why (`Vault.whyKeepLink`).

How it is built:
- The app's own links carry fixed reasons (`Vault.isInternalReason`: cites, derived from). The inbox and `literatureFor` rely on them, so that wording cannot be typed as a reason.
- "Derived from" is not listed in the pane, though it exists and drives the inbox. A cites link shows as a locked label: "Cites this reference", or "Literature note on this reference" as a backlink.
- Backlinks are a lookup, never stored.

## Links inside the text

A note can link another note from inside its text, as `[text](note:id)`. Clicking it opens that note.

Using it:
- Link note (from `/`, the bubble or "...") uses the selected text, or else the target's title.
- From a note, it offers notes this one already links to, or a new note with a required reason, linked at once.
- On Capture there is no note yet, so the link is a draft with no reason and no `Link`. Promote asks for the reason later.

How it is built:
- The body text never creates a `Link` by itself. `[[...]]` is plain text, and `[text](note:id)` is placed only through `NoteLinkDialog`, which makes the reasoned link first.
- The link follows the text: cancelling the edit, or saving with the inline link erased, removes the link (`AppState._leaveEdit`), except links `Vault.whyKeepLink` keeps. Links made with Add link, with no inline text, are left alone.
- Deleting or discarding a note turns inline links to it into plain text in every other note (`unlinkNotes` in `core/note_links.dart`, run by `Vault._unlinkGone`). Dead links already in a slipbox are cleaned on load, and creating or saving a note strips links to notes that no longer exist, so an editor left open cannot bring one back.
- `AppState.openLink` routes `note:` targets to `open`. The Markdown copy turns them into relative `.md` links (`buildMarkdownExport`).
- Not available in the AI slipbox.

## Colours

A colour per note (Colour in the note's "..." menu) and per keyword (the dot on a keyword chip, or the keyword list beside the global graph). A note's own colour wins over its keywords'. Colours show in both graphs, list rows, the sidebar and the note header.

The picker has nine swatches plus Custom: a colour wheel built without a package (hue by angle, saturation by distance, a brightness slider, a hex box). The wheel's layers share one circular clip so no hue fringe shows at low brightness, and hues stay faintly visible at zero brightness while the marker and preview show the true colour.

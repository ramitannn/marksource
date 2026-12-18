# Marksource

A Zettelkasten note app for Windows, built with Flutter and Dart. Android is next, then Linux and iOS.

Most note apps are blank canvases. Marksource enforces the Zettelkasten workflow instead: capture fast, process the inbox, rewrite ideas in your own words, link them with reasons, and reassemble them into writing. The friction at the promote step is deliberate. It is what turns a pile of notes into a body of thought.

Notes live in a plain folder on your disk (JSON plus a Markdown copy), so nothing is locked in.

## The method

```
fleeting -> literature (cites a reference) -> permanent -> keywords -> reassemble into writing
```

- **Fleeting notes**: instant capture with no required fields. They wait in an inbox, oldest first, and each is either deleted or promoted.
- **Reference notes**: the bibliographic record only (author, title, year, type, citation key). One source, one note; duplicates are refused. Attach a PDF and read it in the app.
- **Literature notes**: short, in your own words, tied to one reference. They cannot be saved without that link.
- **Permanent notes**: one idea per note, in full sentences. Promotion creates a new note, links back to where it came from, and will not save until it has at least one link to an existing note with a stated reason. The only exception is the very first permanent note in an otherwise empty slipbox.
- **Links**: every note type can link and be linked to, and every link carries a reason.
- **Keywords**: chosen for retrieval ("when would I want to find this?"), not for describing a topic.
- **Deleting**: any note can be deleted after a confirmation that counts the links going with it.

## Features

### Capture and inbox

- Quick capture from anywhere with Ctrl+N or the tray icon: type, press Enter, and the thought is in the inbox.
- A quiet Capture page with no form fields: title, then text that grows as you write.
- Inbox that shows how long each note has waited, and turns amber after a week.
- File-manager style selection in every list (Ctrl+click, Shift+click, Ctrl+A) with right-click actions.

### Writing

- Live Markdown editor: paragraphs render as they will read, except the one you are typing in. A plain Source view is one keystroke away (Ctrl+/).
- Slash menu for figures, PDF links, note links, formulas, headings, lists, quotes, code blocks and tables. A selection bubble offers bold, italic, code and more.
- LaTeX maths inline and as blocks, with a symbol picker of about 80 symbols and a `/solution` template for worked steps.
- Tables edited cell by cell, with Tab and Enter navigation.
- Code blocks with a language label, a copy button, and indentation that behaves in the editor.
- Images (including SVG) and PDFs copied into the slipbox, line numbers, and `#word` keywords picked up from the text.
- Inline note links, `[text](note:id)`, that open the target note on click.

### Links and structure

- Links and backlinks with an editable reason on each, folded into one line under the note.
- Folders for organisation (nested, drag and drop, mirrored on disk), plus note and keyword colours.
- Local graph for the open note and a global graph of the whole slipbox, filterable by type, built for thousands of notes.
- Favourites and recent notes in the sidebar.

### Sources

- Add reference notes with a suggested citation key.
- In-app PDF reader with zoom and a page scrubber.
- Write a literature note from a source and it cites that source automatically.

### Search and keywords

- Search with Ctrl+K: every word must match, in any order, ignoring case and accents. `#word` searches keywords. Limit a search to a folder from its right-click menu.
- Keyword browser in Settings with note counts and colours.
- Drafts: start from a permanent note, add the notes it links to, drag them into order with a bridge line between, and export one Markdown document with its sources to `Writing/`.

### Slipboxes and storage

- Several slipboxes, each its own folder with its own notes, folders, favourites and AI slipbox. Switch without a restart.
- Auto-save after every change, with an atomic write and a `.bak` of the previous version. An unreadable file shows an error screen and is never overwritten.
- A Markdown copy of every note in `Notes/`, with front matter and Obsidian-style links, so it opens in Obsidian or Typora. It is one-way: `vault.json` is the master.
- Live reload when something outside the app changes the slipbox.
- One-click backups.
- A drop folder, `Capture/`, that turns Markdown files into notes, links and organisation changes while the app runs.

### AI slipbox and Claude Code

A separate, rule-free store of short entries (knowledge, rules, facts about you, projects, references) written to `AI/` as Markdown with a compact index, so Claude Code reads only what it needs. Marksource installs one Claude Code command, `/ms`, with the mode as its first word. Claude may also use it on its own to read your notes, but asks in chat before writing anything.

| Command | What it does |
| --- | --- |
| `/ms <question>` | Answers from your notes and AI slipbox, naming sources and gaps |
| `/ms add` | Adds fleeting and reference notes, and drafts of literature and permanent notes, through Capture |
| `/ms remember` | Suggests new AI slipbox entries for you to accept |
| `/ms link` | Proposes links with reasons, applied only when you approve |
| `/ms tidy` | Plans folder, keyword, colour, text and delete changes and applies them after approval |
| `/ms explain` | Explains a note or entry and how it connects |

Claude never rewrites your literature, reference or permanent notes.

### Interface

- Fourteen colour themes (dark, light and high contrast), custom accent colour, choice of fonts, text width, zoom and reading size.
- Custom title bar, optional vertical toolbar, and a themed system tray menu with recent notes, favourites and launch at startup.
- Every shortcut is editable in Settings > Hotkeys.
- Built-in guide and a guided tour that rings the real buttons.
- A Calculus 1 demo slipbox so you can look around without touching your own notes.

## Shortcuts

| Key | Action |
| --- | --- |
| Ctrl+N | Quick capture |
| Ctrl+Shift+N | Add reference note |
| Ctrl+K | Search |
| Ctrl+G | Graph |
| Ctrl+, | Settings |
| Ctrl+E | Edit note |
| Ctrl+S | Save |
| Ctrl+Enter | Save capture |
| Ctrl+/ | Switch Live and Source |
| Ctrl+B / Ctrl+I | Bold / italic |
| Ctrl+= / Ctrl+- / Ctrl+0 | Zoom in / out / reset |
| Ctrl+. | Fold the sidebar |
| F1 | Guide |

All of these can be changed in Settings.

## Getting started

Requirements: Flutter (stable), Visual Studio with the "Desktop development with C++" workload, and Windows Developer Mode turned on (native plugins need symlinks).

```
flutter pub get
flutter run -d windows
```

To explore with sample data:

```
flutter run -d windows --dart-entrypoint-args=--demo
```

Your slipboxes are stored in `Documents/_marksource`, and backups in `Documents/_marksourcebackups`.

### Development

```
flutter test            # all tests
flutter analyze         # lint
dart format lib test bin
flutter build windows   # release build
dart run bin/try_vault.dart       # headless check of the method rules
dart run bin/stress_vault.dart    # build a 5,000-note slipbox for speed checks
```

Method rules live in `lib/core/vault.dart` in pure Dart, with no Flutter imports. Screens call the vault and never change data directly. See [docs/architecture.md](docs/architecture.md) for the architecture and [CLAUDE.md](CLAUDE.md) for the rules and conventions.

## Roadmap

- Android, with fast capture and inbox processing first.
- Linux and iOS.
- Sync across devices (undecided; storage stays an open format).
- PDF highlights, image paste and drag-and-drop, Folgezettel ids, and resurfacing forgotten notes.

## Licence

No licence has been chosen yet, so all rights are reserved. Third-party packages keep their own licences, listed in Settings > About > Open-source licences.

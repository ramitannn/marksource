<p align="center">
  <img src="docs/assets/logo.png" alt="Marksource logo" width="96">
</p>

<h1 align="center">Marksource</h1>

<p align="center">
  <img alt="Version 1.3.0" src="https://img.shields.io/badge/version-1.3.0-0071e3">
  <img alt="Platform: Windows" src="https://img.shields.io/badge/platform-Windows-555">
  <img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white">
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white">
</p>

<p align="center">
  A Zettelkasten app for Windows that enforces the method, not just stores the notes.
</p>

<p align="center">
  <img src="docs/assets/screenshot.png" alt="Marksource showing the permanent notes list and an open note" width="860">
</p>

## Why Marksource

Most note apps are blank canvases. They make capture effortless and then leave you with a pile: an inbox nobody empties, links with no reason, and tags that describe topics instead of helping you find anything.

Marksource takes the opposite approach. It enforces the Zettelkasten workflow: capture fast, process the inbox, rewrite ideas in your own words, link them with a stated reason, and reassemble them into writing. The friction at the promote step is deliberate, because rewriting and linking are what turn notes into a body of thought.

Your notes live in a plain folder on your disk, as JSON with a Markdown copy beside it, so nothing is locked in.

## The method

```
fleeting  ->  literature (cites a reference)  ->  permanent  ->  keywords  ->  writing
```

| Note | What it is | The rule |
|---|---|---|
| Fleeting | A quick thought, captured in seconds | Waits in the inbox until it is promoted or deleted |
| Reference | The bibliographic record of one source | One source, one note; duplicates are refused |
| Literature | A short summary of a source in your own words | Cannot be saved without citing its reference |
| Permanent | One idea, in full sentences | Needs at least one link to an existing note, with a reason |

Every link carries a reason. Keywords are chosen for retrieval ("when would I want to find this?"), not to describe a topic.

## Features

- **Capture and inbox**: quick capture from anywhere with Ctrl+N or the tray icon; an inbox that shows how long each note has waited and turns amber after a week.
- **Writing**: a Live Markdown editor that shows each paragraph as it will read, with a slash menu for figures, PDFs, note links, LaTeX maths, tables and code blocks.
- **Promote**: the original beside a blank rewrite, and a link picker that will not save until the new note is connected with a reason.
- **References**: citation keys, attached PDFs and an in-app reader; literature notes cite their source automatically.
- **Finding notes**: search with Ctrl+K, keywords, nested folders with drag and drop, and a graph built to stay readable at thousands of notes.
- **Drafts**: put permanent notes in order with bridge lines between them and export one Markdown document with its sources.
- **Your files**: auto-save with a backup of the previous version, a daily automatic backup, several slipboxes, and a Markdown copy that opens in Obsidian or Typora.
- **Claude Code**: an AI slipbox of short entries for Claude, and a `/ms` command that answers from your notes and asks before it writes anything.
- **Interface**: fourteen themes, editable shortcuts, a guide and a guided tour, and a demo slipbox to explore.

Each feature is described in full in [docs/features](docs/features/README.md).

## Getting started

Marksource runs on Windows 10 and 11. There is no installer yet, so build it from source.

You need:
- [Flutter](https://docs.flutter.dev/get-started/install/windows) 3.50 or later (stable channel)
- Visual Studio 2022 or later with the "Desktop development with C++" workload
- Windows Developer Mode turned on (`start ms-settings:developers`), which the native plugins need

Then:

```bash
git clone https://github.com/ramitannn/Marksource.git
cd Marksource
flutter pub get
flutter run -d windows
```

To look around with sample notes, without touching your own:

```bash
flutter run -d windows --dart-entrypoint-args=--demo
```

Your slipboxes are stored in `Documents\_marksource`, and backups in `Documents\_marksourcebackups`.

## Command line

`ms` adds a note to the inbox or searches your notes from Command Prompt, while the app is open or closed.

```bat
ms add "Rewriting forces understanding."
ms find washer
```

See [the command line guide](docs/features/capture-folder-and-cli.md) for setting it up.

## Claude Code

Marksource installs one Claude Code command, `/ms` (Settings > AI slipbox). The first word picks the mode:

| Command | What it does |
|---|---|
| `/ms <question>` | Answers from your notes and AI slipbox, naming its sources and gaps |
| `/ms add` | Adds fleeting and reference notes, and drafts literature and permanent notes for you to save |
| `/ms remember` | Suggests entries for the AI slipbox |
| `/ms link` | Proposes links with reasons, applied only when you approve |
| `/ms tidy` | Plans changes to folders, keywords and text, applied only when you approve |
| `/ms explain` | Explains a note or entry and how it connects |

Claude never saves a literature or permanent note itself, and asks in chat before changing anything.

<details>
<summary><strong>Keyboard shortcuts</strong></summary>

| Key | Action |
|---|---|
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

Every shortcut can be changed in Settings > Hotkeys.

</details>

## Developing

```bash
flutter test                      # all tests
flutter analyze                   # lint
dart format lib test bin          # format
flutter build windows             # release build
dart run bin/try_vault.dart       # headless check of the method rules
dart run bin/stress_vault.dart    # a 5,000-note slipbox for speed checks
```

How the code is laid out:

```
lib/
  core/        the notes, links and method rules, in pure Dart
  platform/    disk, settings and the Claude Code skill
  ui/          one folder per feature (capture, notes, references, graph, drafts, ...)
               plus shell (the window), theme, editor and shared
test/          mirrors lib/: core, platform and ui tests
tool/ms_cli/   the ms command line, a separate package
windows/       the Windows runner
docs/          features, architecture and the current state of work
```

Every method rule lives in `lib/core/vault.dart`; screens call the vault and never change data themselves. Read [docs/architecture.md](docs/architecture.md) for the design and [CLAUDE.md](CLAUDE.md) for the conventions.

## Roadmap

- An installer and published releases
- Android, starting with fast capture and the inbox
- Sync across devices (undecided; storage stays an open format)
- PDF highlights, pasting and dragging images in, Folgezettel ids, and resurfacing forgotten notes

## Licence

No licence has been chosen yet, so all rights are reserved. Third-party packages keep their own licences, listed in Settings > About > Open-source licences.

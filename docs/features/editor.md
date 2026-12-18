# The editor

Every place you write (Capture, the note editor, Promote, the literature dialog and the AI slipbox entry pane) uses the same editor. It shows each paragraph as it will read, except the one you are typing in, so there is no separate preview. It edits Markdown underneath, so notes stay plain text that any other app can open.

## Live and Source

Using it:
- Live is the default: click a paragraph to edit it, and it is styled as you type (`# hello` becomes a heading at once, with the markers dimmed). Enter on an empty line starts the next paragraph, Esc renders, Up and Down move between paragraphs.
- Source is plain Markdown with the same menus. Ctrl+/ switches, or use "...". Every editor opens in Live, whatever was used last.
- Ctrl+E edits a note, Ctrl+S saves, Esc cancels (in Live, Esc first finishes the paragraph, and first closes the slash menu if it is open). Ctrl+B and Ctrl+I format.
- In Live, dragging across rendered paragraphs selects their text to copy; a plain click still edits.
- Leaving an edit or a promotion with typed text asks Discard or Keep editing.
- Reference notes cannot be edited as text; fleeting notes never get a title. Editing changes a note in place (`Vault.editNote`); promotion always creates a new one.

How it is built:
- `ui/editor/live_editor.dart`. The text controller holds the whole Markdown and stays the source of truth. `splitBlocks`/`joinBlocks` turn it into paragraphs: blank-line separated, an image-only line always its own paragraph, code fences never split.
- Inactive paragraphs render through `MarkdownView(selectable: false)`, so a click means edit. The active one is a `TextField` with `MarkdownSyntaxController`, which only styles spans and never changes the text, so cursor and selection stay exact.
- Every paragraph's field shares one `FocusNode`. `_activate` unfocuses it before moving to another paragraph: a node that stays focused while a new field is built never tells that field it gained focus, so the platform text input never opens and typing goes nowhere. Widget tests do not catch this (`enterText` needs no input connection); it was found by typing in the real app.
- Opt-in extras: `commands` and `selectionActions` wrap the active field in `EditorAssist` (slash menu and bubble, floating in the overlay via `OverlayPortal` + `CompositedTransformFollower`, placed from the field's `RenderEditable`); `grow` drops the frame and sizes to the text in a scrolling page; `tags` colours `#tags`; `restFocus` keeps the owner's shortcuts alive after Esc.
- The drag-to-copy `SelectionArea` wraps only the rendered text and is left out while the editor is empty, because its gestures win every click inside it and empty space must reach `_activateEnd`.
- The toolbar, slash menu, bubble and "..." menus all run through `MarkdownActions`, so an insert behaves the same from any of them.
- The note editor (`ui/notes/note_editor.dart`), Promote and the literature dialog use it through a quiet `MarkdownWriter` with `WriterMenu` as their "...". Each keeps its own Live/Source switch. The AI entry editor uses `MarkdownWriter(quiet: true, files: false, links: false, tags: false)`. `MarkdownWriter`'s non-quiet mode (tabs, toolbar, `AppState.sourceMode`) and `MarkdownToolbar` are now unused and can be removed together.
- A note link's `(note:id)` shows small and faint in Source and in the Live paragraph being edited (`MarkdownSourceController`, `MarkdownSyntaxController.noteIdStyle`). The id stays in the text, because `[[title]]` would break on renames and duplicate titles.
- Known limits: undo history is per paragraph, and Up/Down follow logical lines, not wrapped ones.

## The slash menu and selection bubble

Type `/` at a line start, after a space, or after `$`, `{` or `(`, and a menu opens under the cursor, filtered as you type: Figure, PDF, Link note, Formula, Formula on its own line, Heading, List, Quote, Code, Code block, Solution, Table. Arrows choose, Enter or Tab runs, Esc closes. No match means it was plain text (`and/or`).

The menu changes with where the cursor is (`SlashCommand.where`): inside a formula it offers only maths symbols; inside a table it adds row and column commands; inside a table cell it offers only inline inserts.

Selecting text shows a bubble: bold, italic, code, formula, heading, quote, list, Link note.

## Line breaks

A single Enter is a new line, as in Obsidian, not the space standard Markdown makes of it (`softLineBreak: true` in `MarkdownView`).

In Live, Enter twice at the end of a paragraph starts the next one. Enter on an empty line keeps a blank line there and carries on below. It is stored as `&nbsp;` (`blankLine`), because Markdown collapses empty lines; Obsidian and Typora show it as an empty line too. A blank line shows as an empty field; typing in it makes it ordinary text, and Backspace removes it. Previews strip the marker (`plainMarkdown`).

## Tables

Using it:
- `/table` inserts a three-column table as its own paragraph, even when typed mid-paragraph.
- In Live a table is edited as a grid (`ui/editor/table_grid.dart`): one field per cell, the header shaded, column letters and row numbers as guides, the cell in use highlighted.
- Tab and Shift+Tab move to the next or previous cell (past the last cell adds a row). Enter moves down (a new row at the bottom). Up and Down leave the table at its edges. Esc renders.
- Buttons: Row, Column, Delete row, Delete column, Markdown (edit as text) and Delete table, in the danger colour. Delete table asks first unless every cell is empty or a default "Column n" header (`tableIsBlank`).
- In Source and in the grid's Markdown mode, Tab moves between cells of the text table, `/` adds row and column commands, and `/deletetable` removes it.
- Tables render as real tables in Live and the reading view.

How it is built: the Markdown is rewritten on every keystroke and stays the source of truth (`parseTable`, `tableMarkdown`, `deleteTable` in `core/md_table.dart`, pure and tested). A `|` in a cell is escaped.

## Code blocks

Using it:
- `/codeblock` inserts a fenced block with the cursor inside. A language typed after the opening ``` labels it.
- Inside a fence, in every editor and both modes, Tab indents and Shift+Tab outdents the selected lines, and Enter keeps the line's indentation, one level more after `{`, `(`, `[` or `:` (two spaces a level).
- Rendered blocks show the language (or "Code") and a copy button over the code, which keeps its indentation and scrolls sideways.
- No syntax colouring yet: that needs a package, not approved.

How it is built: indentation is `core/code_fence.dart` (`inCodeFence`, `indentCode`, `newlineInCode`), reached through `EditorAssist`. Rendering is `CodeBlockBuilder` (`ui/editor/code_block.dart`). While typing, code lines sit at the code box's tight line height (`MarkdownSyntaxController._code`, each line owning its line break), which works only because the editors' text fields drop the reading style's minimum line height (`strutStyle: StrutStyle.disabled`).

## Maths (LaTeX)

Using it:
- `$...$` inline and `$$...$$` as a centred block (one line or several), rendered wherever notes render. Prices like "$5 and $6" stay text.
- Math symbols (in every editor's "..." menu) shows about 80 symbols drawn as maths, under headings (Structures, Calculus, Operators and relations, Arrows and logic, Sets, Greek, Functions), with the name and LaTeX on hover. Each label is also a slash command inside a formula (`$/theta`, `$/squareroot`).
- A symbol picked outside a formula is wrapped in `$...$`, with the cursor after it for a bare symbol. Inside a formula it goes in as is, followed by a space so typing on does not run into the command (`\alpha x`, not `\alphax`).
- While the cursor is inside a formula, that formula floats drawn as maths beside its line: above for inline, below for a block. It takes no clicks and disappears when the cursor leaves. Half-typed LaTeX there shows faint, not red, so it does not flash on every keystroke.
- Bad LaTeX elsewhere shows its source in red, with the error on hover.
- `/solution` inserts a `$$` block with LaTeX `aligned`, so worked steps line up on `=`.
- Display formulas sit in a box (`formula-box`) so every formula looks the same. Settings > Display > Box around formulas turns it off.

How it is built:
- `ui/editor/math.dart` adds `InlineMathSyntax` and `BlockMathSyntax` to `MarkdownView` and draws with `flutter_math_fork` (approved, Apache-2.0, plain Dart, offline). Symbols are `mathSymbolGroups`, drawn by `MathSymbolGrid`; inserting is `insertMathSnippet`; a test parses every symbol.
- The floating preview is `EditorAssist.mathPreview`, found by `formulaAt` (which also catches one still being typed); quiet half-typed maths is `MarkdownView.quietMath`.
- Inline maths is a `WidgetSpan` inside `Text.rich` (`InlineMathBuilder`), so the Markdown builder merges it into the sentence. Returned as a bare widget it became a separate box in a `Wrap` and pushed the following words onto a new line.
- Inline maths is drawn at 1.2x and display maths at 1.3x the reading size (`inlineMathScale`, `displayMathScale`), as TeX's text style made fractions too small.
- The box setting is `AppState.boxFormulas`, app-wide, applied to `MathLook.boxed` by `MarksourceApp` like the theme. Solutions are `solutionTemplate`/`insertSolution`.
- `flutter_math_fork` imports the deprecated Material copy, so colours are passed explicitly. Pinned: `flutter_math_fork` 0.7.4 with its transitive `flutter_svg` 2.4.0, `vector_graphics_compiler` 1.3.6 and `cli_util` 0.6.0. `markdown` 7.3.1 is listed directly because `math.dart` extends its parser.

## Images and file links

Using it:
- Figure inserts an image from a file, copied into the slipbox, with an optional caption shown in italics under it. Click a figure in Live to edit its caption or remove it.
- PDF inserts a link (`[PDF: name.pdf](files/name.pdf)`) that opens the file.
- SVG images work. A missing image shows "Image not found".
- Pasting or dragging images in is not built; both need a new package.

How it is built:
- Both are `MarkdownActions` in `ui/editor/markdown_tools.dart`. Figure inserts `![name](files/x.png "Caption")` via `imageMarkdown` as its own paragraph (`insertBlock` adds blank lines around it, or Markdown would put the image inside the neighbouring sentence). `MarkdownView` also runs `isolateImages`, so older notes with an image line between text lines still render it as a block.
- The caption is the Markdown image title, so older images without one show no caption.
- Picked files are copied in by `AppState.importFile` and inserted with a slipbox-relative path; images inserted before saving existed keep their absolute file URI. Paths go through `Uri.file`, because raw Windows paths like `C:\x.png` break the parser.
- `NoteImage` in `ui/editor/markdown.dart` replaces the package's image builder, which renders nothing for a missing file. SVGs draw through `flutter_svg` (`SvgPicture.file`).
- `MarkdownView.onOpen` opens clicked links (web, file URI or slipbox-relative) through `FileActions.open`.

## Line numbers

A gutter with line numbers while writing (Settings > Display > Show line numbers, on by default, app-wide; never in Capture's Live view). They are the Markdown's own lines, the same as Source view and the `.md` file.

Built in `ui/editor/line_numbers.dart`. `blockStartLines` counts the blank line `joinBlocks` puts between paragraphs. A rendered paragraph shows its first line's number on its first baseline (`NumberedBlock`). The paragraph being typed in numbers every line (`NumberedField`, positions read from the field's `RenderEditable` after each layout, so a wrapped line gets one number).

## Text width

Settings > Display > Text width sets how far note text runs in the reading view: Readable (640px, about 70 characters), Wide (960px) or Full width (default). `AppState.textWidth`, `textMaxWidth`, app-wide.

## Rendering

Reading views use `MarkdownView` in `ui/editor/markdown.dart`, built on `flutter_markdown_plus` (approved). That package still imports the SDK's deprecated `package:flutter/material.dart`, a separate copy of Material that cannot see the `material_ui` theme. So `MarkdownView` wraps it in that library's own `Theme` with a full style sheet, and uses `material_ui`'s `SelectionArea` instead of the package's `selectable` mode. Check this when upgrading Flutter or the package. `NoteLabel.label` strips Markdown for list and sidebar titles; list previews show maths in a short readable form (`plainPreview`, `plainTex`).

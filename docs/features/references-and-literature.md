# References and literature notes

A reference note is the bibliographic record of one source and nothing else. A literature note is a short summary of that source in your own words, and it cannot be saved without citing its reference. Keeping the two apart means interpretation never mixes with the record, and every idea can be traced back to where it came from.

In the interface these are "reference notes"; in the code they are still "sources" (`Section.sources`, `add_source_dialog.dart`, `SourcePdf`).

## Adding a reference note

The Add reference dialog (Ctrl+Shift+N) asks for author, title, year, type and citation key. The key is suggested from the author's surname and the year; a key already in use is refused, which is how duplicates are caught (one source, one note). A PDF is optional when adding, and the title can be taken from the file name.

## The source PDF

Using it:
- Attach a PDF when adding, or later. It is copied into the slipbox. Replace or remove it at any time; a missing file shows a warning.
- Read opens it in the in-app reader. PDF app opens the system viewer instead.
- The reader covers the content area (the sidebar stays usable), with a draggable scroll thumb showing the page number, a page count, zoom buttons, a PDF app button, and Esc or close to leave.
- PDF links in note text open in the same reader; web and other links go to the system.

How it is built:
- One PDF per reference note (`Vault.attachPdf`/`detachPdf`; reference notes only, `.pdf` only), copied into the slipbox's `files/` folder. A PDF linked in a note body is only a link: a source's own PDF belongs on its reference note.
- The reader is `ui/references/pdf_reader.dart`, using `pdfrx` 3.2.0 (approved), which already uses `material_ui`, so it needs no theme wrapper. pdfrx 3 replaced `margin` with layout strategies: the reader uses `SequentialPagesLayout(margin: 16, spacing: 16)`, which matches the 2.x look.
- Pinned with it (versions at least two weeks old): `pdfrx_engine` 0.10.0, `pdfium_flutter`/`pdfium_dart` 0.4.4, and `jni` 1.1.2 / `jni_flutter` 1.0.4+1, which pdfrx 3 still pulls in through `path_provider_android`.
- PDFium binaries are downloaded by the package's build hook during the Windows build.
- Widget tests never build `PdfViewer` (no PDFium in the test VM). The reader shows "PDF not found" for a path that does not exist, which is what tests use.
- `file_selector` (approved) is a native plugin, so Windows builds need Developer Mode on (`start ms-settings:developers`). `flutter test` and `flutter analyze` work without it.

## Writing a literature note

Write literature note on a reference opens a dialog; the new note cites the reference automatically.

The dialog is as quiet as Capture: the reference it cites (title, author, year) under the heading, borderless Live text that grows and scrolls inside the dialog, the `/` menu and selection bubble, and a "..." (`literature-more`) for inserts and Source. `#word` becomes a keyword. Save with Ctrl+Enter (shown inside the button; Ctrl+S works too), cancel with Esc.

The Literature list shows each note with a Promote action on its row, since literature notes are promoted to permanent notes like fleeting ones.

# Finding notes

Notes are only worth keeping if you can find them again. Marksource retrieves through keywords, search, folders and links. The graph is there for seeing clusters and gaps, never as the way to navigate.

## Keywords

Keywords answer "when would I want to find this?", not "what topic is this?".

Using it:
- Every note shows its keywords between the title and the text, in reading and edit view (Tab follows that order).
- Add several with commas, remove with the x, click one to list every note that has it.
- In the editor, keyword changes apply at once. Cancel only drops title and body edits.
- `#word` in the text also adds a keyword on save. So a removed keyword whose `#word` is still in the text comes back at the next save.

Built in `ui/notes/keyword_editor.dart`; clicking a chip searches `#keyword`.

## Search

Ctrl+K.

Using it:
- Every word must appear somewhere in the note, in any order; part of a word is enough. Case and accents are ignored.
- It searches titles, keywords, a reference's author, title and citation key, and the body. Title hits rank first.
- `#part` alone finds keywords containing it; among other words it filters by keyword.
- Search in folder (right-click a folder) limits results to that folder and its subfolders, shown as a removable chip. With no query it lists the whole folder.

How it is built:
- `Vault.search` and `Vault.searchKeyword`; the folder limit is `AppState.searchFolder`, cleared when leaving Search.
- For speed, each note keeps its folded text (`Vault._searchText`, refreshed when title, body, keywords or citation change). Plain ASCII folds without copying, and one word-start pattern is built per word, not per note: 2-35 ms a query at 5,000 notes, down from 170-400.

## Folders

One folder tree per slipbox, shared by every list, the Folders page and the Markdown copy.

Using it:
- The Inbox, Reference, Literature and Permanent lists are folder trees, like a file explorer: folders first, each followed by its subfolders and notes, then notes in no folder.
- A folder shows in a list when it holds notes of that kind, or is empty altogether (just made). Folders holding only other kinds stay hidden.
- Click a folder to fold it. Right-click (or its "...") for Open, Rename or move, Delete (notes move up a level, never deleted), Search in folder. New folder sits in the header.
- Drag a row, or the selection it is in, onto a folder to move it. While dragging, a zone at the top takes notes out of folders.
- Move to folder in a note's "..." menu does the same; the note's header says which folder it is in.
- Names that cannot exist on disk are refused, with the reason.
- In the inbox, a folder shows an amber dot when notes inside have waited more than a week, so folding cannot hide them. Oldest first still holds within each folder, and Process inbox still opens the oldest overall.

The Folders page shows every note in four sections in pipeline order (Fleeting notes, Reference notes, Literature notes, Permanent notes; empty sections left out), each a folder tree of that kind:
- Each note is one line (label and date; preview as tooltip; a dot for its colour; no type icon, since the section names the type). Section headings are small grey caps with the count ("REFERENCE NOTES · 3"). Folders indent 14px a level.
- Fleeting notes start folded, since they live in the inbox. A folder holding several kinds shows in each section with only that kind's notes. Empty folders show once, after the sections.

How it is built:
- `ListPage.folders`, `NoteList.folderTree`; one-line rows are `_NoteRow.compact`, used by every list page except Search.
- Folding is `AppState.collapsedListFolders`, per section and not saved. It starts with `folders:@fleeting`; fold keys look like `@fleeting|Calculus`.
- Folder menu > Open is `AppState.showFolder`, which unfolds the folder and those above it. Moving is `AppState.moveNotesToFolder`. Names go through `Vault.normaliseFolder`.

## Favourites and recent

The sidebar lists Favourites (only when there are some) and Recent as plain titles. Both are remembered between runs and kept per slipbox.

## The graphs

Using it:
- Local graph of the open note (1 or 2 links out, from the note's "..." menu): hover highlights neighbours, drag nodes, click to open.
- Global graph (sidebar, or Ctrl+G): every note. Filter by type (fleeting hidden at first) and hide unlinked notes. Scroll to zoom, towards the pointer; drag the background to pan; Fit resets.
- Labels fade in between 55% and 90% zoom, and always show for the open, hovered and neighbouring notes.
- Clicking a node opens the note in a resizable pane beside the graph.
- Colours follow note and keyword colours.

How it is built:
- Every graph uses `ForceGraph` in `ui/graph/graph.dart` (generic `GraphItem` nodes and `GraphLink` pairs, an `onOpen` callback). `NoteGraph` adapts notes; `ui/graph/ai_graph.dart` adapts AI slipbox entries and tags. `LocalGraph` feeds it the open note's neighbourhood; `GraphPage` feeds it the filtered slipbox with zoom and pan on. No package.
- Zoom eases towards a target around the pointer, as in Obsidian, and is immediate with reduced motion. Label fading uses one translucent layer (`labelOpacity`).
- In the Graph section the shell lays out sidebar, graph, then the open note at `graphPaneWidth`.

## The graph at scale

Graph views become unreadable past a few thousand notes, which is why retrieval never depends on the graph. A global graph exists at the user's request (November 2026) for seeing clusters and gaps, kept readable with type filters, fleeting notes hidden by default, labels only when zoomed in, and colours by keyword. Obsidian's graph (PixiJS on WebGL, physics in a Web Worker) was the reference.

The layout (`GraphSim`, `ui/graph/graph_sim.dart`, pure Dart on flat arrays: gravity, repulsion, springs, cooling):
- Repulsion is all-pairs up to 150 nodes, then Barnes-Hut (a quadtree; far cells push as one body, O(n log n)).
- Repulsion is softened (`GraphSim.softening`: 625 added to every squared distance) and each step's move is capped (`maxSpeed`, 30). Each spring is shared by its ends in proportion to the other end's links, as d3-force does. Without this, squeezed neighbours made a 47-note graph swing 229 units a step on opening, and a 60-link note in a large graph blew the layout up.
- Graphs open settled (`GraphSim.settle`: 16 ms on the UI thread before the first frame, 250 ms on the worker). The first fit snaps instead of easing. A change that keeps most nodes placed reheats to 0.3, not 1.
- Nodes keep position, velocity and force as plain doubles and edges hold their nodes, so a step allocates almost nothing.
- Over 1,000 nodes (`GraphSim.largeGraph`), graphs cool twice as fast and use shorter, stiffer links (`_largeRestLength`, `_largeSpring`), pulling linked notes into a core with orphans in a ring around it, as in Obsidian. The simulation also moves to a worker isolate (`GraphSimWorker`: one step in flight, the dragged node's position sent with each request, a generation number so answers for an old graph are dropped, positions back as transferable bytes). `ForceGraph.layoutOnWorker` turns that off for tests. While 5,000 notes settle, the UI thread spends about 5.5 ms a frame instead of 15 (debug). A test checks the worker matches the local simulation step for step.

Painting:
- The canvas sits in a `RepaintBoundary`, so its repaints never repaint the rest of the window.
- Nodes, labels and edges outside the view are skipped. Dots are drawn batched by colour and size (`drawRawPoints`, round caps) and edges in one call. Dots shrink with the zoom (to 30%), so a zoomed-out graph reads as texture. Links are a light web (muted at 32%).
- The label cache holds about twice the labels drawn (`_trimLabels`); each laid-out label holds a paragraph in memory, and zoomed out with no labels it empties. A fixed 4,000 cap used to clear everything and thrash when zoomed in: 279 ms frames at 5,000 notes, now about 20 ms in debug.

Tests cover 300 notes; `bin/stress_vault.dart` builds a 5,000-note slipbox to try it.

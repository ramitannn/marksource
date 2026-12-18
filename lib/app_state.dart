import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show File, FileSystemException;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:marksource/core/ai_changes.dart';
import 'package:marksource/core/ai_export.dart';
import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/core/capture_drops.dart';
import 'package:marksource/core/inline_tags.dart';
import 'package:marksource/core/markdown_export.dart' show MarkdownExport;
import 'package:marksource/core/note_links.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/core/draft_export.dart';
import 'package:marksource/platform/files.dart';
import 'package:marksource/platform/markdown_worker.dart';
import 'package:marksource/platform/store.dart';

/// [notes] is the permanent notes list (the name predates the split from
/// [literature]; it is kept because saved settings refer to it).
enum Section {
  capture,
  inbox,
  sources,
  literature,
  notes,
  folders,
  ai,
  graph,
  drafts,
  search,
  settings,
}

/// UI-side wrapper around [Vault]. Re-broadcasts vault changes as a
/// ChangeNotifier and holds view state (current section, open note,
/// favourites, recent). Favourites and recent are UI state only for now and
/// are not persisted.
class AppState extends ChangeNotifier {
  /// [store] is null in tests and the headless script: the vault then lives
  /// in memory only.
  AppState(
    this.vault, {
    this.files = const SystemFileActions(),
    this.store,
    AiVault? ai,
  }) : ai = ai ?? store?.loadAi() ?? AiVault() {
    _sub = vault.changes.listen((_) {
      if (store != null) _saveTimer ??= Timer(Duration.zero, flushSaves);
      notifyListeners();
    });
    _aiSub = this.ai.changes.listen((_) {
      _aiExport = null;
      if (store != null) _aiSaveTimer ??= Timer(Duration.zero, flushSaves);
      notifyListeners();
    });
  }

  final Vault vault;
  final FileActions files;
  final VaultStore? store;
  late final StreamSubscription<void> _sub;

  // AI vault: knowledge kept for an assistant, separate from the notes.

  final AiVault ai;
  late final StreamSubscription<void> _aiSub;

  /// Entry open in the AI vault's pane.
  String? openAiEntryId;

  /// The AI vault's search box.
  String aiQuery = '';

  /// Suggestions the assistant left in `AI/inbox/`, waiting for a decision.
  List<AiProposal> proposals = [];

  void openAiEntry(String? id) {
    if (!_guard(() => openAiEntry(id))) return;
    openAiEntryId = id;
    if (id != null) aiGraph = false;
    notifyListeners();
  }

  /// The AI vault's right pane shows the tag graph instead of an entry.
  bool aiGraph = false;

  void toggleAiGraph() {
    if (!aiGraph && !_guard(toggleAiGraph)) return;
    aiGraph = !aiGraph;
    notifyListeners();
  }

  /// Filters the AI vault list to one tag (from a chip or a graph node).
  void filterAiTag(String tag) {
    aiQuery = '#$tag';
    notifyListeners();
  }

  void setAiQuery(String q) {
    aiQuery = q;
    notifyListeners();
  }

  void _saveAi() {
    final s = store;
    if (s == null) return;
    try {
      s.saveAi(ai);
      exportAi();
    } on FileSystemException catch (e) {
      saveError = 'Could not save the AI slipbox: ${e.message}';
    }
  }

  MarkdownExport? _aiExport;
  DateTime? _aiExportDay;

  /// Everything under `AI/`, built once per AI slipbox change (and per day,
  /// since staleness depends on the date). Pages read the index and token
  /// counts from here instead of rebuilding every entry on each frame.
  MarkdownExport get aiExport {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_aiExport == null || _aiExportDay != today) {
      _aiExport = buildAiExport(ai, now: now);
      _aiExportDay = today;
      _aiEntryFiles = null;
    }
    return _aiExport!;
  }

  Map<String, String>? _aiEntryFiles;

  /// The exported file of entry [id] (what Claude reads when it opens it),
  /// or null if it is not in the export.
  String? aiEntryFile(String id) {
    final export = aiExport;
    var byId = _aiEntryFiles;
    if (byId == null) {
      // Entry files are matched on their `# title` heading.
      final idByTitle = <String, String>{};
      for (final e in ai.entries) {
        idByTitle.putIfAbsent(e.title, () => e.id);
      }
      byId = _aiEntryFiles = {};
      for (final MapEntry(:key, :value) in export.files.entries) {
        if (!key.startsWith('$aiRoot/entries/')) continue;
        final start = value.indexOf('\n# ');
        if (start < 0) continue;
        final end = value.indexOf('\n', start + 3);
        final title = value.substring(start + 3, end < 0 ? null : end);
        if (idByTitle[title] case final id?) byId.putIfAbsent(id, () => value);
      }
    }
    return byId[id];
  }

  /// Token estimate of INDEX.md, the part Claude reads up front.
  int get aiIndexTokens => estimateTokens(aiExport.files['$aiRoot/INDEX.md']!);

  /// Rewrites `AI/` (index, entries, inbox README). Runs after every AI
  /// vault change and once at startup.
  void exportAi() {
    final s = store;
    if (s == null) return;
    try {
      s.exportAi(aiExport);
    } on FileSystemException catch (e) {
      exportWarning = 'The AI folder is not up to date: ${e.message}';
    }
  }

  /// Rereads `AI/inbox/`: applies changes to existing entries (files with
  /// an `action:` line, see `core/ai_changes.dart`), then lists the
  /// suggestions for new entries.
  void refreshProposals() {
    final s = store;
    if (s == null) return;
    _applyAiChanges(s);
    try {
      proposals = s.readProposals();
    } on FileSystemException {
      proposals = [];
    }
    notifyListeners();
  }

  void _applyAiChanges(VaultStore s) {
    final done = <String>[];
    final failed = <String>[];
    for (final file in s.pendingDrops(from: s.aiInbox)) {
      final String text;
      try {
        text = file.readAsStringSync();
      } on Exception {
        continue; // still being written; the next look gets it
      }
      String? reason;
      String? previous;
      try {
        final change = AiChange.parse(text);
        if (change == null) continue; // a suggestion, listed below
        final result = change.applyTo(ai);
        done.add(result.summary);
        previous = result.previous;
      } on FormatException catch (e) {
        reason = e.message;
      } on AiVaultError catch (e) {
        reason = e.message;
      }
      if (reason != null) {
        failed.add('${file.uri.pathSegments.last} ($reason)');
      }
      s.finishDrop(file, reason: reason, into: s.aiInbox, previous: previous);
    }
    if (done.isEmpty && failed.isEmpty) return;
    showNotice(
      [
        if (done.isNotEmpty) 'AI slipbox: ${done.join('; ')}.',
        if (failed.isNotEmpty)
          'Not applied (kept in AI/inbox/failed): ${failed.join('; ')}.',
      ].join(' '),
    );
  }

  /// Adds a suggestion as an entry ([edited] replaces its fields if given)
  /// and files the suggestion away. Throws [AiVaultError] if unusable.
  AiEntry acceptProposal(AiProposal p) {
    final e = ai.add(
      kind: p.kind,
      title: p.title,
      hook: p.hook,
      body: p.body,
      tags: p.tags,
      fromAssistant: true,
      folder: p.folder,
    );
    // Link the titles it named that exist; others are ignored.
    for (final title in p.related) {
      final target = ai.entries
          .where((x) => x.title.toLowerCase() == title.toLowerCase())
          .firstOrNull;
      if (target != null && target.id != e.id) ai.link(e.id, target.id);
    }
    _finish(p);
    openAiEntryId = e.id;
    notifyListeners();
    return e;
  }

  void discardProposal(AiProposal p) {
    _finish(p);
    notifyListeners();
  }

  void _finish(AiProposal p) {
    proposals = [...proposals]..remove(p);
    try {
      store?.finishProposal(p.fileName);
    } on FileSystemException {
      // Left in the inbox; it shows again on the next refresh.
    }
  }

  // Saving

  /// Last save failure, shown in the UI until a later save succeeds.
  String? saveError;

  // A save waiting for the current action to finish. One action can change
  // the vault many times (moving 50 selected notes is 50 changes), and each
  // save rewrites the whole vault.json and rebuilds the Markdown copy, so
  // every change made in one turn of the event loop shares one save. The
  // timer has no delay: it runs as soon as the action returns, so there is
  // no window in which a change sits unsaved.
  Timer? _saveTimer;
  Timer? _aiSaveTimer;

  /// Set while vault.json on disk was changed outside the app into
  /// something it cannot read: saves stop (with this as the save banner)
  /// so the app never writes over that file. Fixing or restoring the file
  /// reloads the slipbox, which clears it.
  String? holdSaves;

  /// Forgets a save still waiting, without writing it. Used when the
  /// slipbox is reloaded because vault.json changed outside the app: the
  /// file on disk wins, and this state is about to be thrown away.
  void dropPendingSaves() {
    _saveTimer?.cancel();
    _saveTimer = null;
  }

  /// Writes any change still waiting for its save. Runs on its own right
  /// after each action; call it before anything that must see the files
  /// up to date (switching slipboxes, closing).
  void flushSaves() {
    if (_saveTimer case final t?) {
      t.cancel();
      _saveTimer = null;
      _save();
    }
    if (_aiSaveTimer case final t?) {
      t.cancel();
      _aiSaveTimer = null;
      _saveAi();
    }
  }

  /// Saves the vault and brings the Markdown copy in step, once per action
  /// (see [flushSaves]). Writes are atomic.
  void _save() {
    final s = store;
    if (s == null) return;
    if (holdSaves case final reason?) {
      saveError = reason;
      return;
    }
    try {
      s.save(vault);
      saveError = null;
    } on FileSystemException catch (e) {
      saveError = 'Could not save to ${s.vaultFile.path}: ${e.message}';
      return; // no export of changes that were not saved
    }
    exportMarkdown();
  }

  /// Problem with the Markdown copy in `Notes/`, if any. The vault itself
  /// is saved; only the copy is behind.
  String? exportWarning;

  /// Builds the Markdown copy on a background isolate ([MarkdownWorker])
  /// instead of on the UI thread. On in the app (set by `main` and
  /// `VaultRoot`); off in tests, which read `Notes/` straight after an
  /// action.
  bool backgroundExport = false;
  MarkdownWorker? _worker;
  bool _disposed = false;

  /// Completes when the background Markdown copy has caught up (at once
  /// when it runs in the foreground).
  Future<void> get exportIdle => _worker?.idle ?? Future.value();

  /// Brings `Notes/` in step with the vault (one .md per note, in the
  /// app's folders). Runs after every save and once at startup.
  void exportMarkdown() {
    final s = store;
    if (s == null) return;
    if (backgroundExport) {
      final worker = _worker ??= MarkdownWorker(
        s.dir.path,
        onResult: _exported,
      );
      worker.export(s.savedText ?? jsonEncode(vault.toJson()));
      return;
    }
    try {
      final skipped = s.exportMarkdown(vault);
      exportWarning = skipped.isEmpty
          ? null
          : 'Not written to the Markdown copy, because a file you made has '
                'the same name: ${skipped.join(', ')}';
    } on FileSystemException catch (e) {
      exportWarning =
          'The Markdown copy in ${s.notesDir.path} is not up to date: '
          '${e.message}';
    }
  }

  void _exported(List<String> skipped, String? error) {
    if (_disposed) return;
    final warning =
        error ??
        (skipped.isEmpty
            ? null
            : 'Not written to the Markdown copy, because a file you made has '
                  'the same name: ${skipped.join(', ')}');
    if (warning == exportWarning) return;
    exportWarning = warning;
    notifyListeners();
  }

  /// One-off message shown in a dismissible banner (for example, the
  /// chosen vault folder was missing at startup).
  String? notice;

  void showNotice(String message) {
    notice = message;
    notifyListeners();
  }

  /// Applies the notes and changes waiting in the slipbox's `Capture/`
  /// folder (Claude Code's /ms skill write them), each through
  /// the Vault, then moves the file to `Capture/done/` (with the previous
  /// text of what it changed beside it), or `Capture/failed/` with the
  /// reason. A permanent or literature draft is parked in `Capture/drafts/`
  /// for the owner to review ([noteDrafts]). What happened shows in the
  /// notice banner. Returns how many were applied.
  int importDrops() {
    final s = store;
    if (s == null || holdSaves != null) return 0;
    final done = <String>[];
    final failed = <String>[];
    var drafted = 0;
    for (final file in s.pendingDrops()) {
      final String text;
      try {
        text = file.readAsStringSync();
      } on Exception {
        continue; // still being written; the next look gets it
      }
      final name = file.uri.pathSegments.last;
      String? reason;
      DropResult? result;
      try {
        result = CaptureDrop.parse(text).applyTo(vault);
      } on VaultRuleError catch (e) {
        reason = e.message;
      } on FormatException catch (e) {
        reason = e.message;
      }
      if (result?.draft case final draft?) {
        try {
          s.parkDraft(file, draft.toText());
          drafted++;
        } on FileSystemException {
          continue; // the next look tries again
        }
        continue;
      }
      if (reason != null) failed.add('$name ($reason)');
      if (result != null) done.add(result.summary);
      s.finishDrop(file, reason: reason, previous: result?.previous);
    }
    refreshDrafts();
    if (done.length + drafted + failed.length == 0) return 0;
    final summary = done.length <= 3
        ? done.join('; ')
        : '${done.length} changes (listed in Capture/done)';
    showNotice(
      [
        if (done.isNotEmpty) 'From Capture: $summary.',
        if (drafted > 0)
          drafted == 1
              ? 'A note draft waits for you at the top of the Inbox.'
              : '$drafted note drafts wait for you at the top of the Inbox.',
        if (failed.isNotEmpty)
          'Not applied (kept in Capture/failed): ${failed.join('; ')}.',
      ].join(' '),
    );
    return done.length;
  }

  // Note drafts

  /// Permanent and literature notes Claude drafted (`Capture/drafts/`),
  /// oldest first. Nothing is in the vault until the owner saves one.
  List<PendingDraft> noteDrafts = const [];

  /// The draft open in Promote, if any; [PromoteView] starts from it.
  PendingDraft? reviewing;

  /// Rereads `Capture/drafts/`. A draft whose note is gone is filed in
  /// `Capture/failed/` with the reason.
  void refreshDrafts() {
    final s = store;
    if (s == null) return;
    final list = <PendingDraft>[];
    for (final file in s.pendingDrafts()) {
      NoteDraft? draft;
      try {
        draft = NoteDraft.parse(file.readAsStringSync());
      } on Exception {
        continue;
      }
      final source = draft == null ? null : vault.byId(draft.sourceId);
      if (draft == null || source == null) {
        s.finishDrop(
          file,
          reason: draft == null
              ? 'Not a note draft'
              : 'The note it was drafted from is gone',
        );
        continue;
      }
      list.add(PendingDraft(file.path, draft));
    }
    noteDrafts = List.unmodifiable(list);
    if (reviewing != null && !list.any((d) => d.path == reviewing!.path)) {
      reviewing = null;
    }
    notifyListeners();
  }

  /// Opens a permanent-note draft in Promote, filled in. Literature drafts
  /// open in the literature dialog, which the UI shows.
  void reviewDraft(PendingDraft d) {
    if (d.draft.kind != DraftKind.permanent) return;
    if (!_guard(() => reviewDraft(d))) return;
    startPromote(d.draft.sourceId);
    if (promotingNoteId == d.draft.sourceId) {
      reviewing = d;
      notifyListeners();
    }
  }

  /// Files [d] away: saved (its keywords and folder go to [saved]) or
  /// dropped (null).
  void finishNoteDraft(PendingDraft d, {Note? saved}) {
    if (saved != null) {
      if (d.draft.keywords.isNotEmpty) {
        vault.addKeywords(saved.id, d.draft.keywords);
      }
      final folder = d.draft.folder;
      if (folder != null) {
        try {
          vault.moveToFolder(saved.id, Vault.normaliseFolder(folder));
        } on VaultRuleError {
          // A bad folder name leaves the note where it is.
        }
      }
    }
    if (reviewing?.path == d.path) reviewing = null;
    store?.finishDraft(File(d.path));
    refreshDrafts();
  }

  void dismissNotice() {
    notice = null;
    notifyListeners();
  }

  /// Opens the vault in [path], first copying the current vault there when
  /// [copy] is true. Set by the app root, which swaps in a fresh AppState;
  /// returns an error message, or null on success. Null in tests.
  Future<String?> Function(String path, {required bool copy})? openVaultAt;

  String get vaultName => store?.name ?? 'Slipbox';

  /// The slipboxes the app knows, and switching between them; set by
  /// `VaultRoot`. Null in tests that build an [AppState] on its own.
  SlipboxHub? slipboxes;

  /// Absolute path for a stored path (relative paths live in the vault).
  String resolvePath(String path) => store?.resolve(path) ?? path;

  /// Copies a picked file into the vault and returns the stored path. With
  /// no store (tests), the original path is kept.
  String importFile(String path) => store?.importFile(path) ?? path;

  // Unsaved drafts (editor, promote view)

  bool Function()? _draftIsDirty;
  Object? _draftOwner;

  /// Action held back because it would throw away unsaved text. The shell
  /// shows a confirmation while this is set.
  VoidCallback? pendingDiscard;

  void registerDraft(Object owner, bool Function() isDirty) {
    _draftOwner = owner;
    _draftIsDirty = isDirty;
  }

  void unregisterDraft(Object owner) {
    if (_draftOwner != owner) return;
    _draftOwner = null;
    _draftIsDirty = null;
    _lastDirty = false; // no notify: this runs during widget disposal
  }

  void _dropDraft() {
    _draftOwner = null;
    _draftIsDirty = null;
    _lastDirty = false;
  }

  /// True while the editor or promote view holds unsaved text. Shown as a
  /// dot in the title bar.
  bool get hasUnsavedText => _draftIsDirty?.call() ?? false;
  bool _lastDirty = false;

  /// Called by draft owners on every keystroke. Notifies only when the
  /// unsaved state flips, so typing does not rebuild the app.
  void draftEdited() {
    final dirty = hasUnsavedText;
    if (dirty == _lastDirty) return;
    _lastDirty = dirty;
    notifyListeners();
  }

  /// True if [action] may run now. Otherwise parks it for confirmation.
  bool _guard(VoidCallback action) {
    if (_draftIsDirty?.call() ?? false) {
      pendingDiscard = action;
      notifyListeners();
      return false;
    }
    return true;
  }

  /// Runs [action] now, or after Discard if there is unsaved text.
  void runGuarded(VoidCallback action) {
    if (_guard(action)) action();
  }

  void confirmDiscard() {
    final action = pendingDiscard;
    pendingDiscard = null;
    _dropDraft();
    action?.call();
    notifyListeners();
  }

  void keepEditing() {
    pendingDiscard = null;
    notifyListeners();
  }

  Section section = Section.capture;
  String? openNoteId;
  bool sidebarExpanded = true;

  /// True when the native title bar is hidden and the app draws its own
  /// (set by main on Windows). Off in tests unless a test turns it on.
  bool customTitleBar = false;

  /// Whether the list pane shows beside an open note. Hiding it gives the
  /// note more room; with no note open the list always shows.
  bool listVisible = true;

  void toggleList() {
    listVisible = !listVisible;
    notifyListeners();
  }

  Section _sectionBeforeGraph = Section.notes;

  /// Title bar's graph button: into the Graph section, or back out of it.
  void toggleGraphSection() {
    if (section == Section.graph) {
      section = _sectionBeforeGraph;
    } else {
      _sectionBeforeGraph = section;
      section = Section.graph;
    }
    notifyListeners();
  }

  // Pane sizes, adjustable by dragging the seams. Not persisted yet.
  static const sidebarWidthDefault = 240.0;
  static const listWidthDefault = 360.0;
  static const listWidthMin = 260.0;

  double sidebarWidth = sidebarWidthDefault;
  double listWidth = listWidthDefault;

  /// Editor's share of the editor/preview area (0.2 to 0.8).

  /// True while a seam is being dragged; turns off resize animations.
  bool resizing = false;

  void setResizing(bool value) {
    resizing = value;
    notifyListeners();
  }

  static const sidebarWidthMin = 180.0;
  static const sidebarWidthMax = 420.0;

  /// Dragging the sidebar seam below this width folds it to icons; dragging
  /// the icon strip past it opens it again.
  static const sidebarCollapseAt = 130.0;

  // Unclamped width under the cursor during a sidebar drag.
  double _sidebarDragWidth = 0;

  void startSidebarDrag({required double currentWidth}) {
    _sidebarDragWidth = currentWidth;
    setResizing(true);
  }

  void resizeSidebar(double dx) {
    _sidebarDragWidth += dx;
    if (_sidebarDragWidth < sidebarCollapseAt) {
      sidebarExpanded = false;
    } else {
      sidebarExpanded = true;
      sidebarWidth = _sidebarDragWidth.clamp(sidebarWidthMin, sidebarWidthMax);
    }
    notifyListeners();
  }

  /// [max] comes from the layout so the note pane keeps a usable width.
  void resizeList(double dx, {required double max}) {
    listWidth = (math.min(listWidth, max) + dx).clamp(listWidthMin, max);
    notifyListeners();
  }

  /// Editors show plain Markdown (Source) instead of the Live editor.
  /// Shared by every editor and remembered between runs.
  bool sourceMode = false;

  void setSourceMode(bool value) {
    if (sourceMode == value) return;
    sourceMode = value;
    notifyListeners();
  }

  void resetSidebarWidth() {
    sidebarWidth = sidebarWidthDefault;
    sidebarExpanded = true;
    notifyListeners();
  }

  void resetListWidth() {
    listWidth = listWidthDefault;
    notifyListeners();
  }

  /// Note pane shows the local graph instead of the note text.
  bool showGraph = false;

  /// How many links out from the open note the local graph reaches (1 or 2).
  int graphDepth = 1;

  /// Links and Backlinks under a note: folded to one line by default, so
  /// the text (with its inline links) comes first. Not saved between runs.
  bool linksExpanded = false;

  void setLinksExpanded(bool value) {
    if (linksExpanded == value) return;
    linksExpanded = value;
    notifyListeners();
  }

  /// Folded folders in the Sources and Literature lists, as
  /// `section:folder`. Not saved between runs.
  // Fleeting notes start folded on the Folders page: they live in the
  // inbox and would push the filed notes down.
  final collapsedListFolders = <String>{'folders:@fleeting'};

  bool isListFolderCollapsed(Section s, String folder) =>
      collapsedListFolders.contains('${s.name}:$folder');

  void toggleListFolder(Section s, String folder) {
    final key = '${s.name}:$folder';
    if (!collapsedListFolders.remove(key)) collapsedListFolders.add(key);
    notifyListeners();
  }

  /// Moves notes into [folder] (null: out of every folder). Used by
  /// dragging rows onto a folder in a list.
  void moveNotesToFolder(Iterable<String> ids, String? folder) {
    for (final id in ids) {
      vault.moveToFolder(id, folder);
    }
  }

  // PDF reader

  /// Absolute path of the PDF open in the in-app reader, if any.
  String? openPdfPath;

  /// Title shown above the PDF (a source's title, or the file name).
  String? openPdfTitle;

  void openPdf(String absolutePath, {String? title}) {
    openPdfPath = absolutePath;
    openPdfTitle = title;
    notifyListeners();
  }

  void closePdf() {
    openPdfPath = null;
    openPdfTitle = null;
    notifyListeners();
  }

  /// Opens a link clicked in a note: a note link (`note:<id>`) opens that
  /// note (nothing happens if it no longer exists), PDFs open in the in-app
  /// reader, anything else (web pages, other files) in its system app.
  void openLink(String target) {
    final noteId = noteIdOf(target);
    if (noteId != null) {
      if (vault.byId(noteId) != null) open(noteId);
      return;
    }
    final isWeb = target.startsWith('http://') || target.startsWith('https://');
    if (!isWeb && target.toLowerCase().endsWith('.pdf')) {
      openPdf(target);
    } else {
      files.open(target);
    }
  }

  // Folders

  /// Folder shown on the Folders page; null is the top level.
  /// Folder menu > Open: the Folders page, with [folder] and the folders
  /// above it unfolded.
  void showFolder(String? folder) {
    section = Section.folders;
    if (folder != null) {
      // Unfold it in every kind's section, and the sections themselves.
      final pre = '${Section.folders.name}:';
      final parts = folder.split('/');
      final paths = [
        for (var i = 1; i <= parts.length; i++) parts.sublist(0, i).join('/'),
      ];
      collapsedListFolders.removeWhere((k) {
        if (!k.startsWith(pre)) return false;
        final key = k.substring(pre.length);
        final path = key.contains('|') ? key.split('|').last : key;
        return paths.contains(path) ||
            (key.startsWith('@') && !key.contains('|'));
      });
    }
    notifyListeners();
  }

  // Capture

  /// Text typed on the Capture page, kept here so it survives moving to
  /// another screen and back. Not saved to disk.
  String captureDraft = '';

  /// Saves a fleeting note to the inbox. Every `#word` in the text becomes
  /// a keyword (the text keeps it), plus any in [keywords]. Returns null if
  /// [text] is blank.
  Note? captureNote(String text, {Iterable<String> keywords = const []}) {
    final body = text.trim();
    if (body.isEmpty) return null;
    final note = vault.capture(body);
    final all = {...inlineTags(body), ...keywords};
    if (all.isNotEmpty) vault.addKeywords(note.id, all);
    return note;
  }

  /// The quick capture popup: one line, Enter saves, from any screen.
  bool quickCaptureOpen = false;

  void openQuickCapture() {
    quickCaptureOpen = true;
    notifyListeners();
  }

  void closeQuickCapture() {
    quickCaptureOpen = false;
    notifyListeners();
  }

  // Global graph

  /// Note types shown in the global graph. Fleeting notes start hidden:
  /// they are temporary and would crowd out the permanent web.
  final Set<NoteType> graphTypes = {
    NoteType.permanent,
    NoteType.literature,
    NoteType.reference,
  };

  /// The Graph page shows the AI vault instead of the notes.
  bool graphShowsAi = false;

  void setGraphShowsAi(bool v) {
    graphShowsAi = v;
    notifyListeners();
  }

  /// Whether notes with no links appear in the global graph.
  bool graphShowUnlinked = true;

  void toggleGraphType(NoteType t) {
    if (!graphTypes.remove(t)) graphTypes.add(t);
    notifyListeners();
  }

  void toggleGraphUnlinked() {
    graphShowUnlinked = !graphShowUnlinked;
    notifyListeners();
  }

  /// Notes in the global graph, after the type and unlinked filters.
  List<Note> graphNotes() {
    final linked = <String>{
      for (final l in vault.links) ...[l.fromId, l.toId],
    };
    return vault.notes
        .where(
          (n) =>
              graphTypes.contains(n.type) &&
              (graphShowUnlinked || linked.contains(n.id)),
        )
        .toList();
  }

  /// Width of the note pane beside the global graph.
  static const graphPaneWidthDefault = 440.0;
  static const graphPaneWidthMin = 340.0;
  double graphPaneWidth = graphPaneWidthDefault;

  /// Dragging the seam right ([dx] > 0) narrows the pane.
  void resizeGraphPane(double dx, {required double max}) {
    graphPaneWidth = (math.min(graphPaneWidth, max) - dx).clamp(
      graphPaneWidthMin,
      max,
    );
    notifyListeners();
  }

  void resetGraphPaneWidth() {
    graphPaneWidth = graphPaneWidthDefault;
    notifyListeners();
  }

  final List<String> _favourites = [];
  final List<String> _recent = [];
  static const _recentLimit = 8;

  List<Note> get favourites => _resolve(_favourites);
  List<Note> get recent => _resolve(_recent);
  Note? get openNote => openNoteId == null ? null : vault.byId(openNoteId!);

  List<Note> _resolve(List<String> ids) => [
    for (final id in ids) ?vault.byId(id),
  ];

  /// [Section.settings] is not a page: it opens the settings window over
  /// whatever is showing.
  void select(Section s) {
    if (s == Section.settings) {
      openSettings();
      return;
    }
    section = s;
    selectedIds.clear();
    searchFolder = null;
    notifyListeners();
  }

  // Drafts (outlines of permanent notes; the reassemble step)

  /// The draft open on the Drafts page; null shows the list of drafts.
  String? openOutlineId;

  void openOutline(String? id) {
    openOutlineId = id;
    notifyListeners();
  }

  /// Writes the draft to `Writing/` and shows it in the file manager.
  /// Returns the file's path, or null with no slipbox folder (tests, demo).
  String? exportOutline(String id) {
    final o = vault.outlineById(id);
    final s = store;
    if (o == null || s == null) return null;
    final file = s.exportDraft(draftFileName(o), buildDraftMarkdown(vault, o));
    files.reveal(file.path);
    return file.path;
  }

  // Selection in note lists

  /// Notes picked with Ctrl or Shift in a list, for the right-click menu.
  /// Empty means "just the open note": a plain click opens a note without
  /// building a selection.
  final Set<String> selectedIds = {};
  String? _selectionAnchor;

  /// A click on a note in a list showing [order]. Plain: open it (and
  /// forget any selection). [toggle] (Ctrl): add or remove it. [range]
  /// (Shift): select everything from the last clicked note to it.
  void clickNote(
    String id,
    List<String> order, {
    bool toggle = false,
    bool range = false,
  }) {
    final anchor = _selectionAnchor;
    if (range && anchor != null && order.contains(anchor)) {
      final a = order.indexOf(anchor);
      final b = order.indexOf(id);
      if (!toggle) selectedIds.clear();
      selectedIds.addAll(order.sublist(math.min(a, b), math.max(a, b) + 1));
      notifyListeners();
      return;
    }
    _selectionAnchor = id;
    if (toggle || range) {
      // The open note counts as selected when a selection starts.
      final open = openNoteId;
      if (selectedIds.isEmpty && open != null && order.contains(open)) {
        selectedIds.add(open);
      }
      if (!selectedIds.remove(id)) selectedIds.add(id);
      notifyListeners();
      return;
    }
    selectedIds.clear();
    open(id);
  }

  /// The notes a right-click on [id] acts on: the selection if [id] is in
  /// it, else just [id] (which then becomes the selection).
  List<String> selectionFor(String id) {
    if (!selectedIds.contains(id)) {
      selectedIds
        ..clear()
        ..add(id);
      _selectionAnchor = id;
      notifyListeners();
    }
    return selectedIds.toList();
  }

  bool isSelected(String id) =>
      selectedIds.contains(id) || (selectedIds.isEmpty && openNoteId == id);

  void selectAll(Iterable<String> ids) {
    selectedIds
      ..clear()
      ..addAll(ids);
    notifyListeners();
  }

  void clearSelection() {
    if (selectedIds.isEmpty) return;
    selectedIds.clear();
    notifyListeners();
  }

  /// Deletes notes of any type, with their links (the UI confirms first).
  /// An open, edited or promoted note among them is closed without asking:
  /// its unsaved text goes with it.
  void deleteNotes(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.contains(openNoteId) ||
        set.contains(editingNoteId) ||
        set.contains(promotingNoteId)) {
      openNoteId = null;
      editingNoteId = null;
      promotingNoteId = null;
    }
    _favourites.removeWhere(set.contains);
    _recent.removeWhere(set.contains);
    selectedIds.removeAll(set);
    vault.deleteNotes(set);
    notifyListeners();
  }

  /// Settings window, shown over the app like Obsidian's.
  bool settingsOpen = false;

  void openSettings() {
    settingsOpen = true;
    notifyListeners();
  }

  void closeSettings() {
    settingsOpen = false;
    notifyListeners();
  }

  // Promotion

  /// Note being promoted to a permanent note, if any. The Promote view
  /// replaces the note pane body while this is set.
  String? promotingNoteId;

  static bool canPromote(Note n) =>
      n.type == NoteType.fleeting || n.type == NoteType.literature;

  void startPromote(String id) {
    final n = vault.byId(id);
    if (n == null || !canPromote(n)) return;
    if (!_guard(() => startPromote(id))) return;
    open(id);
    promotingNoteId = id;
    showGraph = false;
    notifyListeners();
  }

  void cancelPromote() {
    promotingNoteId = null;
    reviewing = null; // the draft stays in the Inbox
    notifyListeners();
  }

  /// Creates the permanent note (a new note; the source is untouched) and
  /// opens it. Throws [VaultRuleError] if a method rule is broken.
  Note promote(
    String sourceId, {
    required String title,
    required String body,
    required Map<String, String> linksTo,
  }) {
    final note = vault.promote(
      sourceId,
      title: title,
      body: body,
      linksTo: linksTo,
    );
    promotingNoteId = null;
    _dropDraft(); // saved, so nothing to protect
    if (reviewing case final d? when d.draft.sourceId == sourceId) {
      finishNoteDraft(d, saved: note);
    }
    open(note.id);
    return note;
  }

  // Search

  /// Current search text. `#word` searches keywords instead of text.
  String searchQuery = '';

  void setSearchQuery(String q) {
    searchQuery = q;
    notifyListeners();
  }

  /// Jumps to Search with [q] filled in, e.g. `#learning` from a keyword chip.
  void searchFor(String q) {
    searchQuery = q;
    searchFolder = null;
    section = Section.search;
    notifyListeners();
  }

  /// Limits Search to one folder and its subfolders (Search in folder on
  /// the Folders page). Cleared when leaving Search.
  String? searchFolder;

  void searchInFolder(String folder) {
    searchQuery = '';
    searchFolder = folder;
    section = Section.search;
    selectedIds.clear();
    notifyListeners();
  }

  void clearSearchFolder() {
    searchFolder = null;
    notifyListeners();
  }

  /// Matches for [searchQuery]; within [searchFolder] if set, where an
  /// empty query lists the whole folder.
  List<Note> searchResults() {
    final q = searchQuery.trim();
    final folder = searchFolder;
    final hasQuery = q.isNotEmpty && q != '#';
    if (folder != null) {
      final inside = {
        for (final n in vault.notesIn(folder, recursive: true)) n.id,
      };
      final pool = !hasQuery
          ? vault.notesIn(folder, recursive: true)
          : q.startsWith('#')
          ? vault.searchKeyword(q.substring(1))
          : vault.search(q);
      return pool.where((n) => inside.contains(n.id)).toList();
    }
    if (q.startsWith('#')) return vault.searchKeyword(q.substring(1));
    return vault.search(q);
  }

  // Sources and their PDFs

  /// Creates a reference note, attaches [pdfPath] if given, and opens it in
  /// Sources. Throws [VaultRuleError] (e.g. duplicate citation key).
  /// The PDF is copied into the vault first, so a failed copy creates
  /// nothing.
  Note addSource(Citation citation, {String? pdfPath}) {
    // Same check the vault makes, done first so a duplicate copies nothing.
    if (vault.findReference(citation.citationKey) != null) {
      throw VaultRuleError(
        'Reference ${citation.citationKey} already exists; '
        'one source, one reference note',
      );
    }
    final stored = pdfPath == null ? null : importFile(pdfPath);
    final ref = vault.addReference(citation);
    if (stored != null) vault.attachPdf(ref.id, stored);
    section = Section.sources;
    open(ref.id);
    return ref;
  }

  /// Picks a PDF and attaches it to [referenceId]. Returns false if the
  /// picker was cancelled.
  Future<bool> pickAndAttachPdf(String referenceId) async {
    final path = await files.pickPdf();
    if (path == null) return false;
    vault.attachPdf(referenceId, importFile(path));
    return true;
  }

  /// Id of the note being edited, if any. Opening another note drops an
  /// unsaved edit.
  String? editingNoteId;

  void startEdit() {
    final note = openNote;
    if (note == null || !Vault.isEditable(note)) return;
    if (editingNoteId == note.id) return;
    if (!_guard(startEdit)) return;
    editingNoteId = note.id;
    _editStart = (body: note.body, linked: _linkedFrom(note.id));
    promotingNoteId = null;
    showGraph = false;
    notifyListeners();
  }

  /// The note's body and reasoned link targets when editing began, so
  /// links put in the text with Link note can follow the text.
  ({String body, Set<String> linked})? _editStart;

  Set<String> _linkedFrom(String id) => {
    for (final l in vault.outgoing(id))
      if (!Vault.isInternalReason(l.reason)) l.toId,
  };

  /// Leaves edit mode. Links made from the text while editing (Link note)
  /// are tentative: they stay only if the edit is saved with the inline
  /// link still in it. A saved edit that erases an inline link that was
  /// there before also removes its link. Links that must stay
  /// ([Vault.whyKeepLink]) are kept.
  void _leaveEdit({String? savedBody}) {
    final id = editingNoteId;
    final start = _editStart;
    editingNoteId = null;
    _editStart = null;
    if (id == null || start == null || vault.byId(id) == null) return;
    final inText = savedBody == null
        ? <String>{}
        : noteLinkIds(savedBody).toSet();
    final wasInText = noteLinkIds(start.body).toSet();
    for (final target in _linkedFrom(id)) {
      if (inText.contains(target)) continue;
      final madeNow = !start.linked.contains(target);
      final erased = savedBody != null && wasInText.contains(target);
      if (!madeNow && !erased) continue;
      if (vault.whyKeepLink(id, target) == null) vault.unlink(id, target);
    }
  }

  void cancelEdit() {
    _leaveEdit();
    notifyListeners();
  }

  /// Throws [VaultRuleError] if the edit breaks a rule; edit mode stays on.
  void saveEdit(String id, {String? title, required String body}) {
    vault.editNote(id, title: title, body: body);
    _dropDraft();
    _leaveEdit(savedBody: vault.byId(id)?.body ?? body);
    notifyListeners();
  }

  /// Opening another note leaves edit or promote mode; unsaved text there
  /// is protected by [_guard].
  void open(String id) {
    if (!_guard(() => open(id))) return;
    openNoteId = id;
    _leaveEdit();
    promotingNoteId = null;
    reviewing = null;
    _recent
      ..remove(id)
      ..insert(0, id);
    if (_recent.length > _recentLimit) _recent.removeLast();
    notifyListeners();
  }

  void closeNote() {
    if (!_guard(closeNote)) return;
    openNoteId = null;
    _leaveEdit();
    promotingNoteId = null;
    reviewing = null;
    notifyListeners();
  }

  bool isFavourite(String id) => _favourites.contains(id);

  void toggleFavourite(String id) {
    if (!_favourites.remove(id)) _favourites.add(id);
    notifyListeners();
  }

  void toggleSidebar() {
    sidebarExpanded = !sidebarExpanded;
    notifyListeners();
  }

  void toggleGraph() {
    showGraph = !showGraph;
    if (showGraph) _leaveEdit();
    notifyListeners();
  }

  void setGraphDepth(int depth) {
    graphDepth = depth;
    notifyListeners();
  }

  // Settings: preferences that survive a restart, saved to settings.json
  // beside the vault (not inside vault.json).

  /// Reading and editing text size, as a scale on the default.
  static const readingScaleMin = 0.8;
  static const readingScaleMax = 1.6;

  /// Slider steps of 5%.
  static const readingScaleSteps = 16;
  double readingScale = 1.0;

  /// Section shown when the app starts.
  static const startSections = [
    Section.capture,
    Section.inbox,
    Section.notes,
    Section.graph,
  ];
  Section startSection = Section.capture;

  /// Colour theme by id (`AppTheme.all` in ui/theme.dart; unknown ids fall
  /// back to the default there) and an accent that overrides the theme's
  /// own, as 0xRRGGBB. Kept as plain values so this file stays free of UI
  /// imports; `MarksourceApp` applies them.
  String themeId = 'paper';
  int? accent;

  void setTheme(String id) {
    themeId = id;
    notifyListeners();
  }

  void setAccent(int? rgb) {
    accent = rgb;
    notifyListeners();
  }

  void setReadingScale(double v) {
    final snapped = _round2(v.clamp(readingScaleMin, readingScaleMax));
    if (snapped == readingScale) return;
    readingScale = snapped;
    notifyListeners();
  }

  /// Two decimals, so slider steps compare equal (0.8 + 0.1 is not 0.9).
  static double _round2(double v) => (v * 100).round() / 100;

  /// Fonts by family name: interface (empty for the system's), text
  /// (reading and writing) and code. Choices live in `Fonts` (ui/theme.dart);
  /// any name is accepted, and a missing font falls back on its own.
  String interfaceFont = '';
  String textFont = 'Georgia';
  String codeFont = 'Consolas';

  void setFonts({String? interface, String? text, String? code}) {
    interfaceFont = interface ?? interfaceFont;
    textFont = text ?? textFont;
    codeFont = code ?? codeFont;
    notifyListeners();
  }

  /// Scales the whole interface, like a browser's zoom.
  /// 80% to 150% in steps of 10%.
  static final zoomLevels = [for (var i = 8; i <= 15; i++) i / 10];
  double zoom = 1.0;

  /// The nearest level to [z], so any saved or slider value lands on one.
  static double nearestZoom(double z) =>
      zoomLevels.reduce((a, b) => (a - z).abs() <= (b - z).abs() ? a : b);

  void setZoom(double z) {
    final level = nearestZoom(z);
    if (level == zoom) return;
    zoom = level;
    notifyListeners();
  }

  /// One zoom step in or out ([step] +1 or -1), for Ctrl+= and Ctrl+-.
  void stepZoom(int step) {
    final i = zoomLevels.indexOf(zoom) + step;
    if (i >= 0 && i < zoomLevels.length) setZoom(zoomLevels[i]);
  }

  /// A narrow strip of action icons on the left edge (quick capture, add a
  /// reference note, search, graph, guide), like Obsidian's ribbon.
  bool showRibbon = false;

  void setShowRibbon(bool on) {
    showRibbon = on;
    notifyListeners();
  }

  /// Line numbers in a gutter beside the text while writing (Live and
  /// Source), so a line can be found and referred to.
  bool lineNumbers = true;

  void setLineNumbers(bool on) {
    lineNumbers = on;
    notifyListeners();
  }

  /// Off: no animations anywhere (Settings > Display > Animations). App-wide.
  bool animations = true;

  void setAnimations(bool on) {
    animations = on;
    notifyListeners();
  }

  /// A box around display formulas and worked solutions (`$$`).
  bool boxFormulas = true;

  void setBoxFormulas(bool on) {
    boxFormulas = on;
    notifyListeners();
  }

  /// How wide note text runs in the reading view: 'readable' (about 70
  /// characters a line), 'wide' or 'full' (the whole pane).
  String textWidth = 'full';

  static const textWidths = [
    ('readable', 'Readable'),
    ('wide', 'Wide'),
    ('full', 'Full width'),
  ];

  /// The reading view's text width limit for [textWidth].
  double get textMaxWidth => switch (textWidth) {
    'readable' => 640,
    'wide' => 960,
    _ => double.infinity,
  };

  void setTextWidth(String width) {
    if (!textWidths.any((w) => w.$1 == width)) return;
    textWidth = width;
    notifyListeners();
  }

  /// Shortcuts the user changed: action name (`HotkeyAction` in
  /// ui/hotkeys.dart) -> encoded key, '' for none. Missing means default.
  Map<String, String> hotkeys = {};

  /// Sets [action]'s shortcut ([encoded] '' for none, null for the
  /// default). [clear] loses its shortcut first (it had the same key).
  void setHotkey(String action, String? encoded, {String? clear}) {
    hotkeys = {...hotkeys};
    if (clear != null) hotkeys[clear] = '';
    if (encoded == null) {
      hotkeys.remove(action);
    } else {
      hotkeys[action] = encoded;
    }
    notifyListeners();
  }

  void resetHotkeys() {
    hotkeys = {};
    notifyListeners();
  }

  /// How dates are written, by id (`Dates.choices` in ui/format.dart).
  String dateFormat = 'day-month';

  void setDateFormat(String id) {
    dateFormat = id;
    notifyListeners();
  }

  /// Which graphics processor the app asks Windows for: 'auto', 'low'
  /// (power saving, an integrated GPU) or 'high' (performance, a dedicated
  /// one). Read by the Windows runner from the app config at start, so a
  /// change applies after a restart. Rendering always uses the GPU; the
  /// engine falls back to software by itself when there is none.
  String gpuPreference = 'auto';

  static const gpuPreferences = ['auto', 'low', 'high'];

  void setGpuPreference(String value) {
    if (!gpuPreferences.contains(value)) return;
    gpuPreference = value;
    notifyListeners();
  }

  void setStartSection(Section s) {
    startSection = s;
    notifyListeners();
  }

  /// Pane sizes and visibility back to their defaults.
  void resetLayout() {
    sidebarWidth = sidebarWidthDefault;
    sidebarExpanded = true;
    listWidth = listWidthDefault;
    listVisible = true;
    graphPaneWidth = graphPaneWidthDefault;
    notifyListeners();
  }

  Map<String, Object?> settingsToJson() => {
    'version': 1,
    'readingScale': readingScale,
    'startSection': startSection.name,
    'theme': themeId,
    'accent': accent,
    'sidebarWidth': sidebarWidth,
    'sidebarExpanded': sidebarExpanded,
    'listWidth': listWidth,
    'listVisible': listVisible,
    'sourceMode': sourceMode,
    'graphPaneWidth': graphPaneWidth,
    'graphDepth': graphDepth,
    'graphTypes': [for (final t in graphTypes) t.name],
    'graphShowUnlinked': graphShowUnlinked,
    'gpu': gpuPreference,
    'interfaceFont': interfaceFont,
    'textFont': textFont,
    'codeFont': codeFont,
    'zoom': zoom,
    'showRibbon': showRibbon,
    'lineNumbers': lineNumbers,
    'boxFormulas': boxFormulas,
    'animations': animations,
    'textWidth': textWidth,
    'dateFormat': dateFormat,
    'hotkeys': hotkeys,
    'favourites': _favourites,
    'recent': _recent,
  };

  /// Applies saved settings. Lenient: anything missing or malformed keeps
  /// its default. Opens the start section.
  void applySettings(Map<String, Object?> json) {
    double? number(String k) =>
        (json[k] is num) ? (json[k] as num).toDouble() : null;
    bool? flag(String k) => json[k] is bool ? json[k] as bool : null;
    List<String> strings(String k) =>
        json[k] is List ? (json[k] as List).whereType<String>().toList() : [];

    final scale = number('readingScale');
    // Out of range means a broken file: keep the default, do not clamp.
    if (scale != null && scale >= readingScaleMin && scale <= readingScaleMax) {
      readingScale = _round2(scale);
    }
    startSection =
        startSections
            .where((s) => s.name == json['startSection'])
            .firstOrNull ??
        startSection;
    section = startSection;
    if (json['theme'] case final String id) themeId = id;
    if (json['accent'] case final int rgb when rgb >= 0 && rgb <= 0xFFFFFF) {
      accent = rgb;
    }
    sidebarWidth = (number('sidebarWidth') ?? sidebarWidth).clamp(
      sidebarWidthMin,
      sidebarWidthMax,
    );
    sidebarExpanded = flag('sidebarExpanded') ?? sidebarExpanded;
    listWidth = math.max(number('listWidth') ?? listWidth, listWidthMin);
    listVisible = flag('listVisible') ?? listVisible;
    sourceMode = flag('sourceMode') ?? sourceMode;
    graphPaneWidth = math.max(
      number('graphPaneWidth') ?? graphPaneWidth,
      graphPaneWidthMin,
    );
    final depth = json['graphDepth'];
    if (depth == 1 || depth == 2) graphDepth = depth as int;
    if (json['graphTypes'] is List) {
      graphTypes
        ..clear()
        ..addAll(
          NoteType.values.where((t) => strings('graphTypes').contains(t.name)),
        );
    }
    graphShowUnlinked = flag('graphShowUnlinked') ?? graphShowUnlinked;
    if (json['gpu'] case final String g when gpuPreferences.contains(g)) {
      gpuPreference = g;
    }
    String? font(String k) =>
        json[k] is String && (json[k] as String).length <= 64
        ? json[k] as String
        : null;
    interfaceFont = font('interfaceFont') ?? interfaceFont;
    final text = font('textFont');
    if (text != null && text.isNotEmpty) textFont = text;
    final code = font('codeFont');
    if (code != null && code.isNotEmpty) codeFont = code;
    final z = number('zoom');
    if (z != null) zoom = nearestZoom(z);
    showRibbon = flag('showRibbon') ?? showRibbon;
    lineNumbers = flag('lineNumbers') ?? lineNumbers;
    boxFormulas = flag('boxFormulas') ?? boxFormulas;
    animations = flag('animations') ?? animations;
    if (json['textWidth'] case final String w
        when textWidths.any((t) => t.$1 == w)) {
      textWidth = w;
    }
    if (json['dateFormat'] case final String d when d.length <= 32) {
      dateFormat = d;
    }
    if (json['hotkeys'] case final Map<String, Object?> h) {
      hotkeys = {
        for (final MapEntry(:key, :value) in h.entries)
          if (value is String && value.length <= 64) key: value,
      };
    }
    _favourites
      ..clear()
      ..addAll(strings('favourites').where((id) => vault.byId(id) != null));
    _recent
      ..clear()
      ..addAll(
        strings('recent')
            .where((id) => vault.byId(id) != null)
            .take(_recentLimit),
      );
    _lastSettings = jsonEncode(settingsToJson());
  }

  String? _lastSettings;

  /// Settings that are the same in every slipbox: look, layout, start
  /// screen and graph filters. Only favourites and recent (note ids) belong
  /// to one slipbox. Kept app-wide through [onSharedSettings].
  static const sharedSettingKeys = {
    'readingScale',
    'startSection',
    'theme',
    'accent',
    'sidebarWidth',
    'sidebarExpanded',
    'listWidth',
    'listVisible',
    'sourceMode',
    'graphPaneWidth',
    'graphDepth',
    'graphTypes',
    'graphShowUnlinked',
    'gpu',
    'interfaceFont',
    'textFont',
    'codeFont',
    'zoom',
    'showRibbon',
    'lineNumbers',
    'boxFormulas',
    'animations',
    'textWidth',
    'dateFormat',
    'hotkeys',
  };

  /// The app-wide part of [settingsToJson].
  Map<String, Object?> sharedSettings() => {
    for (final MapEntry(:key, :value) in settingsToJson().entries)
      if (sharedSettingKeys.contains(key)) key: value,
  };

  /// Called when an app-wide setting changes, to store it outside the
  /// slipbox (the app config). Null in tests and the demo.
  void Function(Map<String, Object?> shared)? onSharedSettings;
  String? _lastShared;

  /// Every change notifies; settings are written only when they differ from
  /// the last write, and not mid-drag (the drag's end writes once).
  @override
  void notifyListeners() {
    super.notifyListeners();
    _saveSettings();
  }

  void _saveSettings() {
    if (resizing) return;
    final write = onSharedSettings;
    if (write != null) {
      final shared = sharedSettings();
      final text = jsonEncode(shared);
      if (text != _lastShared) {
        _lastShared = text;
        try {
          write(shared);
        } on FileSystemException {
          _lastShared = null; // the next change tries again
        }
      }
    }
    final s = store;
    if (s == null) return;
    final text = jsonEncode(settingsToJson());
    if (text == _lastSettings) return;
    try {
      s.saveSettings(settingsToJson());
      _lastSettings = text;
    } on FileSystemException {
      // Preferences only; the next change tries again.
    }
  }

  @override
  void dispose() {
    flushSaves();
    _disposed = true;
    // Finishes the export it has been given, then stops.
    _worker?.close();
    _sub.cancel();
    _aiSub.cancel();
    super.dispose();
  }
}

/// Several slipboxes, each a folder of its own (vault.json, files, Notes,
/// settings): its own notes, folders, graph and look. One is open at a
/// time; switching swaps the whole [AppState] without a restart.
abstract class SlipboxHub {
  /// Known slipbox folders, the open one included.
  List<String> get paths;

  /// The open slipbox's folder, if it has one (not in tests).
  String? get current;

  /// Where a new slipbox goes unless another folder is chosen.
  String get defaultParent;

  /// Switches to the slipbox in [path]: one that holds a slipbox opens; an
  /// empty or missing folder becomes a new, empty slipbox. Returns why it
  /// could not, or null.
  Future<String?> open(String path);

  /// A new slipbox called [name] in [parent] (else [defaultParent]), then
  /// opened. Returns why it could not, or null.
  Future<String?> create(String name, {String? parent});

  /// Takes [path] off the list. Its folder and notes are left alone.
  void forget(String path);
}

/// A note draft waiting in `Capture/drafts/` ([AppState.noteDrafts]).
class PendingDraft {
  const PendingDraft(this.path, this.draft);

  /// The draft file, filed away once the draft is saved or dropped.
  final String path;
  final NoteDraft draft;
}

import 'dart:async';
import 'dart:io' show FileSystemException;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/files.dart';
import 'package:zettel_app/platform/store.dart';

enum Section { capture, inbox, sources, notes, graph, drafts, search }

/// UI-side wrapper around [Vault]. Re-broadcasts vault changes as a
/// ChangeNotifier and holds view state (current section, open note,
/// favourites, recent). Favourites and recent are UI state only for now and
/// are not persisted.
class AppState extends ChangeNotifier {
  /// [store] is null in tests and the headless script: the vault then lives
  /// in memory only.
  AppState(this.vault, {this.files = const SystemFileActions(), this.store}) {
    _sub = vault.changes.listen((_) {
      _save();
      notifyListeners();
    });
  }

  final Vault vault;
  final FileActions files;
  final VaultStore? store;
  late final StreamSubscription<void> _sub;

  // Saving

  /// Last save failure, shown in the UI until a later save succeeds.
  String? saveError;

  /// Saves after every vault change. Writes are small and atomic, so there
  /// is no debounce and nothing to lose on exit.
  void _save() {
    final s = store;
    if (s == null) return;
    try {
      s.save(vault);
      saveError = null;
    } on FileSystemException catch (e) {
      saveError = 'Could not save to ${s.vaultFile.path}: ${e.message}';
    }
  }

  String get vaultName => store?.name ?? 'Vault';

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
  }

  void _dropDraft() {
    _draftOwner = null;
    _draftIsDirty = null;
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

  // Pane sizes, adjustable by dragging the seams. Not persisted yet.
  static const sidebarWidthDefault = 240.0;
  static const listWidthDefault = 360.0;
  static const editorSplitDefault = 0.5;
  static const listWidthMin = 260.0;

  double sidebarWidth = sidebarWidthDefault;
  double listWidth = listWidthDefault;

  /// Editor's share of the editor/preview area (0.2 to 0.8).
  double editorSplit = editorSplitDefault;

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

  void setEditorSplit(double fraction) {
    editorSplit = fraction.clamp(0.2, 0.8);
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

  // Global graph

  /// Note types shown in the global graph. Fleeting notes start hidden:
  /// they are temporary and would crowd out the permanent web.
  final Set<NoteType> graphTypes = {
    NoteType.permanent,
    NoteType.literature,
    NoteType.reference,
  };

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

  void select(Section s) {
    section = s;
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
    section = Section.search;
    notifyListeners();
  }

  List<Note> searchResults() {
    final q = searchQuery.trim();
    if (q.startsWith('#')) return vault.byKeyword(q.substring(1));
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
    promotingNoteId = null;
    showGraph = false;
    notifyListeners();
  }

  void cancelEdit() {
    editingNoteId = null;
    notifyListeners();
  }

  /// Throws [VaultRuleError] if the edit breaks a rule; edit mode stays on.
  void saveEdit(String id, {String? title, required String body}) {
    vault.editNote(id, title: title, body: body);
    _dropDraft();
    editingNoteId = null;
    notifyListeners();
  }

  /// Opening another note leaves edit or promote mode; unsaved text there
  /// is protected by [_guard].
  void open(String id) {
    if (!_guard(() => open(id))) return;
    openNoteId = id;
    editingNoteId = null;
    promotingNoteId = null;
    _recent
      ..remove(id)
      ..insert(0, id);
    if (_recent.length > _recentLimit) _recent.removeLast();
    notifyListeners();
  }

  void closeNote() {
    if (!_guard(closeNote)) return;
    openNoteId = null;
    editingNoteId = null;
    promotingNoteId = null;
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
    if (showGraph) editingNoteId = null;
    notifyListeners();
  }

  void setGraphDepth(int depth) {
    graphDepth = depth;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

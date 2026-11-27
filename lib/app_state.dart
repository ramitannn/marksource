import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/platform/files.dart';

enum Section { capture, inbox, sources, notes, drafts, search }

/// UI-side wrapper around [Vault]. Re-broadcasts vault changes as a
/// ChangeNotifier and holds view state (current section, open note,
/// favourites, recent). Favourites and recent are UI state only for now and
/// are not persisted.
class AppState extends ChangeNotifier {
  AppState(this.vault, {this.files = const SystemFileActions()}) {
    _sub = vault.changes.listen((_) => notifyListeners());
  }

  final Vault vault;
  final FileActions files;
  late final StreamSubscription<void> _sub;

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

  // Sources and their PDFs

  /// Creates a reference note, attaches [pdfPath] if given, and opens it in
  /// Sources. Throws [VaultRuleError] (e.g. duplicate citation key).
  Note addSource(Citation citation, {String? pdfPath}) {
    final ref = vault.addReference(citation);
    if (pdfPath != null) vault.attachPdf(ref.id, pdfPath);
    section = Section.sources;
    open(ref.id);
    return ref;
  }

  /// Picks a PDF and attaches it to [referenceId]. Returns false if the
  /// picker was cancelled.
  Future<bool> pickAndAttachPdf(String referenceId) async {
    final path = await files.pickPdf();
    if (path == null) return false;
    vault.attachPdf(referenceId, path);
    return true;
  }

  /// Id of the note being edited, if any. Opening another note drops an
  /// unsaved edit.
  String? editingNoteId;

  void startEdit() {
    final note = openNote;
    if (note == null || !Vault.isEditable(note)) return;
    editingNoteId = note.id;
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
    editingNoteId = null;
    notifyListeners();
  }

  void open(String id) {
    openNoteId = id;
    editingNoteId = null;
    _recent
      ..remove(id)
      ..insert(0, id);
    if (_recent.length > _recentLimit) _recent.removeLast();
    notifyListeners();
  }

  void closeNote() {
    openNoteId = null;
    editingNoteId = null;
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

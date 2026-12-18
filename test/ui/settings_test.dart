import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/platform/store.dart';
import 'package:marksource/ui/settings/guide.dart';
import 'package:marksource/version.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MarksourceApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  group('settings file', () {
    late Directory tmp;
    late VaultStore store;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('marksource_settings_test');
      store = VaultStore(Directory('${tmp.path}${Platform.pathSeparator}Z'));
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('layout, favourites and preferences survive a restart', () {
      final vault = Vault();
      final a = vault.capture('a');
      final b = vault.capture('b');
      final state = AppState(vault, store: store)
        ..applySettings(store.loadSettings())
        ..toggleFavourite(a.id)
        ..open(b.id)
        ..setReadingScale(1.15)
        ..setStartSection(Section.inbox)
        ..toggleList()
        ..toggleGraphType(NoteType.fleeting);
      state.startSidebarDrag(currentWidth: 240);
      state.resizeSidebar(60);
      expect(
        store.loadSettings()['sidebarWidth'],
        AppState.sidebarWidthDefault,
        reason: 'not written mid-drag',
      );
      state.setResizing(false);

      final again = AppState(vault, store: store)
        ..applySettings(store.loadSettings());
      expect(again.favourites.single.id, a.id);
      expect(again.recent.first.id, b.id);
      expect(again.readingScale, 1.15);
      expect(again.section, Section.inbox, reason: 'opens the start section');
      expect(again.listVisible, isFalse);
      expect(again.graphTypes, contains(NoteType.fleeting));
      expect(again.sidebarWidth, 300);
    });

    test('broken or hostile settings fall back to defaults', () {
      store.dir.createSync(recursive: true);
      store.settingsFile.writeAsStringSync('{ nope');
      expect(store.loadSettings(), isEmpty);

      store.settingsFile.writeAsStringSync(
        '{"readingScale": 7, "sidebarWidth": -5, "startSection": "drafts", '
        '"favourites": ["missing", 3], "graphDepth": 9}',
      );
      final state = AppState(Vault(), store: store)
        ..applySettings(store.loadSettings());
      expect(state.readingScale, 1.0);
      expect(state.sidebarWidth, AppState.sidebarWidthMin);
      expect(state.startSection, Section.capture);
      expect(state.favourites, isEmpty);
      expect(state.graphDepth, 1);
    });
  });

  testWidgets('settings page: open it, change things, reset layout', (
    tester,
  ) async {
    final state = AppState(Vault());
    await _pump(tester, state);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isTrue);

    await tester.tap(find.byKey(const Key('settings-cat-display')));
    await tester.pumpAndSettle();
    // Display is now longer than the window: scroll to each control.
    final textSize = find.byKey(const Key('setting-text-size'));
    await tester.ensureVisible(textSize);
    await tester.pumpAndSettle();
    // Right end of the slider: the largest size, applied while dragging.
    final track = tester.getRect(textSize);
    await tester.tapAt(Offset(track.right - 12, track.center.dy));
    await tester.pumpAndSettle();
    expect(state.readingScale, AppState.readingScaleMax);
    expect(find.text('160%'), findsOneWidget);

    // Zoom applies on release, snapped to a 10% step.
    final zoom = find.byKey(const Key('setting-zoom'));
    await tester.ensureVisible(zoom);
    await tester.pumpAndSettle();
    final zoomTrack = tester.getRect(zoom);
    await tester.tapAt(Offset(zoomTrack.left + 12, zoomTrack.center.dy));
    await tester.pumpAndSettle();
    expect(state.zoom, AppState.zoomLevels.first);
    state.setZoom(1.0);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings-cat-general')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('setting-start')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('setting-start')),
        matching: find.text('Inbox'),
      ),
    );
    await tester.pumpAndSettle();
    expect(state.startSection, Section.inbox);

    state
      ..listWidth = 500
      ..sidebarExpanded = false
      ..listVisible = false;
    await tester.tap(find.byKey(const Key('settings-cat-display')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('setting-reset-layout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setting-reset-layout')));
    await tester.pumpAndSettle();
    expect(state.listWidth, AppState.listWidthDefault);
    expect(state.sidebarExpanded, isTrue);
    expect(state.listVisible, isTrue);

    // Sidebar's own entry works too.
    state
      ..closeSettings()
      ..select(Section.capture);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isTrue);
  });

  testWidgets('a 300-note graph settles (neighbour-only repulsion)', (
    tester,
  ) async {
    final vault = Vault();
    final ref = vault.addReference(
      const Citation(
        author: 'A',
        title: 'T',
        sourceType: 'book',
        citationKey: 'a1',
      ),
    );
    var prev = vault.addLiterature('Note 0', referenceId: ref.id);
    for (var i = 1; i < 300; i++) {
      final n = vault.addLiterature('Note $i', referenceId: ref.id);
      if (i % 3 != 0) vault.link(n.id, prev.id, 'next');
      prev = n;
    }
    final state = AppState(vault)..select(Section.graph);
    await _pump(tester, state);
    expect(find.byKey(const Key('global-graph')), findsOneWidget);
    expect(find.textContaining('301 notes, 500 links'), findsOneWidget);
  });

  testWidgets('general: guide steps through every topic; GPU choice is '
      'app-wide; account waits for sync', (tester) async {
    final state = AppState(Vault())..openSettings();
    await _pump(tester, state);

    await tester.tap(find.byKey(const Key('setting-guide')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guide')), findsOneWidget);
    expect(find.text(guideTopics.first.title), findsWidgets);
    for (var i = 1; i < guideTopics.length; i++) {
      await tester.tap(find.byKey(const Key('guide-next')));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<Text>(find.byKey(const Key('guide-title'))).data,
      guideTopics.last.title,
    );
    await tester.tap(find.byKey(const Key('guide-next'))); // Done
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guide')), findsNothing);

    await tester.ensureVisible(find.text('Power saving'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Power saving'));
    await tester.pumpAndSettle();
    expect(state.gpuPreference, 'low');
    expect(state.sharedSettings()['gpu'], 'low', reason: 'kept app-wide');

    final account = tester.widget<OutlinedButton>(
      find.byKey(const Key('setting-account')),
    );
    expect(account.onPressed, isNull);
    expect(find.text(appVersion), findsOneWidget);
  });

  test('the version shown matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([^\s+]+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match?[1], appVersion);
  });

  testWidgets('keywords: search them, unfold one to its notes in this '
      'slipbox, open a note or show it in Search', (tester) async {
    final vault = Vault();
    final a = vault.capture('Rings and vows #marriage');
    vault.addKeywords(a.id, ['marriage']);
    final b = vault.capture('Spare door keys');
    vault.addKeywords(b.id, ['keys', 'marriage']);
    final state = AppState(vault)..openSettings();
    await _pump(tester, state);
    await tester.tap(find.byKey(const Key('settings-cat-keywords')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Keywords in'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('keyword-summary'))).data,
      startsWith('2 keywords on 2 notes'),
    );

    // Search narrows the list; a single match unfolds by itself.
    await tester.enterText(find.byKey(const Key('keyword-search')), '#marr');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('keyword-row-keys')), findsNothing);
    expect(find.byKey(Key('keyword-note-${a.id}')), findsOneWidget);
    expect(find.byKey(Key('keyword-note-${b.id}')), findsOneWidget);

    // Clicking a note opens it and closes Settings.
    await tester.tap(find.byKey(Key('keyword-note-${b.id}')));
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isFalse);
    expect(state.openNoteId, b.id);

    // The search button runs #keyword in Search.
    state.openSettings();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-keywords')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('keyword-row-keys')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('keyword-note-${b.id}')), findsOneWidget);
    await tester.tap(find.byKey(const Key('keyword-search-keys')));
    await tester.pumpAndSettle();
    expect(state.section, Section.search);
    expect(state.searchQuery, '#keys');
  });
}

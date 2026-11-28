import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';
import 'package:zettel_app/platform/store.dart';

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ZettelApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  group('settings file', () {
    late Directory tmp;
    late VaultStore store;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('zettel_settings_test');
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

    await tester.tap(find.byKey(const Key('settings-cat-appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    expect(state.readingScale, 1.15);

    await tester.tap(find.byKey(const Key('settings-cat-general')));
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
    await tester.tap(find.byKey(const Key('settings-cat-appearance')));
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
}

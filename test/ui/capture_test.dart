import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/vault.dart';
import 'package:zettel_app/main.dart';
import 'package:zettel_app/platform/files.dart';
import 'package:zettel_app/ui/format.dart';
import 'package:zettel_app/ui/note/live_editor.dart';
import 'package:zettel_app/ui/note/markdown.dart';
import 'package:zettel_app/ui/theme.dart';

class _Files implements FileActions {
  String? nextPick;
  final opened = <String>[];

  @override
  Future<String?> pickPdf() async => nextPick;
  @override
  Future<String?> pickImage() async => nextPick;
  @override
  Future<String?> pickFolder() async => nextPick;
  @override
  Future<String?> pickAttachment() async => nextPick;
  @override
  Future<void> reveal(String path) async {}
  @override
  Future<void> open(String path) async => opened.add(path);
  @override
  bool exists(String path) => true;
  @override
  bool get canOpenExternally => true;
}

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ZettelApp(state: state));
  await tester.pumpAndSettle();
}

/// Clicks into the live editor (continuing at the end) and types [text]
/// into the paragraph being edited.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.tap(find.byKey(const Key('live-editor')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('live-block-input')), text);
  await tester.pumpAndSettle();
}

void main() {
  test('figure caption goes in the image title; PDF becomes a link', () {
    expect(
      imageMarkdown('files/secant.png', caption: 'Figure 1: "secants"'),
      "![secant](files/secant.png \"Figure 1: 'secants'\")",
    );
    expect(imageMarkdown('files/a.png', caption: '  '), '![a](files/a.png)');
    expect(
      fileLinkMarkdown('files/lecture 3.pdf'),
      '[PDF: lecture 3.pdf](files/lecture%203.pdf)',
    );
  });

  test('paragraphs: split at blank lines, figures apart, fences kept', () {
    expect(splitBlocks('# hi\nline\n\nnext'), ['# hi\nline', 'next']);
    expect(splitBlocks('i use\n![a](x.png "Cap")\nhello'), [
      'i use',
      '![a](x.png "Cap")',
      'hello',
    ]);
    expect(splitBlocks('```\na\n\nb\n```'), ['```\na\n\nb\n```']);
    expect(joinBlocks(['a', '', 'b']), 'a\n\nb');
    final img = parseImageLine('![qr](files/qr.png "Figure 1: QR")')!;
    expect(img.caption, 'Figure 1: QR');
    expect(
      imageLine(img.alt, img.url, 'Figure 2'),
      '![qr](files/qr.png "Figure 2")',
    );
    expect(imageLine('a', 'x.png', ''), '![a](x.png)');
  });

  testWidgets('typing # hello styles it as a heading straight away', (
    tester,
  ) async {
    final c = MarkdownSyntaxController(text: '# hello **bold**');
    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: TextField(controller: c)),
      ),
    );
    final span = c.buildTextSpan(
      context: tester.element(find.byType(TextField)),
      withComposing: false,
    );
    final parts = span.children!.cast<TextSpan>();
    expect(parts[0].text, '# ');
    expect(parts[0].style!.color, Palette.faint, reason: 'marker dimmed');
    expect(parts[1].style!.fontSize, 26, reason: 'heading size');
    expect(span.toPlainText(), '# hello **bold**', reason: 'text untouched');
  });

  testWidgets('live capture: paragraphs, figure, caption popup, PDF, keywords', (
    tester,
  ) async {
    final files = _Files();
    final vault = Vault();
    final state = AppState(vault, files: files);
    await _pump(tester, state);

    await _type(tester, 'Secants turn into the tangent.');

    files.nextPick = r'C:\pics\secant.png';
    await tester.tap(find.byKey(const Key('insert-figure')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('figure-caption-input')),
      'Figure 1: secant to tangent',
    );
    await tester.tap(find.byKey(const Key('figure-insert')));
    await tester.pumpAndSettle();

    files.nextPick = r'C:\notes\lecture 3.pdf';
    await tester.tap(find.byKey(const Key('insert-pdf')));
    await tester.pumpAndSettle();

    // Each insert is its own paragraph, never inside a sentence.
    expect(
      state.captureDraft,
      'Secants turn into the tangent.\n\n'
      '![secant](file:///C:/pics/secant.png "Figure 1: secant to tangent")\n\n'
      '[PDF: lecture 3.pdf](file:///C:/notes/lecture%203.pdf)',
    );
    // The first paragraph renders while a new one is being edited.
    expect(find.byKey(const Key('live-block-0')), findsOneWidget);

    // Clicking the figure edits its caption.
    await tester.tap(find.byKey(const Key('live-figure-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('figure-edit-caption')),
      'Figure 1: secants approach the tangent',
    );
    await tester.tap(find.byKey(const Key('figure-save')));
    await tester.pumpAndSettle();
    expect(
      state.captureDraft,
      contains('"Figure 1: secants approach the tangent"'),
    );

    // The PDF link opens the in-app reader (this test file does not exist,
    // so the reader says so instead of rendering it).
    await tester.tap(
      find.textContaining('PDF: lecture 3.pdf', findRichText: true),
    );
    await tester.pumpAndSettle();
    expect(state.openPdfPath, r'C:\notes\lecture 3.pdf');
    expect(find.byKey(const Key('pdf-missing')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-reader')), findsNothing);
    expect(files.opened, isEmpty);

    await tester.enterText(
      find.byKey(const Key('capture-keyword')),
      'exam: limits, Figures',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-save')));
    await tester.pumpAndSettle();

    final note = vault.inbox().single;
    expect(note.type, NoteType.fleeting);
    expect(note.title, isEmpty, reason: 'fleeting notes stay title-free');
    expect(note.keywords, ['exam: limits', 'figures']);
    expect(note.body, contains('"Figure 1: secants approach the tangent"'));
    expect(state.captureDraft, isEmpty);
    expect(state.captureKeywords, isEmpty);
  });

  testWidgets('Enter on an empty line starts a new paragraph; Esc renders', (
    tester,
  ) async {
    final state = AppState(Vault());
    await _pump(tester, state);
    await _type(tester, '# hello\n\n');
    // The heading paragraph is rendered, a new one is open below it.
    expect(find.byKey(const Key('live-block-0')), findsOneWidget);
    expect(state.captureDraft, '# hello');

    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      'i use **bold**',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('live-block-input')), findsNothing);
    expect(state.captureDraft, '# hello\n\ni use **bold**');

    // Source shows the same text, plain.
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    final source = tester.widget<TextField>(
      find.byKey(const Key('capture-body')),
    );
    expect(source.controller!.text, '# hello\n\ni use **bold**');
  });

  testWidgets('capture draft survives leaving the page', (tester) async {
    final state = AppState(Vault());
    await _pump(tester, state);
    await _type(tester, 'Half a');
    state.select(Section.notes);
    await tester.pumpAndSettle();
    state.select(Section.capture);
    await tester.pumpAndSettle();
    expect(state.captureDraft, 'Half a');
    expect(find.text('Half a'), findsOneWidget);
  });

  testWidgets('quick capture: Ctrl+N anywhere, Enter saves, Esc closes', (
    tester,
  ) async {
    final vault = Vault();
    final state = AppState(vault)..select(Section.notes);
    await _pump(tester, state);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-capture')), findsOneWidget);
    expect(state.section, Section.notes, reason: 'stays where you were');

    await tester.enterText(
      find.byKey(const Key('quick-capture-input')),
      'Why does sin(h)/h go to 1?',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vault.inbox().single.body, 'Why does sin(h)/h go to 1?');
    expect(find.text('Saved. 1 in inbox.'), findsOneWidget);

    // More options carries unsaved text to the Capture page.
    await tester.enterText(
      find.byKey(const Key('quick-capture-input')),
      'Needs a figure',
    );
    await tester.tap(find.byKey(const Key('quick-capture-more')));
    await tester.pumpAndSettle();
    expect(state.quickCaptureOpen, isFalse);
    expect(state.section, Section.capture);
    expect(state.captureDraft, 'Needs a figure');
    expect(find.text('Needs a figure'), findsOneWidget);

    state.openQuickCapture();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-capture')), findsNothing);
  });

  test('image-only lines render as their own block', () {
    expect(
      isolateImages('i use\n![a](x.png "Cap")\nhello'),
      'i use\n\n![a](x.png "Cap")\n\nhello',
    );
    expect(isolateImages('a\n\n![a](x.png)\n\nb'), 'a\n\n![a](x.png)\n\nb');
    // Inline images inside a sentence, and code fences, are left alone.
    expect(isolateImages('see ![a](x.png) here'), 'see ![a](x.png) here');
    expect(
      isolateImages('```\nx\n![a](x.png)\ny\n```'),
      '```\nx\n![a](x.png)\ny\n```',
    );
  });

  testWidgets('the screenshot case: text above and below, never beside', (
    tester,
  ) async {
    final vault = Vault();
    final n = vault.capture(
      '# hello\ni use\n![qr](files/missing-qr.png "Figure 1: QR")\nhello',
    );
    final state = AppState(vault)
      ..select(Section.inbox)
      ..open(n.id);
    await _pump(tester, state);

    Rect rectOf(String text) =>
        tester.getRect(find.textContaining(text, findRichText: true).last);
    final iUse = rectOf('i use');
    final figure = rectOf('Image not found');
    final after = tester.getRect(find.text('hello').last);
    expect(figure.top, greaterThan(iUse.bottom), reason: 'figure below text');
    expect(after.top, greaterThan(figure.bottom), reason: 'text below figure');
  });
}

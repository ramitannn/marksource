import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/editor/live_editor.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
import 'package:marksource/ui/editor/math.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _view(WidgetTester tester, String md) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MarkdownView(md))),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a code block shows its language, keeps indentation and '
      'copies', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await _view(tester, '```python\ndef f(x):\n    return x\n```');
    expect(find.text('python'), findsOneWidget);
    expect(find.text('def f(x):\n    return x'), findsOneWidget);
    await tester.tap(find.byKey(const Key('code-copy')));
    await tester.pump();
    expect(copied, 'def f(x):\n    return x');
    await tester.pump(const Duration(seconds: 3)); // the "Copied" tick ends
  });

  testWidgets('the solution template is valid LaTeX lined up on =', (
    tester,
  ) async {
    final c = TextEditingController();
    insertSolution(c);
    expect(c.text, startsWith(r'$$'));
    expect(c.text, contains(r'\begin{aligned}'));
    expect(c.selection.baseOffset, c.text.indexOf(' &='));
    await _view(tester, c.text.replaceAll(' &=', 'x &= 1'));
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.parseError, isNull);
  });

  testWidgets('display formulas sit in a box unless it is switched off', (
    tester,
  ) async {
    addTearDown(() => MathLook.boxed = true);
    MathLook.boxed = true;
    await _view(tester, r'$$x^2$$');
    expect(find.byKey(const Key('formula-box')), findsOneWidget);
    MathLook.boxed = false;
    await _view(tester, r'$$x^3$$');
    expect(find.byKey(const Key('formula-box')), findsNothing);
    expect(find.byType(Math), findsOneWidget);
  });

  test('Code block puts the cursor on its empty line', () {
    final c = TextEditingController(text: 'Intro');
    c.selection = const TextSelection.collapsed(offset: 5);
    insertCodeBlock(c);
    // Room after the block to carry on writing, as for a figure.
    expect(c.text, 'Intro\n\n```\n\n```\n\n');
    expect(c.selection.baseOffset, 'Intro\n\n```\n'.length);
  });

  testWidgets('in a code block, Tab indents and Enter keeps the indent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(Vault());
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('live-block-input'));
    await tester.showKeyboard(input);
    await tester.enterText(input, '```\nif x:');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(input).controller!;
    expect(field.text, '```\nif x:\n  ', reason: 'one level after ":"');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(field.text, '```\nif x:\n    ');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(field.text, '```\nif x:\n  ');
  });

  testWidgets('Text width sets how far reading text runs', (tester) async {
    final state = AppState(Vault());
    expect(state.textWidth, 'full');
    expect(state.textMaxWidth, double.infinity);
    state.setTextWidth('readable');
    expect(state.textMaxWidth, 640);
    state.setTextWidth('nonsense');
    expect(state.textWidth, 'readable', reason: 'unknown values ignored');
    final copy = AppState(Vault())..applySettings(state.settingsToJson());
    expect(copy.textWidth, 'readable');
  });

  testWidgets('code lines sit tight while typing, text unchanged', (
    tester,
  ) async {
    const text = 'Prose line\n```\nfirst\nsecond\n```\nMore prose';
    final c = MarkdownSyntaxController(text: text);
    late TextSpan span;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          span = c.buildTextSpan(
            context: context,
            style: const TextStyle(fontSize: 17, height: 1.8),
            withComposing: false,
          );
          return const SizedBox();
        },
      ),
    );
    expect(span.toPlainText(), text, reason: 'styling only');
    final code = span.children!.whereType<TextSpan>().where(
      (s) => s.text == 'first\n' || s.text == 'second\n',
    );
    expect(code, hasLength(2), reason: 'each code line owns its break');
    for (final s in code) {
      expect(s.style?.height, 1.45);
    }
  });
}

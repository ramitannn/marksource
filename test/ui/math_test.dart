import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/editor/markdown.dart';
import 'package:marksource/ui/editor/markdown_tools.dart';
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
  testWidgets('inline and display formulas render as math', (tester) async {
    await _view(
      tester,
      r'The area is $\int_0^1 x^2\,dx$ exactly.'
      '\n\n'
      r'$$\lim_{h \to 0} \frac{f(x+h)-f(x)}{h}$$',
    );
    expect(find.byType(Math), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a display formula over several lines', (tester) async {
    await _view(tester, 'Before\n\n\$\$\na^2 + b^2\n= c^2\n\$\$\n\nAfter');
    expect(find.byType(Math), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
  });

  testWidgets('prices and lone dollars stay text', (tester) async {
    await _view(tester, r'It costs $5 and $6, or $ 7 $ at most.');
    expect(find.byType(Math), findsNothing);
  });

  testWidgets('bad LaTeX shows its source in red instead of failing', (
    tester,
  ) async {
    await _view(tester, r'Broken: $\frac{1}{$ here.');
    expect(tester.takeException(), isNull);
    expect(find.textContaining(r'\frac{1}{'), findsOneWidget);
  });

  test('snippets put the cursor where you type next', () {
    final c = TextEditingController(text: 'x = ')
      ..selection = const TextSelection.collapsed(offset: 4);
    insertSnippet(c, r'\frac{|}{}');
    expect(c.text, r'x = \frac{}{}');
    expect(c.selection.baseOffset, 10, reason: 'inside the numerator');

    final d = TextEditingController(text: 'Text')
      ..selection = const TextSelection.collapsed(offset: 4);
    insertDisplayMath(d);
    expect(d.text, 'Text\n\n\$\$  \$\$');
    expect(d.selection.baseOffset, 'Text\n\n\$\$ '.length);
  });

  testWidgets('capture: /integral, live colour, preview while typing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = Vault();
    final state = AppState(vault);
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('live-editor')));
    await tester.pumpAndSettle();
    // Capture has no toolbar: math symbols come from the slash menu,
    // inside a formula.
    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      r'Area: $/int',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('slash-integral')));
    await tester.pumpAndSettle();
    final input = tester.widget<TextField>(
      find.byKey(const Key('live-block-input')),
    );
    expect(input.controller!.text, r'Area: $\int_{}^{} \, dx');

    await tester.enterText(
      find.byKey(const Key('live-block-input')),
      r'Area: $\int_0^1 x^2\,dx$',
    );
    await tester.pumpAndSettle();
    // The cursor sits after the closing $: no preview.
    expect(find.byKey(const Key('math-preview')), findsNothing);
    // Inside the formula, just that formula floats as math by the line.
    final controller = input.controller!;
    controller.selection = TextSelection.collapsed(
      offset: controller.text.indexOf('x^2'),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('math-preview')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('math-preview')),
        matching: find.byType(Math),
      ),
      findsOneWidget,
    );
    controller.selection = const TextSelection.collapsed(offset: 2);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('math-preview')), findsNothing);

    await tester.tap(find.byKey(const Key('capture-save')));
    await tester.pumpAndSettle();
    expect(vault.inbox().single.body, r'Area: $\int_0^1 x^2\,dx$');
  });

  test('formulaAt: the formula around the cursor, nothing outside one', () {
    const t = r'Let $R$ be bounded by $y=\sqrt{x+2}$ and $x=7$.';
    expect(formulaAt(t, t.indexOf('sqrt')), (
      tex: r'y=\sqrt{x+2}',
      display: false,
    ));
    expect(formulaAt(t, t.indexOf('R') + 1), (tex: 'R', display: false));
    expect(formulaAt(t, t.indexOf('bounded')), isNull);
    expect(formulaAt(t, t.length), isNull);
    // Still being typed: no closing dollar yet, up to the end of the line.
    expect(formulaAt(r'Area $\int_0^1', 14), (
      tex: r'\int_0^1',
      display: false,
    ));
    // A display block over several lines, cursor on a middle line.
    const block = 'Text\n\n\$\$\na &= b \\\n &= c\n\$\$\n\nAfter';
    final f = formulaAt(block, block.indexOf('&= c'));
    expect(f?.display, isTrue);
    expect(f?.tex, contains('&= c'));
    expect(formulaAt(block, block.indexOf('After')), isNull);
    // Prices are not maths.
    expect(formulaAt(r'It costs $ 5 now', 10), isNull);
  });
}

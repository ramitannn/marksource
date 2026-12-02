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
    await tester.pumpWidget(ZettelApp(state: state));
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
    // Live preview under the paragraph shows the formula as math.
    expect(find.byKey(const Key('live-math-preview')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('live-math-preview')),
        matching: find.byType(Math),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('capture-save')));
    await tester.pumpAndSettle();
    expect(vault.inbox().single.body, r'Area: $\int_0^1 x^2\,dx$');
  });
}

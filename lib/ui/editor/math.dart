// LaTeX math in notes: `$...$` inline, `$$...$$` as its own centred block.
// Drawn by flutter_math_fork (plain Dart, offline). That package, like
// flutter_markdown_plus, still imports the SDK's deprecated Material copy,
// so colours are passed explicitly rather than taken from the theme.
// ignore_for_file: deprecated_member_use

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// `$x^2$` inside a sentence. The opening `$` must be followed, and the
/// closing one preceded, by a non-space, and the closing `$` must not be
/// followed by a digit, so prices ("$5 and $6") stay text.
class InlineMathSyntax extends md.InlineSyntax {
  InlineMathSyntax() : super(r'(?<![\\$])\$(?=\S)([^$\n]*?\S)\$(?![\d$])');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('math', match[1]!));
    return true;
  }
}

/// `$$ ... $$` starting a line, on one line or spread over several.
class BlockMathSyntax extends md.BlockSyntax {
  static final _start = RegExp(r'^\s*\$\$');

  @override
  RegExp get pattern => _start;

  @override
  md.Node? parse(md.BlockParser parser) {
    final first = parser.current.content.trim().substring(2);
    // One line: $$ x^2 $$
    final close = first.indexOf(r'$$');
    if (close >= 0) {
      parser.advance();
      return md.Element('mathblock', [md.Text(first.substring(0, close))]);
    }
    final lines = <String>[first];
    parser.advance();
    while (!parser.isDone) {
      final line = parser.current.content;
      final end = line.indexOf(r'$$');
      parser.advance();
      if (end >= 0) {
        lines.add(line.substring(0, end));
        break;
      }
      lines.add(line);
    }
    return md.Element('mathblock', [md.Text(lines.join('\n'))]);
  }
}

/// Renders a LaTeX string. A formula that does not parse shows its source
/// in red, with the parser's message on hover, instead of failing.
///
/// [quiet] (the preview while a formula is being typed) shows the source
/// faint instead: half-typed LaTeX (`\fr`, `\frac{1`) is not a mistake,
/// and flashing red on every keystroke was noise.
Widget mathView(
  String tex, {
  required bool display,
  double fontSize = 17,
  bool quiet = false,
}) {
  final style = TextStyle(color: Palette.text, fontSize: fontSize);
  final source = Text(
    display ? '\$\$$tex\$\$' : '\$$tex\$',
    style: TextStyle(
      color: quiet ? Palette.faint : Palette.danger,
      fontFamily: TextStyles.mono,
      fontFamilyFallback: TextStyles.monoFallback,
      fontSize: TextSize.large,
    ),
  );
  return Math.tex(
    tex.trim(),
    mathStyle: display ? MathStyle.display : MathStyle.text,
    textStyle: style,
    onErrorFallback: (e) =>
        quiet ? source : Tooltip(message: e.message, child: source),
  );
}

/// Inline math is drawn this much larger than the text around it: TeX's
/// text style shrinks fractions and scripts, which read too small at 17px.
const inlineMathScale = 1.2;

/// Display (`$$`) math size relative to the reading text.
const displayMathScale = 1.3;

class InlineMathBuilder extends MarkdownElementBuilder {
  InlineMathBuilder({this.quiet = false});

  final bool quiet;

  /// Returned as text holding the formula as a [WidgetSpan], not as a bare
  /// widget: the Markdown builder merges text widgets into one paragraph,
  /// but places any other widget as a separate box in a Wrap, which pushed
  /// the words after a formula onto a new line whenever they did not fit
  /// beside it.
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => Text.rich(
    WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: mathView(
        element.textContent,
        display: false,
        fontSize: (parentStyle?.fontSize ?? 17) * inlineMathScale,
        quiet: quiet,
      ),
    ),
  );
}

class BlockMathBuilder extends MarkdownElementBuilder {
  BlockMathBuilder({this.quiet = false});

  final bool quiet;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final math = Center(
      // Long formulas scroll sideways instead of overflowing.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: mathView(
          element.textContent,
          display: true,
          fontSize: 17 * displayMathScale,
          quiet: quiet,
        ),
      ),
    );
    if (!MathLook.boxed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: math,
      );
    }
    // One look for every formula and worked solution: a quiet panel.
    return Container(
      key: const Key('formula-box'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      child: math,
    );
  }
}

/// How display formulas (`$$`) look, set app-wide from Settings > Display
/// (`AppState.boxFormulas`) by `MarksourceApp`, like the theme.
abstract final class MathLook {
  /// A box around every display formula and solution.
  static bool boxed = true;
}

/// Math symbols, grouped as the symbol picker shows them. `|` marks where
/// the cursor goes. Each label is also a slash command (lower case, spaces
/// dropped: `/squareroot`), so labels must stay unique that way.
const mathSymbolGroups = <(String group, List<(String, String, String)>)>[
  (
    'Structures',
    [
      ('Fraction', r'\frac{a}{b}', r'\frac{|}{}'),
      ('Square root', r'\sqrt{x}', r'\sqrt{|}'),
      ('Nth root', r'\sqrt[n]{x}', r'\sqrt[|]{}'),
      ('Power', r'x^{n}', r'^{|}'),
      ('Subscript', r'x_{i}', r'_{|}'),
      // \lvert, not |: `|` is the cursor marker.
      ('Absolute value', r'\lvert x \rvert', r'\lvert | \rvert'),
      ('Brackets', r'\left( x \right)', r'\left( | \right)'),
      ('Vector', r'\vec{v}', r'\vec{|}'),
      ('Bar', r'\bar{x}', r'\bar{|}'),
      ('Hat', r'\hat{x}', r'\hat{|}'),
      ('Binomial', r'\binom{n}{k}', r'\binom{|}{}'),
      (
        'Matrix',
        r'\begin{pmatrix} a & b \\ c & d \end{pmatrix}',
        r'\begin{pmatrix} | &  \\  &  \end{pmatrix}',
      ),
    ],
  ),
  (
    'Calculus',
    [
      ('Integral', r'\int_{a}^{b}', r'\int_{|}^{} \, dx'),
      ('Indefinite integral', r'\int', r'\int | \, dx'),
      ('Double integral', r'\iint', r'\iint | \, dA'),
      ('Sum', r'\sum_{i=1}^{n}', r'\sum_{i=1}^{|}'),
      ('Product', r'\prod_{i=1}^{n}', r'\prod_{i=1}^{|}'),
      ('Limit', r'\lim_{x \to a}', r'\lim_{x \to |}'),
      ('Derivative', r'\frac{d}{dx}', r'\frac{d}{dx}|'),
      ('Second derivative', r'\frac{d^2}{dx^2}', r'\frac{d^2}{dx^2}|'),
      ('Partial', r'\partial', r'\partial |'),
      ('Prime', r"f'(x)", r"'|"),
      ('Nabla', r'\nabla', r'\nabla |'),
      ('Infinity', r'\infty', r'\infty |'),
    ],
  ),
  (
    'Operators and relations',
    [
      ('Plus or minus', r'\pm', r'\pm |'),
      ('Times', r'\times', r'\times |'),
      ('Dot', r'\cdot', r'\cdot |'),
      ('Divide', r'\div', r'\div |'),
      ('Not equal', r'\ne', r'\ne |'),
      ('Approximately', r'\approx', r'\approx |'),
      ('Equivalent', r'\equiv', r'\equiv |'),
      ('Proportional', r'\propto', r'\propto |'),
      ('At most', r'\le', r'\le |'),
      ('At least', r'\ge', r'\ge |'),
      ('Much less', r'\ll', r'\ll |'),
      ('Much greater', r'\gg', r'\gg |'),
    ],
  ),
  (
    'Arrows and logic',
    [
      ('Arrow', r'\to', r'\to |'),
      ('Maps to', r'\mapsto', r'\mapsto |'),
      ('Implies', r'\Rightarrow', r'\Rightarrow |'),
      ('If and only if', r'\Leftrightarrow', r'\Leftrightarrow |'),
      ('For all', r'\forall', r'\forall |'),
      ('Exists', r'\exists', r'\exists |'),
      ('Not', r'\neg', r'\neg |'),
      ('And', r'\land', r'\land |'),
      ('Or', r'\lor', r'\lor |'),
      ('Therefore', r'\therefore', r'\therefore |'),
    ],
  ),
  (
    'Sets',
    [
      ('Element of', r'\in', r'\in |'),
      ('Not element of', r'\notin', r'\notin |'),
      ('Subset', r'\subseteq', r'\subseteq |'),
      ('Union', r'\cup', r'\cup |'),
      ('Intersection', r'\cap', r'\cap |'),
      ('Empty set', r'\emptyset', r'\emptyset |'),
      ('Real numbers', r'\mathbb{R}', r'\mathbb{R}|'),
      ('Integers', r'\mathbb{Z}', r'\mathbb{Z}|'),
      ('Natural numbers', r'\mathbb{N}', r'\mathbb{N}|'),
      ('Set builder', r'\{ x \mid x > 0 \}', r'\{ | \mid  \}'),
    ],
  ),
  (
    'Greek',
    [
      ('Alpha', r'\alpha', r'\alpha |'),
      ('Beta', r'\beta', r'\beta |'),
      ('Gamma', r'\gamma', r'\gamma |'),
      ('Delta', r'\delta', r'\delta |'),
      ('Epsilon', r'\varepsilon', r'\varepsilon |'),
      ('Theta', r'\theta', r'\theta |'),
      ('Lambda', r'\lambda', r'\lambda |'),
      ('Mu', r'\mu', r'\mu |'),
      ('Pi', r'\pi', r'\pi |'),
      ('Rho', r'\rho', r'\rho |'),
      ('Sigma', r'\sigma', r'\sigma |'),
      ('Tau', r'\tau', r'\tau |'),
      ('Phi', r'\varphi', r'\varphi |'),
      ('Omega', r'\omega', r'\omega |'),
      ('Capital delta', r'\Delta', r'\Delta |'),
      ('Capital sigma', r'\Sigma', r'\Sigma |'),
      ('Capital omega', r'\Omega', r'\Omega |'),
    ],
  ),
  (
    'Functions',
    [
      ('Sine', r'\sin x', r'\sin |'),
      ('Cosine', r'\cos x', r'\cos |'),
      ('Tangent', r'\tan x', r'\tan |'),
      ('Logarithm', r'\log x', r'\log |'),
      ('Natural log', r'\ln x', r'\ln |'),
      ('Exponential', r'e^{x}', r'e^{|}'),
    ],
  ),
];

/// Every symbol in [mathSymbolGroups], in order: the slash menu's list.
final mathSnippets = [for (final (_, items) in mathSymbolGroups) ...items];

// LaTeX math in notes: `$...$` inline, `$$...$$` as its own centred block.
// Drawn by flutter_math_fork (plain Dart, offline). That package, like
// flutter_markdown_plus, still imports the SDK's deprecated Material copy,
// so colours are passed explicitly rather than taken from the theme.
// ignore_for_file: deprecated_member_use

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/ui/theme.dart';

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
Widget mathView(String tex, {required bool display, double fontSize = 17}) {
  final style = TextStyle(color: Palette.text, fontSize: fontSize);
  return Math.tex(
    tex.trim(),
    mathStyle: display ? MathStyle.display : MathStyle.text,
    textStyle: style,
    onErrorFallback: (e) => Tooltip(
      message: e.message,
      child: Text(
        display ? '\$\$$tex\$\$' : '\$$tex\$',
        style: const TextStyle(
          color: Color(0xFFE08A7A),
          fontFamily: 'Consolas',
          fontFamilyFallback: ['Menlo', 'DejaVu Sans Mono'],
          fontSize: 14,
        ),
      ),
    ),
  );
}

class InlineMathBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => mathView(
    element.textContent,
    display: false,
    fontSize: parentStyle?.fontSize ?? 17,
  );
}

class BlockMathBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Center(
      // Long formulas scroll sideways instead of overflowing.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: mathView(element.textContent, display: true, fontSize: 18),
      ),
    ),
  );
}

/// Snippets for the Math menu. `|` marks where the cursor goes.
const mathSnippets = <(String label, String tex, String insert)>[
  ('Fraction', r'\frac{a}{b}', r'\frac{|}{}'),
  ('Square root', r'\sqrt{x}', r'\sqrt{|}'),
  ('Power', r'x^{n}', r'^{|}'),
  ('Subscript', r'x_{i}', r'_{|}'),
  ('Integral', r'\int_{a}^{b}', r'\int_{|}^{} \, dx'),
  ('Sum', r'\sum_{i=1}^{n}', r'\sum_{i=1}^{|}'),
  ('Limit', r'\lim_{x \to a}', r'\lim_{x \to |}'),
  ('Derivative', r'\frac{d}{dx}', r'\frac{d}{dx}|'),
  ('Partial', r'\partial', r'\partial |'),
  ('Infinity', r'\infty', r'\infty|'),
  ('Times', r'\cdot', r'\cdot |'),
  ('Plus or minus', r'\pm', r'\pm |'),
  ('Arrow', r'\to', r'\to |'),
  ('At most', r'\le', r'\le |'),
  ('At least', r'\ge', r'\ge |'),
  ('Not equal', r'\ne', r'\ne |'),
  ('Alpha', r'\alpha', r'\alpha|'),
  ('Beta', r'\beta', r'\beta|'),
  ('Theta', r'\theta', r'\theta|'),
  ('Pi', r'\pi', r'\pi|'),
  ('Delta', r'\Delta', r'\Delta |'),
  ('Epsilon', r'\varepsilon', r'\varepsilon|'),
];

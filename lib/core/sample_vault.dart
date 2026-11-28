// A Calculus 1 sample vault to explore the app with. Built only through the
// Vault API, so every method rule holds: literature notes cite a source,
// permanent notes are promoted with reasoned links, and the rest waits in
// the inbox. Pure Dart, like vault.dart.

import 'package:zettel_app/core/vault.dart';

/// Fills an empty [v] with the sample. Returns [v] for chaining.
Vault addCalculusSample(Vault v) {
  // Sources

  final stewart = v.addReference(
    const Citation(
      author: 'James Stewart',
      title: 'Calculus: Early Transcendentals',
      year: 2015,
      sourceType: 'book',
      locator: 'ch. 2-5',
      citationKey: 'stewart2015',
    ),
  );
  final spivak = v.addReference(
    const Citation(
      author: 'Michael Spivak',
      title: 'Calculus',
      year: 2008,
      sourceType: 'book',
      locator: 'ch. 5',
      citationKey: 'spivak2008',
    ),
  );
  final grant = v.addReference(
    const Citation(
      author: 'Grant Sanderson (3Blue1Brown)',
      title: 'Essence of Calculus',
      year: 2017,
      sourceType: 'video series',
      locator: 'https://www.3blue1brown.com/topics/calculus',
      citationKey: 'sanderson2017',
    ),
  );

  // Literature notes: short, own words, one source each.

  Note lit(Note source, String title, String body) {
    final n = v.addLiterature(body, referenceId: source.id);
    v.editNote(n.id, title: title, body: body);
    return n;
  }

  final litLimit = lit(
    stewart,
    'Limits describe approach',
    r'The limit of $f(x)$ as $x \to a$ is the value $f(x)$ gets close to as '
        r'$x$ gets close to $a$. What happens **at** $a$ does not matter: '
        r'$f(a)$ can be different, or not defined at all.'
        '\n\n'
        r'Example: $\frac{x^2 - 1}{x - 1}$ is undefined at 1, but its limit '
        'there is 2.',
  );
  final litEpsilon = lit(
    spivak,
    'Epsilon-delta makes "close" exact',
    r'"Gets close" is turned into a game: for **every** tolerance '
        r'$\varepsilon > 0$ you can find a $\delta > 0$ so that'
        '\n\n'
        r'$$0 < |x - a| < \delta \implies |f(x) - L| < \varepsilon$$'
        '\n\n'
        r'The order matters: $\varepsilon$ is chosen first (by a sceptic), '
        r'$\delta$ second (by you).',
  );
  final litDerivative = lit(
    stewart,
    'Derivative as the limit of a difference quotient',
    r"$$f'(a) = \lim_{h \to 0} \frac{f(a + h) - f(a)}{h}$$"
        '\n\n'
        'The fraction is the slope of a secant line through two points on '
        r'the graph. As $h$ shrinks, the secant turns into the tangent line.',
  );
  final litNudge = lit(
    grant,
    'df/dx as a ratio of tiny nudges',
    r'Nudge the input by a tiny $dx$; the output moves by a tiny $df$. The '
        r'derivative is the ratio $\frac{df}{dx}$, the sensitivity of the '
        'output to the input.\n\n'
        r'Example: for $x^2$, a square of side $x$ gains two thin strips of '
        r'area $x\,dx$ each, so $d(x^2) \approx 2x\,dx$.',
  );
  final litArea = lit(
    grant,
    'Area under a graph, and why its slope is the height',
    r'Approximate the area under $f$ with thin rectangles of width $dx$. '
        r'If $A(x)$ is the area from 0 to $x$, then nudging $x$ adds one '
        r'thin rectangle of height $f(x)$, so'
        '\n\n'
        r'$$dA \approx f(x)\,dx \quad\Longrightarrow\quad \frac{dA}{dx} = f(x)$$',
  );
  final litChain = lit(
    stewart,
    'Chain rule',
    r"If $y = f(g(x))$, then $\frac{dy}{dx} = f'(g(x)) \cdot g'(x)$."
        '\n\n'
        'Work from the outside in: differentiate the outer function, keep '
        'the inside as it is, then multiply by the derivative of the '
        'inside.',
  );

  // Fleeting notes: some are promoted below, the rest stay in the inbox.

  final fCorner = v.capture(
    '|x| is continuous at 0 but has a corner there. So continuous does '
    'not mean differentiable?',
  );
  final fSin = v.capture(
    'Why is the derivative of sin x equal to cos x? Lecture used '
    'sin(h)/h -> 1. Find where that limit comes from.',
  );
  v.capture(
    'L\'Hôpital: only for 0/0 or ∞/∞. Students (me) keep using it on '
    '1/0. Make a checklist before applying it.',
  );
  v.capture(
    'Riemann sums: left endpoints vs right endpoints. Do they always give '
    'the same answer in the limit? What if f is not continuous?',
  );
  v.capture(
    'Related rates, ladder problem: 5 m ladder slides down a wall at '
    '0.5 m/s. How fast does the foot move when the top is 3 m high?',
  );
  v.capture(
    'Exam tip from tutor: always state the rule you use (chain, product, '
    'quotient) in one word next to each step.',
  );

  // Permanent notes: one idea each, standalone, linked with a reason.

  final pLimit = v.promote(
    litLimit.id,
    title: 'A limit is about approach, not arrival',
    body:
        'A limit asks where a function is **heading**, never where it '
        'lands. That is why limits can exist at holes and gaps, and why '
        'they are the right tool for "instantaneous" ideas, where the '
        'moment itself gives 0/0.',
    linksTo: {litEpsilon.id: 'The precise version of "heading towards"'},
  );
  final pDerivative = v.promote(
    litDerivative.id,
    title: 'A derivative is a limit of average rates of change',
    body:
        'An average rate of change over an interval is easy: rise over '
        'run. The derivative shrinks the interval to nothing and asks '
        'where that average is heading. Instantaneous speed is not a new '
        'kind of quantity, just a limit of ordinary ones.',
    linksTo: {pLimit.id: 'Built directly on the idea of a limit'},
  );
  final pSensitivity = v.promote(
    litNudge.id,
    title: 'A derivative measures sensitivity to a small nudge',
    body:
        'Read `f\'(x)` as: if I nudge the input a little, how many times '
        'larger is the nudge in the output? This reading makes the '
        'product and chain rules feel obvious instead of memorised.',
    linksTo: {
      pDerivative.id:
          'Same object, seen as intuition instead of '
          'definition',
    },
  );
  final pFtc = v.promote(
    litArea.id,
    title: 'Differentiation and integration undo each other',
    body:
        'The Fundamental Theorem of Calculus: the rate at which area under '
        '`f` grows is `f` itself. So to find an area, find any function '
        'whose derivative is `f` and subtract its values at the ends.',
    linksTo: {
      pSensitivity.id:
          'The proof is a nudge argument: one more thin '
          'rectangle',
      pDerivative.id: 'Needs the derivative to be well defined first',
    },
  );
  final pChain = v.promote(
    litChain.id,
    title: 'Nudges multiply through a chain of functions',
    body:
        'In `f(g(x))`, a nudge in `x` is scaled by `g\'` on its way into '
        '`f`, then scaled again by `f\'`. Scaling twice means multiplying, '
        'which is all the chain rule says.',
    linksTo: {pSensitivity.id: 'Applies the nudge reading to compositions'},
  );
  final pCorner = v.promote(
    fCorner.id,
    title: 'Differentiable implies continuous, not the other way round',
    body:
        'If a function has a derivative at a point, it is continuous '
        'there. The reverse fails: `|x|` is continuous at 0 but the slopes '
        'from the left (-1) and right (+1) disagree, so there is no single '
        'tangent line.',
    linksTo: {
      pDerivative.id:
          'Uses the definition: left and right limits of the '
          'difference quotient must agree',
    },
  );
  v.link(
    litEpsilon.id,
    pLimit.id,
    'This is the formal machinery behind that note',
  );

  // Keywords: chosen for when you would look for the note, not its topic.

  v.addKeywords(pLimit.id, ['exam: limits', 'intuition']);
  v.addKeywords(litEpsilon.id, ['exam: limits', 'proof']);
  v.addKeywords(pDerivative.id, ['exam: derivatives', 'definition']);
  v.addKeywords(pSensitivity.id, ['intuition', 'exam: derivatives']);
  v.addKeywords(pChain.id, ['exam: derivatives', 'formula sheet']);
  v.addKeywords(litChain.id, ['formula sheet']);
  v.addKeywords(pFtc.id, ['exam: integrals', 'intuition']);
  v.addKeywords(pCorner.id, ['proof', 'counterexample']);
  v.addKeywords(fSin.id, ['ask in tutorial']);

  // Colours: one per exam topic, plus one note that stands out.

  v.setKeywordColor('exam: limits', 0x61AFEF); // blue
  v.setKeywordColor('exam: derivatives', 0x98C379); // green
  v.setKeywordColor('exam: integrals', 0xC678DD); // purple
  v.setKeywordColor('counterexample', 0xE5C07B); // yellow
  v.setNoteColor(pFtc.id, 0xE06C75); // red: the big theorem

  return v;
}

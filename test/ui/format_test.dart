import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/ui/theme/format.dart';

void main() {
  test('previews show math in a readable short form', () {
    expect(plainTex(r'\frac{df}{dx}'), 'df/dx');
    expect(
      plainTex(
        r"dA \approx f(x)\,dx \quad\Longrightarrow\quad \frac{dA}{dx} = f(x)",
      ),
      'dA ≈ f(x) dx ⇒ dA/dx = f(x)',
    );
    expect(
      plainMarkdown(r'Area: $\int_0^1 x^2\,dx$ and ![a](files/a.png)'),
      'Area: ∫_0^1 x^2 dx and',
    );
    expect(plainMarkdown(r'$$\lim_{h \to 0} h$$'), 'lim_h → 0 h');
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:conversation_ui/conversation_ui.dart';

void main() {
  test('inline math reads as the characters it stands for', () {
    expect(
      withMathAsText(r'Act one $\rightarrow$ act two'),
      'Act one → act two',
    );
    expect(withMathAsText(r'Keep it $\le 90$ pages'), 'Keep it ≤ 90 pages');
    expect(withMathAsText(r'$x^2 + y_1 \times 3$'), 'x² + y₁ × 3');
    expect(withMathAsText(r'\(\alpha \to \Omega\)'), 'α → Ω');
    expect(withMathAsText(r'$\frac{1}{2}$ of it'), '1/2 of it');
    expect(
      withMathAsText(r'$\text{beat} \Rightarrow \text{scene}$'),
      'beat ⇒ scene',
    );
  });

  test('display math stands on its own', () {
    expect(
      withMathAsText('Before\n\n\$\$ a \\neq b \$\$\n\nAfter'),
      'Before\n\na ≠ b\n\nAfter',
    );
    expect(withMathAsText(r'\[ \sum x \]'), '∑ x');
  });

  test('prices, code and unknown commands stay as written', () {
    const prices = r'It cost $5 and then $10.';
    expect(withMathAsText(prices), prices);
    const code = 'Use `\$\\rightarrow\$` here';
    expect(withMathAsText(code), code);
    const fenced = '```\n\$\\rightarrow\$\n```\nthen \$\\to\$';
    expect(withMathAsText(fenced), '```\n\$\\rightarrow\$\n```\nthen →');
    const unknown = r'$\weirdthing x$';
    expect(withMathAsText(unknown), unknown);
    const unclosed = r'Streaming $\right';
    expect(withMathAsText(unclosed), unclosed);
  });

  test('a stray backtick does not keep the math after it from reading', () {
    expect(withMathAsText(r'A ` mark, then $a \to b$'), 'A ` mark, then a → b');
    expect(
      withMathAsText(r'``code ` $\to$ `` then $\to$'),
      r'``code ` $\to$ `` then →',
    );
  });

  test('Markdown escapes outside math are left for Markdown', () {
    const escaped = r'A \*literal\* star';
    expect(withMathAsText(escaped), escaped);
  });

  testWidgets('a Markdown block shows math as text', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownBlockView(source: r'Act one $\rightarrow$ act two'),
        ),
      ),
    );
    expect(find.text('Act one → act two', findRichText: true), findsOneWidget);
  });
}

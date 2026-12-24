import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextSpan plainSpans(
    BuildContext _,
    String source,
    List<StreamingTextRange> ranges,
  ) => streamingPlainTextSpanBuilder(
    source: source,
    ranges: ranges,
    style: const TextStyle(color: Colors.deepPurple),
  );

  Widget build(String content, bool streaming, {Duration? duration}) =>
      MaterialApp(
        home: StreamingContentFade(
          content: content,
          isStreaming: streaming,
          fadeDuration: duration ?? const Duration(milliseconds: 100),
          builder: (_, text) => Text('static:$text'),
          spanBuilder: plainSpans,
        ),
      );

  List<TextSpan> childSpans(WidgetTester tester) {
    final richText = tester.widget<RichText>(find.byType(RichText));
    return (richText.text as TextSpan).children!.cast<TextSpan>();
  }

  testWidgets('tracks each appended chunk independently', (tester) async {
    await tester.pumpWidget(build('The inter', true));
    await tester.pump(const Duration(milliseconds: 50));
    final firstOpacity = childSpans(tester).single.style!.color!.a;

    await tester.pumpWidget(build('The international', true));
    await tester.pump(const Duration(milliseconds: 20));
    final spans = childSpans(tester);

    expect(spans.map((span) => span.text), ['The inter', 'national']);
    expect(spans.first.style!.color!.a, greaterThan(firstOpacity));
    expect(spans.last.style!.color!.a, lessThan(spans.first.style!.color!.a));
  });

  testWidgets('uses TextSpan boundaries without changing line wrapping', (
    tester,
  ) async {
    const text = 'A very long international word should wrap normally.';
    await tester.pumpWidget(build(text, true));
    await tester.pumpWidget(build('$text More text', true));

    final streaming = tester.widget<RichText>(find.byType(RichText)).text;
    final static = TextSpan(text: '$text More text');
    for (final width in [120.0, 360.0]) {
      final streamingPainter = TextPainter(
        text: streaming,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      final staticPainter = TextPainter(
        text: static,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);

      expect(
        streamingPainter.computeLineMetrics().map((line) => line.width),
        staticPainter.computeLineMetrics().map((line) => line.width),
      );
      streamingPainter.dispose();
      staticPainter.dispose();
    }
  });

  testWidgets('keeps the streaming renderer until the final fade settles', (
    tester,
  ) async {
    await tester.pumpWidget(build('Hello', true));
    await tester.pumpWidget(build('Hello', false));
    expect(find.byType(RichText), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 110));
    expect(find.text('static:Hello'), findsOneWidget);
  });

  testWidgets(
    'static markdown builders remain available without a span builder',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StreamingContentFade(
            content: '**styled**',
            isStreaming: true,
            builder: (_, text) => Text('markdown:$text'),
          ),
        ),
      );

      expect(find.text('markdown:**styled**'), findsOneWidget);
    },
  );

  testWidgets('maps markdown source ranges onto visible inline text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StreamingMarkdownDocument(
          source: '**bold** and [link](https://example.com)',
          ranges: const [StreamingTextRange(start: 0, end: 38, opacity: .5)],
          blockBuilder: (_, source) => Text(source),
        ),
      ),
    );
    final span =
        tester.widget<RichText>(find.byType(RichText)).text as TextSpan;
    expect(span.toPlainText(), 'bold and link');
  });

  testWidgets('keeps a grapheme cluster in one fading range', (tester) async {
    await tester.pumpWidget(build('👩‍', true));
    await tester.pumpWidget(build('👩‍💻', true));
    final spans = childSpans(tester);
    expect(spans, hasLength(1));
    expect(spans.single.text, '👩‍💻');
  });

  testWidgets('animates an active markdown list in one RichText layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StreamingMarkdownDocument(
          source: '- One\n- Two',
          ranges: const [
            StreamingTextRange(start: 0, end: 5, opacity: .9),
            StreamingTextRange(start: 6, end: 11, opacity: .2),
          ],
          styleSheet: MarkdownStyleSheet(
            p: const TextStyle(color: Colors.black),
          ),
          blockBuilder: (_, source) => Text(source),
        ),
      ),
    );
    expect(find.byType(RichText), findsOneWidget);
    final span =
        tester.widget<RichText>(find.byType(RichText)).text as TextSpan;
    expect(span.toPlainText(), contains('• One\n• Two'));
    expect(span.toPlainText(), isNot(contains('-')));
    // Text.rich wraps the supplied span in a parent span, so collect alphas
    // recursively from the whole span tree.
    final alphas = <double>[];
    void collect(InlineSpan s) {
      if (s is TextSpan) {
        final a = s.style?.color?.a;
        if (a != null) alphas.add(a);
        s.children?.forEach(collect);
      }
    }

    collect(span);
    expect(alphas.any((alpha) => (alpha - .9).abs() < .01), isTrue);
    expect(alphas.any((alpha) => (alpha - .2).abs() < .01), isTrue);
  });

  testWidgets('reparses incomplete markdown without losing visible text', (
    tester,
  ) async {
    Widget document(String source) => MaterialApp(
      home: StreamingMarkdownDocument(
        source: source,
        ranges: [StreamingTextRange(start: 0, end: source.length, opacity: .5)],
        blockBuilder: (_, text) => Text(text),
      ),
    );
    await tester.pumpWidget(document('**bold'));
    await tester.pumpWidget(document('**bold**'));
    final span =
        tester.widget<RichText>(find.byType(RichText)).text as TextSpan;
    expect(span.toPlainText(), 'bold');
  });

  Future<String> streamedText(WidgetTester tester, String source) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StreamingMarkdownDocument(
          source: source,
          ranges: [
            StreamingTextRange(start: 0, end: source.length, opacity: .5),
          ],
          blockBuilder: (_, text) => Text('static:$text'),
        ),
      ),
    );
    return tester
        .widgetList<RichText>(find.byType(RichText))
        .map((widget) => widget.text.toPlainText())
        .join('|');
  }

  testWidgets('text with quotes and ampersands still fades in', (tester) async {
    expect(
      await streamedText(tester, '"Salt & <pepper>," she said.'),
      '"Salt & <pepper>," she said.',
    );
  });

  testWidgets('a line break in a paragraph reads as a space', (tester) async {
    expect(await streamedText(tester, 'One\ntwo'), 'One two');
    expect(await streamedText(tester, '```\none\ntwo'), contains('one\ntwo'));
  });

  testWidgets('an empty line in a code block does not end it', (tester) async {
    expect(
      await streamedText(tester, '```\none\n\n# two\n```\n\nAfter'),
      'static:```\none\n\n# two\n```|After',
    );
    expect(
      await streamedText(tester, '```\none\n\n# two'),
      contains('one\n\n# two'),
    );
  });

  testWidgets('preserves ordered-list markers while streaming', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StreamingMarkdownDocument(
          source: '3. Three\n4. Four',
          ranges: const [StreamingTextRange(start: 0, end: 16, opacity: .5)],
          blockBuilder: (_, source) => Text(source),
        ),
      ),
    );
    final span =
        tester.widget<RichText>(find.byType(RichText)).text as TextSpan;
    expect(span.toPlainText(), contains('3. Three\n4. Four'));
  });

  testWidgets('does not recreate equal completed blocks on animation updates', (
    tester,
  ) async {
    var builds = 0;
    Widget document(List<StreamingTextRange> ranges) => MaterialApp(
      home: StreamingMarkdownDocument(
        source: 'First paragraph\n\nSecond paragraph',
        ranges: ranges,
        blockBuilder: (_, text) {
          builds++;
          return Text(text);
        },
      ),
    );
    await tester.pumpWidget(
      document(const [StreamingTextRange(start: 18, end: 34, opacity: .2)]),
    );
    final initialBuilds = builds;
    await tester.pumpWidget(
      document(const [StreamingTextRange(start: 18, end: 34, opacity: .8)]),
    );
    expect(builds, initialBuilds);
  });

  testWidgets('replacement clears old ranges without a flash', (tester) async {
    await tester.pumpWidget(build('Old response', true));
    await tester.pumpWidget(build('Replacement', true));
    expect(childSpans(tester).map((span) => span.text), ['Replacement']);
  });
}

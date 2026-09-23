import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';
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

  testWidgets('keeps supported markdown block geometry at static handoff', (
    tester,
  ) async {
    final style = MarkdownStyleSheet(
      p: TextStyle(fontSize: 16, height: 1.4, color: Colors.black),
      h1: TextStyle(fontSize: 24, height: 1.2, color: Colors.black),
      h1Padding: EdgeInsets.symmetric(vertical: 8),
      pPadding: EdgeInsets.symmetric(vertical: 4),
    );
    Widget buildMarkdown(String source, bool streaming) => MaterialApp(
      home: SizedBox(
        width: 320,
        child: StreamingContentFade(
          content: source,
          isStreaming: streaming,
          fadeDuration: const Duration(milliseconds: 50),
          streamingBuilder: (context, source, ranges) =>
              StreamingMarkdownDocument(
                source: source,
                ranges: ranges,
                styleSheet: style,
                blockBuilder: (_, block) =>
                    MarkdownBody(data: block, styleSheet: style),
              ),
          builder: (_, source) => MarkdownBody(data: source, styleSheet: style),
        ),
      ),
    );

    for (final source in ['Paragraph text', '# Heading', '- One\n- Two']) {
      await tester.pumpWidget(buildMarkdown(source, true));
      final streamingSize = tester.getSize(find.byType(StreamingContentFade));
      await tester.pumpWidget(buildMarkdown(source, false));
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getSize(find.byType(StreamingContentFade)), streamingSize);
    }
  });

  testWidgets('keeps multi-block text positions at static handoff', (
    tester,
  ) async {
    final style = MarkdownStyleSheet(
      p: const TextStyle(
        fontSize: 16,
        height: 1.8,
        letterSpacing: .5,
        fontFamily: 'Merriweather',
        color: Colors.black,
      ),
      h1: const TextStyle(fontSize: 24, height: 1.2, color: Colors.black),
      h1Padding: const EdgeInsets.symmetric(vertical: 8),
      pPadding: const EdgeInsets.symmetric(vertical: 4),
      blockquote: const TextStyle(fontSize: 16, color: Colors.black),
      blockquotePadding: const EdgeInsets.only(left: 16),
      code: const TextStyle(fontSize: 14, color: Colors.black),
      codeblockPadding: const EdgeInsets.all(8),
    );
    const source =
        '# Heading\n\nParagraph\n\n- One\n- Two\n\n> Quote\n\n```\ncode\n```';
    Widget buildMarkdown(bool streaming) => MaterialApp(
      home: SizedBox(
        width: 320,
        child: StreamingContentFade(
          content: source,
          isStreaming: streaming,
          fadeDuration: const Duration(milliseconds: 50),
          streamingBuilder: (context, text, ranges) =>
              StreamingMarkdownDocument(
                source: text,
                ranges: ranges,
                styleSheet: style,
                blockBuilder: (_, block) => Markdown(
                  data: block,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  styleSheet: style,
                ),
              ),
          builder: (_, text) => Markdown(
            data: text,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            styleSheet: style,
          ),
        ),
      ),
    );
    await tester.pumpWidget(buildMarkdown(true));
    Finder textFinder(String text) => text == 'code'
        ? find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                (widget.text as TextSpan).toPlainText().contains(text),
          )
        : find.text(text);
    final before = <String, Offset>{
      for (final text in ['Heading', 'Paragraph', 'One', 'Quote', 'code'])
        text: tester.getTopLeft(textFinder(text)),
    };
    await tester.pumpWidget(buildMarkdown(false));
    await tester.pump(const Duration(milliseconds: 60));
    for (final entry in before.entries) {
      expect(tester.getTopLeft(textFinder(entry.key)), entry.value);
    }
  });

  testWidgets('replacement clears old ranges without a flash', (tester) async {
    await tester.pumpWidget(build('Old response', true));
    await tester.pumpWidget(build('Replacement', true));
    expect(childSpans(tester).map((span) => span.text), ['Replacement']);
  });

  testWidgets('keeps paragraph gaps stable as a paragraph completes', (
    tester,
  ) async {
    final style = MarkdownStyleSheet(
      p: const TextStyle(
        fontSize: 16,
        height: 1.8,
        letterSpacing: .5,
        fontFamily: 'Merriweather',
        color: Colors.black,
      ),
      pPadding: const EdgeInsets.only(bottom: 8),
      blockSpacing: 8,
    );
    Widget buildMarkdown(String source, bool streaming) => MaterialApp(
      home: SizedBox(
        width: 320,
        child: StreamingContentFade(
          content: source,
          isStreaming: streaming,
          fadeDuration: const Duration(milliseconds: 50),
          streamingBuilder: (context, text, ranges) =>
              StreamingMarkdownDocument(
                source: text,
                ranges: ranges,
                styleSheet: style,
                blockBuilder: (_, block) => Markdown(
                  data: block,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  styleSheet: style,
                ),
              ),
          builder: (_, text) => Markdown(
            data: text,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            styleSheet: style,
          ),
        ),
      ),
    );
    const source = 'First paragraph\n\nSecond paragraph';
    const fullSource = '$source\n\nThird paragraph';
    Finder textPosition(String text) {
      final direct = find.text(text);
      if (direct.evaluate().isNotEmpty) return direct;
      return find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            (widget.text as TextSpan).toPlainText().contains(text),
      );
    }

    await tester.pumpWidget(buildMarkdown('First paragraph', true));
    await tester.pumpWidget(buildMarkdown(source, true));
    final streamingGap =
        tester.getTopLeft(textPosition('Second paragraph')).dy -
        tester.getTopLeft(textPosition('First paragraph')).dy;

    await tester.pumpWidget(buildMarkdown(fullSource, true));
    final completedGap =
        tester.getTopLeft(textPosition('Second paragraph')).dy -
        tester.getTopLeft(textPosition('First paragraph')).dy;

    await tester.pumpWidget(buildMarkdown(fullSource, false));
    await tester.pump(const Duration(milliseconds: 60));
    final staticGap =
        tester.getTopLeft(textPosition('Second paragraph')).dy -
        tester.getTopLeft(textPosition('First paragraph')).dy;

    expect(completedGap, streamingGap);
    expect(staticGap, streamingGap);
  });

  testWidgets(
    'does not shrink when a standalone blank line closes a paragraph',
    (tester) async {
      final style = MarkdownStyleSheet(
        p: const TextStyle(fontSize: 16, height: 1.8, color: Colors.black),
        pPadding: const EdgeInsets.only(bottom: 8),
        blockSpacing: 8,
      );
      Widget buildMarkdown(String source) => MaterialApp(
        home: StreamingContentFade(
          content: source,
          isStreaming: true,
          fadeDuration: const Duration(milliseconds: 50),
          streamingBuilder: (_, text, ranges) => StreamingMarkdownDocument(
            source: text,
            ranges: ranges,
            styleSheet: style,
            blockBuilder: (_, block) => Markdown(
              data: block,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              styleSheet: style,
            ),
          ),
          builder: (_, text) => Markdown(
            data: text,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            styleSheet: style,
          ),
        ),
      );
      await tester.pumpWidget(buildMarkdown('First paragraph'));
      final activeHeight = tester
          .getSize(find.byType(StreamingContentFade))
          .height;
      await tester.pumpWidget(buildMarkdown('First paragraph\n\n'));
      expect(
        tester.getSize(find.byType(StreamingContentFade)).height,
        activeHeight,
      );
    },
  );
}

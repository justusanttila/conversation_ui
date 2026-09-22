import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Each received chunk is rendered as a FadeTransition wrapping a call to the
  // builder with that chunk's text.
  Finder chunkFades() => find.descendant(
    of: find.byType(StreamingContentFade),
    matching: find.byType(FadeTransition),
  );

  double opacityOf(FadeTransition fade) => fade.opacity.value;

  testWidgets('merges consecutive appends into a single flowing block', (
    tester,
  ) async {
    Widget build(String content) => MaterialApp(
      home: StreamingContentFade(
        content: content,
        isStreaming: true,
        fadeDuration: const Duration(milliseconds: 100),
        builder: (_, content) => Text(content),
      ),
    );

    await tester.pumpWidget(build('One two'));
    expect(chunkFades().evaluate().length, 1);

    // A mid-sentence append merges into the current block (no new fragment).
    await tester.pumpWidget(build('One two three'));
    expect(chunkFades().evaluate().length, 1);
    expect(find.text('One two three'), findsOneWidget);

    // A newline starts a new block.
    await tester.pumpWidget(build('One two three\nSecond line'));
    expect(chunkFades().evaluate().length, 2);
  });

  testWidgets('a new block fades in independently of settled blocks', (
    tester,
  ) async {
    Widget build(String content) => MaterialApp(
      home: StreamingContentFade(
        content: content,
        isStreaming: true,
        fadeDuration: const Duration(seconds: 1),
        builder: (_, content) => Text(content),
      ),
    );

    await tester.pumpWidget(build('First line'));
    await tester.pumpAndSettle();
    // First block fully faded in.
    expect(
      opacityOf(tester.widgetList<FadeTransition>(chunkFades()).single),
      1.0,
    );

    // A newline begins a second block that fades from transparent.
    await tester.pumpWidget(build('First line\nSecond'));
    final fades = tester.widgetList<FadeTransition>(chunkFades()).toList();
    expect(fades.length, 2);
    expect(opacityOf(fades[0]), 1.0);
    expect(opacityOf(fades[1]), lessThan(1.0));
  });

  testWidgets(
    'renders the full content through the builder when not streaming',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StreamingContentFade(
            content: 'Hello world',
            isStreaming: false,
            builder: (_, content) => Text('rendered:$content'),
          ),
        ),
      );

      expect(find.text('rendered:Hello world'), findsOneWidget);
    },
  );

  testWidgets('switches to the builder render when streaming ends', (
    tester,
  ) async {
    Widget build(String content, bool streaming) => MaterialApp(
      home: StreamingContentFade(
        content: content,
        isStreaming: streaming,
        fadeDuration: const Duration(seconds: 1),
        builder: (_, content) => Text(content),
      ),
    );

    await tester.pumpWidget(build('Hello', true));
    await tester.pumpWidget(build('Hello world', false));

    // Once streaming ends, the builder takes over with the full content.
    expect(chunkFades(), findsNothing);
    expect(find.text('Hello world'), findsOneWidget);
  });
}

import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('whitespace, blocked, and disabled composers cannot submit', (
    tester,
  ) async {
    var submissions = 0;
    final text = TextEditingController(text: '  ');
    final focus = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: text,
            focusNode: focus,
            mode: ComposerMode.compose,
            onSubmit: (_) => submissions++,
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<IconButton>(
            find.byKey(const Key('conversation-composer-submit')),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'hello',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    expect(submissions, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: text,
            focusNode: focus,
            mode: ComposerMode.blocked,
            onSubmit: (_) => submissions++,
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const Key('conversation-composer-submit')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('busy mode keeps cancellation available and submission hidden', (
    tester,
  ) async {
    var cancelled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: TextEditingController(text: 'draft'),
            focusNode: FocusNode(),
            mode: ComposerMode.busy,
            status: 'Writing…',
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('conversation-composer-submit')), findsNothing);
    await tester.tap(find.byKey(const Key('conversation-composer-cancel')));
    expect(cancelled, isTrue);
    expect(find.text('Writing…'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('conversation-composer-field')),
          )
          .maxLines,
      10,
    );
  });

  group('keyboard sending', () {
    Future<List<String>> pumpComposer(
      WidgetTester tester, {
      required bool submitOnEnter,
    }) async {
      final sent = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationComposer(
              controller: TextEditingController(),
              focusNode: FocusNode(),
              submitOnEnter: submitOnEnter,
              onSubmit: sent.add,
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        'hello',
      );
      await tester.pump();
      return sent;
    }

    Future<void> shiftEnter(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }

    testWidgets('with submitOnEnter, Enter sends and Shift+Enter does not', (
      tester,
    ) async {
      final sent = await pumpComposer(tester, submitOnEnter: true);
      await shiftEnter(tester);
      expect(sent, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, ['hello']);
    });

    testWidgets('with submitOnEnter, Enter does not send a word being '
        'composed', (tester) async {
      final sent = await pumpComposer(tester, submitOnEnter: true);
      final field = tester.widget<TextField>(
        find.byKey(const Key('conversation-composer-field')),
      );
      field.controller!.value = const TextEditingValue(
        text: 'hello',
        composing: TextRange(start: 0, end: 5),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, isEmpty);
    });

    testWidgets('by default, Shift+Enter sends and Enter does not', (
      tester,
    ) async {
      final sent = await pumpComposer(tester, submitOnEnter: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, isEmpty);
      await shiftEnter(tester);
      expect(sent, ['hello']);
    });
  });
}

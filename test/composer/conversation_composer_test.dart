import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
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
            find.descendant(
              of: find.byKey(const Key('conversation-composer-submit')),
              matching: find.byType(IconButton),
            ),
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
            find.descendant(
              of: find.byKey(const Key('conversation-composer-submit')),
              matching: find.byType(IconButton),
            ),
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

  testWidgets('a button inside the field stays clear of its border', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          iconButtonTheme: IconButtonThemeData(
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(40, 40)),
            ),
          ),
        ),
        home: Scaffold(
          body: ConversationComposer(
            controller: TextEditingController(text: 'hi'),
            focusNode: FocusNode(),
            mode: ComposerMode.compose,
            submitInsideField: true,
            onSubmit: (_) {},
          ),
        ),
      ),
    );

    final field = tester.getRect(
      find.byKey(const Key('conversation-composer-field')),
    );
    final button = tester.getRect(
      find.byKey(const Key('conversation-composer-submit')),
    );
    expect(field.contains(button.topLeft), isTrue);
    expect(button.height, lessThanOrEqualTo(32));
    expect(field.top + 4, lessThanOrEqualTo(button.top));
    expect(field.bottom - 4, greaterThanOrEqualTo(button.bottom));
    expect(field.right - 4, greaterThanOrEqualTo(button.right));
  });

  testWidgets('a button inside the field still shows its hover', (
    tester,
  ) async {
    const hover = Color(0xFF123456);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          iconButtonTheme: IconButtonThemeData(
            style: ButtonStyle(
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              overlayColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.hovered) ? hover : null,
              ),
            ),
          ),
        ),
        home: Scaffold(
          body: ConversationComposer(
            controller: TextEditingController(text: 'hi'),
            focusNode: FocusNode(),
            mode: ComposerMode.compose,
            submitInsideField: true,
            onSubmit: (_) {},
          ),
        ),
      ),
    );
    final button = find.byKey(const Key('conversation-composer-submit'));
    final material = find.descendant(
      of: button,
      matching: find.byType(Material),
    );
    final box = tester.renderObject<RenderBox>(material);
    expect(
      box,
      isNot(
        paints..rect(rect: const Rect.fromLTWH(0, 0, 32, 32), color: hover),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(button));
    await tester.pumpAndSettle();
    expect(
      box,
      paints..rect(rect: const Rect.fromLTWH(0, 0, 32, 32), color: hover),
    );
  });

  testWidgets('an app draws the action button and the composer drives it', (
    tester,
  ) async {
    final text = TextEditingController();
    final sent = <String>[];
    var cancelled = false;
    final actions = <ComposerAction>[];
    Widget composer(ComposerMode mode) => MaterialApp(
      home: Scaffold(
        body: ConversationComposer(
          controller: text,
          focusNode: FocusNode(),
          mode: mode,
          submitInsideField: true,
          onSubmit: sent.add,
          onCancel: () => cancelled = true,
          actionBuilder: (context, action) {
            actions.add(action);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: action.onPressed,
              child: const SizedBox.square(dimension: 24),
            );
          },
        ),
      ),
    );

    await tester.pumpWidget(composer(ComposerMode.compose));
    expect(find.byType(IconButton), findsNothing);
    expect(actions.last.kind, ComposerActionKind.send);
    expect(actions.last.onPressed, isNull);
    expect(actions.last.insideField, isTrue);

    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'hello',
    );
    await tester.pump();
    expect(actions.last.tooltip, 'Send message');
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    expect(sent, ['hello']);

    await tester.pumpWidget(composer(ComposerMode.edit));
    expect(actions.last.kind, ComposerActionKind.saveEdit);

    await tester.pumpWidget(composer(ComposerMode.busy));
    expect(actions.last.kind, ComposerActionKind.stop);
    await tester.tap(find.byKey(const Key('conversation-composer-cancel')));
    expect(cancelled, isTrue);
  });

  testWidgets('an app styles the field and keeps the hint and button', (
    tester,
  ) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(25));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: text,
            focusNode: focus,
            hintText: 'Ask',
            submitInsideField: true,
            onSubmit: (_) {},
            decoration: InputDecoration(
              filled: true,
              border: border,
              contentPadding: const EdgeInsets.fromLTRB(20, 14, 6, 14),
            ),
          ),
        ),
      ),
    );
    final field = tester.widget<TextField>(
      find.byKey(const Key('conversation-composer-field')),
    );
    expect(field.decoration!.filled, isTrue);
    expect(field.decoration!.border, border);
    expect(field.decoration!.hintText, 'Ask');
    expect(field.decoration!.suffixIcon, isNotNull);
    expect(find.byKey(const Key('conversation-composer-submit')), findsOne);
  });

  testWidgets(
    'sending closes the keyboard on phones, and the reply ending does not '
    'bring it back',
    (tester) async {
      final text = TextEditingController();
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);
      Widget composer(ComposerMode mode) => MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: text,
            focusNode: focus,
            mode: mode,
            onSubmit: (_) => text.clear(),
          ),
        ),
      );
      await tester.pumpWidget(composer(ComposerMode.compose));
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        'hello',
      );
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      await tester.pumpWidget(composer(ComposerMode.busy));
      await tester.pumpWidget(composer(ComposerMode.compose));
      final phone =
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
      // Desktops keep the field focused for the next message.
      expect(focus.hasFocus, !phone);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('sending with Enter keeps the field focused on desktops', (
    tester,
  ) async {
    final text = TextEditingController();
    final focus = FocusNode();
    addTearDown(text.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationComposer(
            controller: text,
            focusNode: focus,
            submitOnEnter: true,
            onSubmit: (_) => text.clear(),
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'hello',
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(text.text, isEmpty);
    expect(focus.hasFocus, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}

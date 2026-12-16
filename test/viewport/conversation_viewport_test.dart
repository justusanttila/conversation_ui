import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<ConversationItem> items(int count) => List<ConversationItem>.generate(
    count,
    (index) => ConversationItem(
      id: 'item-$index',
      role: index.isEven ? ConversationRole.user : ConversationRole.assistant,
      blocks: [TextBlock('message $index')],
    ),
  );

  testWidgets('renders generic blocks and routes action intents by stable ID', (
    tester,
  ) async {
    ConversationActionIntent? intent;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationViewport(
            items: items(1),
            controller: ConversationController(),
            actions: ConversationActionPolicy(
              visible: (_) => {ConversationActionKind.copy},
              onIntent: (value) => intent = value,
            ),
          ),
        ),
      ),
    );

    expect(find.text('message 0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('conversation-action-item-0-copy')));
    expect(intent?.itemId, 'item-0');
    expect(intent?.kind, ConversationActionKind.copy);
  });

  testWidgets('the anchor is seen again when a scroll ends on it', (
    tester,
  ) async {
    // The scroll's last move happens before the list lays out, so the
    // answer must not wait for another scroll or touch.
    final reports = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationViewport(
            items: items(40),
            controller: ConversationController(),
            anchorItemId: 'item-38',
            onAnchorBelowViewportChanged: reports.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;

    position.jumpTo(0);
    await tester.pump();
    await tester.pump();
    expect(reports.last, isTrue);

    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(reports.last, isFalse);
  });

  testWidgets('the anchor is reported afresh after the transcript is swapped', (
    tester,
  ) async {
    // As an app switching to another branch of a chat does: other items,
    // then a jump to the end. Apps show their scroll-down button from these
    // reports alone, so scrolling up again must report it.
    final reports = <bool>[];
    final controller = ConversationController();
    var shown = items(40);
    late StateSetter setItems;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setItems = setState;
              return ConversationViewport(
                items: shown,
                controller: controller,
                anchorItemId: shown[shown.length - 2].id,
                onAnchorBelowViewportChanged: reports.add,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(reports.last, isTrue);

    setItems(() {
      shown = [
        for (final item in items(50))
          ConversationItem(
            id: 'other-${item.id}',
            role: item.role,
            blocks: item.blocks,
          ),
      ];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.scrollToBottom(animated: false);
    });
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
    expect(reports.last, isFalse);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(reports.last, isTrue);
  });

  testWidgets('a shorter viewport keeps the transcript end in view', (
    tester,
  ) async {
    // As a keyboard opening under a Scaffold does: the body shrinks, and
    // its MediaQuery shows no inset.
    final below = ValueNotifier<double>(0);
    addTearDown(below.dispose);
    final controller = ConversationController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<double>(
            valueListenable: below,
            builder: (context, height, _) => Column(
              children: [
                Expanded(
                  child: ConversationViewport(
                    items: items(40),
                    controller: controller,
                  ),
                ),
                SizedBox(height: height),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, position.maxScrollExtent);

    for (final height in [80.0, 160.0, 300.0]) {
      below.value = height;
      await tester.pump();
      await tester.pump();
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    }
    expect(find.text('message 39'), findsOneWidget);
  });

  testWidgets('holdBottom keeps a longer last item at the bottom in the '
      'frame it first shows', (tester) async {
    // As an app swapping the last reply for a longer version of it: a
    // scroll asked for after the frame would show one frame with the new
    // end below the screen.
    final transcript = ValueNotifier<List<ConversationItem>>(items(20));
    addTearDown(transcript.dispose);
    final controller = ConversationController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<List<ConversationItem>>(
            valueListenable: transcript,
            builder: (context, value, _) =>
                ConversationViewport(items: value, controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, position.maxScrollExtent);
    final before = position.maxScrollExtent;

    controller.holdBottom();
    transcript.value = [
      ...transcript.value.sublist(0, 19),
      ConversationItem(
        id: 'item-19-variant',
        role: ConversationRole.assistant,
        blocks: [TextBlock(List.filled(30, 'a longer line').join('\n'))],
      ),
    ];
    await tester.pump();

    expect(position.maxScrollExtent, greaterThan(before + 200));
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    expect(controller.isNearBottom(threshold: 1), isTrue);
  });

  group('a shorter viewport', () {
    final below = ValueNotifier<double>(0);
    tearDownAll(below.dispose);

    Future<ScrollPosition> pump(WidgetTester tester) async {
      below.value = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<double>(
              valueListenable: below,
              builder: (context, height, _) => Column(
                children: [
                  Expanded(
                    child: ConversationViewport(
                      items: items(40),
                      controller: ConversationController(),
                    ),
                  ),
                  SizedBox(height: height),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
    }

    Future<void> keyboard(WidgetTester tester) async {
      for (final height in [80.0, 160.0, 240.0]) {
        below.value = height;
        await tester.pump();
        await tester.pump();
      }
    }

    testWidgets('pushes the text up for a reader who scrolled back down', (
      tester,
    ) async {
      final position = await pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      // Back down, to just short of the very end.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -290));
      await tester.pumpAndSettle();
      final end = position.maxScrollExtent;
      expect(position.pixels, closeTo(end - 10, 1));

      await keyboard(tester);
      expect(position.pixels, closeTo(position.maxScrollExtent - 10, 1));
    });

    testWidgets('leaves a reader who scrolled away where they are', (
      tester,
    ) async {
      final position = await pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      final read = position.pixels;

      await keyboard(tester);
      expect(position.pixels, closeTo(read, 0.5));
    });
  });

  testWidgets(
    'missing stable IDs fail safely and duplicate IDs explain the contract',
    (tester) async {
      final controller = ConversationController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationViewport(items: items(2), controller: controller),
          ),
        ),
      );
      expect(
        await controller.scrollToItem('missing', animated: false),
        isFalse,
      );

      expect(
        () => ConversationViewport(
          items: [
            ConversationItem(
              id: 'same',
              role: ConversationRole.user,
              blocks: const [],
            ),
            ConversationItem(
              id: 'same',
              role: ConversationRole.assistant,
              blocks: const [],
            ),
          ],
          controller: ConversationController(),
        ),
        throwsAssertionError,
      );
    },
  );

  testWidgets(
    'controller locates stable IDs after replacement and supports repeat intents',
    (tester) async {
      final controller = ConversationController();
      final initialItems = items(30);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 180,
              child: ConversationViewport(
                items: initialItems,
                controller: controller,
                behavior: const ConversationBehavior(
                  initialPosition: InitialConversationPosition.none,
                ),
              ),
            ),
          ),
        ),
      );

      expect(controller.isAttached, isTrue);
      expect(await controller.scrollToItem('item-20', animated: false), isTrue);
      expect(await controller.scrollToItem('item-20', animated: false), isTrue);
      await tester.pump();

      final replacement = initialItems
          .map((item) => item.copyWith())
          .toList(growable: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 180,
              child: ConversationViewport(
                items: replacement,
                controller: controller,
                behavior: const ConversationBehavior(
                  initialPosition: InitialConversationPosition.none,
                ),
              ),
            ),
          ),
        ),
      );

      expect(await controller.scrollToItem('item-20', animated: false), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('controller scrolls to the actual viewport top', (tester) async {
    final controller = ConversationController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: ConversationViewport(
              items: items(30),
              controller: controller,
              behavior: const ConversationBehavior(
                initialPosition: InitialConversationPosition.none,
              ),
            ),
          ),
        ),
      ),
    );

    await controller.scrollToBottom(animated: false);
    await tester.pumpAndSettle();
    final scrollable = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .singleWhere((candidate) => candidate.position.maxScrollExtent > 0);
    expect(scrollable.position.pixels, greaterThan(0));

    expect(await controller.scrollToTop(), isTrue);
    await tester.pump();
    expect(scrollable.position.pixels, 0);
  });

  testWidgets('streaming bottom scroll stops at the last conversation row', (
    tester,
  ) async {
    final controller = ConversationController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: ConversationViewport(
              items: items(30),
              controller: controller,
              streamingItemId: 'item-29',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .singleWhere((candidate) => candidate.position.maxScrollExtent > 0);
    expect(await controller.scrollToBottom(animated: false), isTrue);
    await tester.pump();
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
  });

  group('an item written further up', () {
    List<ConversationItem> withItem5(String text) => [
      for (final item in items(30))
        item.id == 'item-5'
            ? ConversationItem(
                id: item.id,
                role: item.role,
                blocks: [TextBlock(text)],
              )
            : item,
    ];

    Future<ConversationController> pump(
      WidgetTester tester,
      List<ConversationItem> list,
    ) async {
      final controller = ConversationController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: ConversationViewport(
                items: list,
                controller: controller,
                streamingItemId: 'item-5',
                behavior: const ConversationBehavior(
                  initialPosition: InitialConversationPosition.none,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('leaves the text on screen still while it is above it', (
      tester,
    ) async {
      final controller = await pump(tester, withItem5('a'));
      await controller.scrollToItem('item-6', alignment: 0);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('message 7')).dy;

      for (final lines in [3, 8, 20]) {
        await pump(tester, withItem5(List.filled(lines, 'line').join('\n')));
        expect(tester.getTopLeft(find.text('message 7')).dy, before);
      }
    });

    testWidgets('pushes the text below down while it can be seen', (
      tester,
    ) async {
      final controller = await pump(tester, withItem5('a'));
      await controller.scrollToItem('item-5', alignment: 0);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('message 6')).dy;
      await pump(tester, withItem5('a\nb\nc'));
      expect(tester.getTopLeft(find.text('message 6')).dy, greaterThan(before));
    });
  });

  testWidgets('manualScroll behavior does not follow a growing reply', (
    tester,
  ) async {
    Widget build(int step, ConversationBehavior behavior) {
      final base = items(20);
      final transcript = [
        ...base.take(base.length - 1),
        ConversationItem(
          id: base.last.id,
          role: ConversationRole.assistant,
          blocks: [TextBlock('streamed ${'word ' * step * 6}')],
        ),
      ];
      return MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: ConversationViewport(
              items: transcript,
              controller: ConversationController(),
              streamingItemId: transcript.last.id,
              behavior: behavior,
            ),
          ),
        ),
      );
    }

    Future<(double, double)> grow(ConversationBehavior behavior) async {
      await tester.pumpWidget(
        build(
          1,
          const ConversationBehavior(
            initialPosition: InitialConversationPosition.bottom,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final before = position.pixels;
      await tester.pumpWidget(build(8, behavior));
      await tester.pump();
      await tester.pump();
      return (before, position.pixels);
    }

    final followed = await grow(const ConversationBehavior());
    expect(followed.$2, greaterThan(followed.$1));

    final held = await grow(const ConversationBehavior.manualScroll());
    expect(held.$2, closeTo(held.$1, 0.5));
  });

  group('user scroll overrides following the bottom', () {
    Widget streaming(
      ConversationController controller,
      List<ConversationItem> transcript,
    ) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 180,
          child: ConversationViewport(
            items: transcript,
            controller: controller,
            streamingItemId: transcript.last.id,
          ),
        ),
      ),
    );

    List<ConversationItem> grown(List<ConversationItem> base, int step) => [
      ...base.take(base.length - 1),
      ConversationItem(
        id: base.last.id,
        role: ConversationRole.assistant,
        blocks: [TextBlock('streamed ${'word ' * step * 6}')],
      ),
    ];

    testWidgets('a small drag up stops the follow at once', (tester) async {
      final controller = ConversationController();
      final base = items(20);
      await tester.pumpWidget(streaming(controller, grown(base, 1)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, position.maxScrollExtent);

      // Still inside the near-bottom threshold, yet the reader has left.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 30));
      await tester.pump();
      final held = position.pixels;
      expect(held, lessThan(position.maxScrollExtent));

      for (var step = 2; step < 6; step++) {
        await tester.pumpWidget(streaming(controller, grown(base, step)));
        await tester.pump();
        await tester.pump();
        expect(position.pixels, closeTo(held, 0.5));
      }
    });

    testWidgets('scrolling back to the end resumes following', (tester) async {
      final controller = ConversationController();
      final base = items(20);
      await tester.pumpWidget(streaming(controller, grown(base, 1)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 30));
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(position.pixels, position.maxScrollExtent);

      await tester.pumpWidget(streaming(controller, grown(base, 5)));
      await tester.pump();
      await tester.pump();
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    });

    testWidgets('an explicit scrollToBottom reattaches', (tester) async {
      final controller = ConversationController();
      final base = items(20);
      await tester.pumpWidget(streaming(controller, grown(base, 1)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 30));
      await tester.pump();
      await controller.scrollToBottom(animated: false);
      await tester.pump();

      await tester.pumpWidget(streaming(controller, grown(base, 5)));
      await tester.pump();
      await tester.pump();
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    });
  });

  group('reserved trailing viewport', () {
    Widget viewport(
      ConversationController controller, {
      required List<ConversationItem> items,
      required bool reserve,
      ConversationItemId? streamingItemId,
    }) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 180,
          child: ConversationViewport(
            items: items,
            controller: controller,
            streamingItemId: streamingItemId,
            reserveTrailingViewport: reserve,
          ),
        ),
      ),
    );

    ScrollPosition position(WidgetTester tester) =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

    double topOf(WidgetTester tester, String text) =>
        tester.getRect(find.text(text)).top -
        tester.getRect(find.byType(CustomScrollView)).top;

    testWidgets('lets the last item scroll to the top', (tester) async {
      final controller = ConversationController();
      await tester.pumpWidget(
        viewport(controller, items: items(8), reserve: true),
      );
      await tester.pumpAndSettle();

      expect(await controller.scrollToItem('item-7', animated: false), isTrue);
      await tester.pump();
      expect(topOf(tester, 'message 7'), lessThan(40));
    });

    testWidgets('does not follow a growing reply to the bottom', (
      tester,
    ) async {
      final controller = ConversationController();
      final transcript = items(8);
      await tester.pumpWidget(
        viewport(
          controller,
          items: transcript,
          reserve: true,
          streamingItemId: 'item-7',
        ),
      );
      await tester.pumpAndSettle();
      await controller.scrollToItem('item-6', animated: false);
      await tester.pump();
      final before = position(tester).pixels;

      await tester.pumpWidget(
        viewport(
          controller,
          items: [
            ...transcript.take(7),
            ConversationItem(
              id: 'item-7',
              role: ConversationRole.assistant,
              blocks: [TextBlock('message 7 ' * 20)],
            ),
          ],
          reserve: true,
          streamingItemId: 'item-7',
        ),
      );
      await tester.pumpAndSettle();
      expect(position(tester).pixels, before);
    });

    testWidgets('scrollToBottom shows the transcript end, not the space', (
      tester,
    ) async {
      final controller = ConversationController();
      await tester.pumpWidget(
        viewport(controller, items: items(30), reserve: true),
      );
      await tester.pumpAndSettle();

      expect(await controller.scrollToBottom(animated: false), isTrue);
      await tester.pump();
      final scroll = position(tester);
      expect(
        scroll.pixels,
        closeTo(scroll.maxScrollExtent - scroll.viewportDimension, 1),
      );
      expect(controller.isNearBottom(), isTrue);
    });

    testWidgets('a shorter viewport does not pull the pinned item down', (
      tester,
    ) async {
      final below = ValueNotifier<double>(0);
      addTearDown(below.dispose);
      final controller = ConversationController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<double>(
              valueListenable: below,
              builder: (context, height, _) => Column(
                children: [
                  Expanded(
                    child: ConversationViewport(
                      items: items(40),
                      controller: controller,
                      reserveTrailingViewport: true,
                    ),
                  ),
                  SizedBox(height: height),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await controller.scrollToItem('item-39', animated: false);
      await tester.pump();
      final before = position(tester).pixels;

      below.value = 200;
      await tester.pump();
      await tester.pump();
      expect(position(tester).pixels, closeTo(before, 0.5));
    });

    testWidgets('anchored reserve is eaten away without moving the pin', (
      tester,
    ) async {
      final controller = ConversationController();
      List<ConversationItem> transcript(int words) => [
        ...items(9),
        ConversationItem(
          id: 'item-9',
          role: ConversationRole.user,
          blocks: const [TextBlock('question')],
        ),
        ConversationItem(
          id: 'reply',
          role: ConversationRole.assistant,
          blocks: [TextBlock('reply ${'word ' * words}')],
        ),
      ];
      Widget build(int words) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: ConversationViewport(
              items: transcript(words),
              controller: controller,
              streamingItemId: 'reply',
              reserveTrailingViewport: true,
              reserveAnchorItemId: 'item-9',
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      await controller.scrollToItem('item-9', animated: false, alignment: 0);
      await tester.pumpAndSettle();
      final scroll = position(tester);
      final pinned = scroll.pixels;
      final extent = scroll.maxScrollExtent;
      expect(pinned, greaterThan(0));
      // Just enough space to pin the question, not a whole extra viewport.
      expect(extent, closeTo(pinned, 2));

      // A growing reply fills the space: the pin and extent stay put.
      for (final words in [20, 60]) {
        await tester.pumpWidget(build(words));
        await tester.pumpAndSettle();
        expect(scroll.pixels, closeTo(pinned, 1));
        expect(scroll.maxScrollExtent, closeTo(pinned, 2));
      }

      // Once the reply exceeds a screen the reserve is gone entirely.
      await tester.pumpWidget(build(600));
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(pinned, 1));
      final transcriptOnly = scroll.maxScrollExtent;
      await tester.pumpWidget(build(1200));
      await tester.pumpAndSettle();
      expect(scroll.maxScrollExtent, greaterThan(transcriptOnly));
    });

    testWidgets('a reply is followed once the reader scrolls to its end', (
      tester,
    ) async {
      final controller = ConversationController();
      List<ConversationItem> transcript(int words) => [
        ...items(9),
        ConversationItem(
          id: 'item-9',
          role: ConversationRole.user,
          blocks: const [TextBlock('question')],
        ),
        ConversationItem(
          id: 'reply',
          role: ConversationRole.assistant,
          blocks: [TextBlock('reply ${'word ' * words}')],
        ),
      ];
      Widget build(int words) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: ConversationViewport(
              items: transcript(words),
              controller: controller,
              streamingItemId: 'reply',
              reserveTrailingViewport: true,
              reserveAnchorItemId: 'item-9',
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      await controller.scrollToItem('item-9', animated: false, alignment: 0);
      await tester.pumpAndSettle();
      final scroll = position(tester);
      final pinned = scroll.pixels;

      // Past the reserve, the reply runs on below without moving the page.
      await tester.pumpWidget(build(600));
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(pinned, 1));

      // The reader scrolls down to its end: now it is followed.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(scroll.maxScrollExtent, 1));
      await tester.pumpWidget(build(900));
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(scroll.maxScrollExtent, 1));

      // Scrolling back up stops it.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 100));
      await tester.pumpAndSettle();
      final read = scroll.pixels;
      await tester.pumpWidget(build(1200));
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(read, 1));
    });

    testWidgets('anchored reserve is capped by the pin alignment', (
      tester,
    ) async {
      final controller = ConversationController();
      List<ConversationItem> transcript(int words) => [
        ...items(9),
        ConversationItem(
          id: 'item-9',
          role: ConversationRole.user,
          blocks: const [TextBlock('question')],
        ),
        ConversationItem(
          id: 'reply',
          role: ConversationRole.assistant,
          blocks: [TextBlock('reply ${'word ' * words}')],
        ),
      ];
      Widget build(int words) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: ConversationViewport(
              items: transcript(words),
              controller: controller,
              streamingItemId: 'reply',
              reserveTrailingViewport: true,
              reserveAnchorItemId: 'item-9',
              reserveAnchorAlignment: 0.1,
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      await controller.scrollToItem('item-9', animated: false, alignment: 0);
      await tester.pumpAndSettle();
      final scroll = position(tester);
      final pinned = scroll.pixels;
      final extent = scroll.maxScrollExtent;
      expect(pinned, greaterThan(0));
      // Just enough space to pin the question, not a whole extra viewport.
      expect(extent, closeTo(pinned, 2));

      // Pinned at 10% of the viewport: the reserve is capped to match, so the
      // extent is the pin position and no full screen of blank space exists.
      expect(scroll.maxScrollExtent, closeTo(pinned, 2));
      expect(
        tester.getTopLeft(find.text('question')).dy,
        closeTo(0.1 * 400 + 12, 2),
      );
    });

    testWidgets(
      'keyboard and composer changes keep the pin in the same frame',
      (tester) async {
        final controller = ConversationController();
        Widget build({required double height, required double inset}) =>
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    height: height,
                    child: ConversationViewport(
                      items: [
                        ...items(9),
                        ConversationItem(
                          id: 'item-9',
                          role: ConversationRole.user,
                          blocks: const [TextBlock('question')],
                        ),
                        ConversationItem(
                          id: 'reply',
                          role: ConversationRole.assistant,
                          blocks: const [TextBlock('short reply')],
                        ),
                      ],
                      controller: controller,
                      streamingItemId: 'reply',
                      bottomInset: inset,
                      reserveTrailingViewport: true,
                      reserveAnchorItemId: 'item-9',
                    ),
                  ),
                ),
              ),
            );

        await tester.pumpWidget(build(height: 400, inset: 0));
        await tester.pumpAndSettle();
        await controller.scrollToItem('item-9', animated: false, alignment: 0);
        await tester.pumpAndSettle();
        final scroll = position(tester);
        // Judge by where the question sits on screen: the list is virtualized,
        // so correcting row estimates may legitimately shift raw offsets.
        final pinnedTop = tester.getTopLeft(find.text('question')).dy;

        // Each change is checked after one frame, not after settling: a value
        // measured post-frame would clamp the position for a frame.
        for (final (height, inset) in [
          (300.0, 0.0),
          (400.0, 0.0),
          (400.0, 90.0),
          (400.0, 0.0),
          (250.0, 60.0),
          (400.0, 60.0),
          (400.0, 0.0),
        ]) {
          await tester.pumpWidget(build(height: height, inset: inset));
          await tester.pump();
          expect(
            tester.getTopLeft(find.text('question')).dy,
            closeTo(pinnedTop, 1),
            reason: '$height/$inset',
          );
          expect(
            scroll.pixels,
            lessThanOrEqualTo(scroll.maxScrollExtent + 0.5),
          );
        }
      },
    );

    testWidgets('the reserve is released by default when streaming ends', (
      tester,
    ) async {
      final controller = ConversationController();
      Widget build({
        required String? streaming,
        ConversationBehavior behavior = const ConversationBehavior(),
      }) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: ConversationViewport(
              items: items(30),
              controller: controller,
              streamingItemId: streaming,
              reserveTrailingViewport: true,
              behavior: behavior,
            ),
          ),
        ),
      );

      Future<void> run(ConversationBehavior behavior, bool released) async {
        await tester.pumpWidget(
          build(streaming: 'item-29', behavior: behavior),
        );
        await tester.pumpAndSettle();
        final reserved = position(tester).maxScrollExtent;
        await tester.pumpWidget(build(streaming: null, behavior: behavior));
        await tester.pumpAndSettle();
        if (released) {
          expect(
            position(tester).maxScrollExtent,
            lessThan(reserved - position(tester).viewportDimension + 1),
          );
        } else {
          expect(position(tester).maxScrollExtent, closeTo(reserved, 1));
        }
      }

      await run(const ConversationBehavior(), true);
      await run(
        const ConversationBehavior(releaseReserveWhenStreamEnds: false),
        false,
      );
    });

    testWidgets('a reply that arrives whole releases the reserve', (
      tester,
    ) async {
      final controller = ConversationController();
      List<ConversationItem> transcript({
        bool question = false,
        bool reply = false,
      }) => [
        ...items(10),
        if (question)
          ConversationItem(
            id: 'question',
            role: ConversationRole.user,
            blocks: const [TextBlock('question')],
          ),
        if (reply)
          ConversationItem(
            id: 'reply',
            role: ConversationRole.assistant,
            blocks: const [TextBlock('reply')],
          ),
      ];
      Widget build(List<ConversationItem> list, {bool reserve = true}) =>
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 300,
                child: ConversationViewport(
                  items: list,
                  controller: controller,
                  reserveTrailingViewport: reserve,
                ),
              ),
            ),
          );

      await tester.pumpWidget(build(transcript()));
      await tester.pumpAndSettle();
      final scroll = position(tester);
      final reserved = scroll.maxScrollExtent;

      // A user item is not a reply: the reserve stays.
      await tester.pumpWidget(build(transcript(question: true)));
      await tester.pumpAndSettle();
      expect(scroll.maxScrollExtent, greaterThanOrEqualTo(reserved - 1));

      // The assistant item arriving ends it.
      await tester.pumpWidget(build(transcript(question: true, reply: true)));
      await tester.pumpAndSettle();
      final afterReply = scroll.maxScrollExtent;
      // Equal to the same transcript with no reserve at all.
      await tester.pumpWidget(
        build(transcript(question: true, reply: true), reserve: false),
      );
      await tester.pumpAndSettle();
      expect(afterReply, closeTo(scroll.maxScrollExtent, 1));
    });

    testWidgets('releasing the space removes it', (tester) async {
      final controller = ConversationController();
      await tester.pumpWidget(
        viewport(controller, items: items(30), reserve: false),
      );
      await tester.pumpAndSettle();
      final unreserved = position(tester).maxScrollExtent;

      await tester.pumpWidget(
        viewport(controller, items: items(30), reserve: true),
      );
      await tester.pump();
      expect(
        position(tester).maxScrollExtent,
        closeTo(unreserved + position(tester).viewportDimension, 1),
      );

      await tester.pumpWidget(
        viewport(controller, items: items(30), reserve: false),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Mid-release: shrinking, not yet gone and no longer fully reserved.
      expect(position(tester).maxScrollExtent, greaterThan(unreserved + 1));
      expect(
        position(tester).maxScrollExtent,
        lessThan(unreserved + position(tester).viewportDimension - 1),
      );
      await tester.pumpAndSettle();
      expect(position(tester).maxScrollExtent, closeTo(unreserved, 1));
    });
  });

  testWidgets('loaded items honor the default initial bottom position', (
    tester,
  ) async {
    final controller = ConversationController();
    Widget build(List<ConversationItem> rows) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 180,
          child: ConversationViewport(items: rows, controller: controller),
        ),
      ),
    );

    await tester.pumpWidget(build(const []));
    await tester.pumpWidget(build(items(30)));
    await tester.pumpAndSettle();

    final scrollable = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .singleWhere((candidate) => candidate.position.maxScrollExtent > 0);
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
  });

  testWidgets('stable row keys preserve state and distinguish ID types', (
    tester,
  ) async {
    _StatefulRow.nextToken = 0;
    final controller = ConversationController();
    final initial = [
      ConversationItem(
        id: 1,
        role: ConversationRole.user,
        blocks: const [TextBlock('one')],
      ),
      ConversationItem(
        id: '1',
        role: ConversationRole.assistant,
        blocks: const [TextBlock('string one')],
      ),
    ];

    Widget build(List<ConversationItem> rows) => MaterialApp(
      home: Scaffold(
        body: ConversationViewport(
          items: rows,
          controller: controller,
          behavior: const ConversationBehavior(
            initialPosition: InitialConversationPosition.none,
          ),
          builders: ConversationBuilders(
            itemBuilder: (_, item, _) => _StatefulRow(id: item.id),
          ),
        ),
      ),
    );

    await tester.pumpWidget(build(initial));
    expect(find.text('1:0'), findsOneWidget);
    expect(find.text('1:1'), findsOneWidget);

    await tester.pumpWidget(build([initial[1], initial[0]]));
    expect(find.text('1:0'), findsOneWidget);
    expect(find.text('1:1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading builder is shown while the viewport is loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationViewport(
            items: const [],
            controller: ConversationController(),
            isLoading: true,
            builders: ConversationBuilders(
              loadingBuilder: (_) => const Text('Loading conversation'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Loading conversation'), findsOneWidget);
    expect(find.text('No messages yet'), findsNothing);
  });

  testWidgets(
    'retiring a keyed viewport preserves the replacement controller attachment',
    (tester) async {
      final controller = ConversationController();

      Widget buildViewports({required bool includeRetired}) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: Stack(
              children: [
                if (includeRetired)
                  ConversationViewport(
                    key: const ValueKey('retired-story'),
                    items: items(30),
                    controller: controller,
                    behavior: const ConversationBehavior(
                      initialPosition: InitialConversationPosition.none,
                    ),
                  ),
                ConversationViewport(
                  key: const ValueKey('active-story'),
                  items: items(30),
                  controller: controller,
                  behavior: const ConversationBehavior(
                    initialPosition: InitialConversationPosition.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildViewports(includeRetired: true));
      await tester.pumpWidget(buildViewports(includeRetired: false));
      await tester.pump();

      expect(controller.isAttached, isTrue);
      expect(await controller.scrollToTop(), isTrue);
      expect(await controller.scrollToBottom(animated: false), isTrue);
    },
  );

  group('followAppendedItemsWhenNearBottom', () {
    Widget build(
      ConversationController controller,
      List<ConversationItem> rows,
    ) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 180,
          child: ConversationViewport(
            items: rows,
            controller: controller,
            behavior: const ConversationBehavior(
              followAppendedItemsWhenNearBottom: true,
            ),
          ),
        ),
      ),
    );

    testWidgets('follows items added at the end', (tester) async {
      final controller = ConversationController();
      await tester.pumpWidget(build(controller, items(20)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, position.maxScrollExtent);
      final before = position.pixels;

      await tester.pumpWidget(build(controller, items(24)));
      await tester.pump();
      await tester.pump();
      expect(position.pixels, greaterThan(before));
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    });

    testWidgets('leaves a reader who scrolled up where they are', (
      tester,
    ) async {
      final controller = ConversationController();
      await tester.pumpWidget(build(controller, items(20)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 30));
      await tester.pump();
      final held = position.pixels;

      await tester.pumpWidget(build(controller, items(24)));
      await tester.pump();
      await tester.pump();
      expect(position.pixels, closeTo(held, 0.5));
    });
  });

  testWidgets('publishes the initial away-from-bottom state', (tester) async {
    final nearBottomStates = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: ConversationViewport(
              items: items(30),
              controller: ConversationController(),
              behavior: const ConversationBehavior(
                initialPosition: InitialConversationPosition.none,
              ),
              onNearBottomChanged: nearBottomStates.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(nearBottomStates, contains(false));
  });

  testWidgets('publishes away-from-bottom after a non-streaming append', (
    tester,
  ) async {
    final controller = ConversationController();
    final nearBottomStates = <bool>[];
    Widget build(List<ConversationItem> rows) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 180,
          child: ConversationViewport(
            items: rows,
            controller: controller,
            behavior: const ConversationBehavior(
              initialPosition: InitialConversationPosition.none,
            ),
            onNearBottomChanged: nearBottomStates.add,
          ),
        ),
      ),
    );

    await tester.pumpWidget(build(items(2)));
    await tester.pumpAndSettle();
    expect(controller.nearBottom, isTrue);

    await tester.pumpWidget(build(items(30)));
    await tester.pumpAndSettle();

    expect(controller.nearBottom, isFalse);
    expect(nearBottomStates.last, isFalse);
  });
}

class _StatefulRow extends StatefulWidget {
  static int nextToken = 0;

  final Object id;

  const _StatefulRow({required this.id});

  @override
  State<_StatefulRow> createState() => _StatefulRowState();
}

class _StatefulRowState extends State<_StatefulRow> {
  late final int token = _StatefulRow.nextToken++;

  @override
  Widget build(BuildContext context) => Text('${widget.id}:$token');
}

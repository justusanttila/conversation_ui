import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';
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

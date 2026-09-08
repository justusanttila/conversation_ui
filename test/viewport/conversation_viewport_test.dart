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

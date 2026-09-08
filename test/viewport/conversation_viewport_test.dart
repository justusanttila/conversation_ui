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
}

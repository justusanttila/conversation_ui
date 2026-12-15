import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'chat specialization composes the viewport and composer defaults',
    (tester) async {
      var submitted = '';
      final text = TextEditingController(text: 'Hello');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatConversationView(
              controller: ConversationController(),
              items: [
                ConversationItem(
                  id: 'assistant-1',
                  role: ConversationRole.assistant,
                  blocks: const [TextBlock('Welcome')],
                ),
              ],
              composer: ChatComposerConfig(
                textController: text,
                focusNode: FocusNode(),
                onSubmit: (value) => submitted = value,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Welcome'), findsOneWidget);
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      expect(submitted, 'Hello');
    },
  );

  testWidgets(
    'ideation specialization preserves a custom card renderer and clear slot',
    (tester) async {
      var cleared = false;
      const cardType = 'idea-card';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdeationConversationView(
              controller: ConversationController(),
              items: [
                ConversationItem(
                  id: 'idea-1',
                  role: ConversationRole.assistant,
                  blocks: const [CustomBlock(type: cardType, data: 'A twist')],
                ),
              ],
              builders: ConversationBuilders(
                customBlockBuilders: {
                  cardType: (_, context) =>
                      Text((context.block as CustomBlock).data! as String),
                },
              ),
              composer: ChatComposerConfig(
                textController: TextEditingController(),
                focusNode: FocusNode(),
              ),
              clearAction: IconButton(
                tooltip: 'Clear ideas',
                onPressed: () => cleared = true,
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          ),
        ),
      );

      expect(find.text('A twist'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear ideas'));
      expect(cleared, isTrue);
    },
  );

  testWidgets('chat specialization passes the reserve anchor to the viewport', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatConversationView(
            controller: ConversationController(),
            items: [
              ConversationItem(
                id: 'user-1',
                role: ConversationRole.user,
                blocks: const [TextBlock('Tighten act two')],
              ),
            ],
            reserveTrailingViewport: true,
            reserveAnchorItemId: 'user-1',
            reserveAnchorAlignment: 0.08,
          ),
        ),
      ),
    );

    final viewport = tester.widget<ConversationViewport>(
      find.byType(ConversationViewport),
    );
    expect(viewport.reserveTrailingViewport, isTrue);
    expect(viewport.reserveAnchorItemId, 'user-1');
    expect(viewport.reserveAnchorAlignment, 0.08);
  });
}

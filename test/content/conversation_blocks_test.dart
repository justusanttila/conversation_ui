import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('custom block builder replaces only its own block renderer', (
    tester,
  ) async {
    const token = 'suggestion';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationViewport(
            controller: ConversationController(),
            builders: ConversationBuilders(
              customBlockBuilders: {
                token: (_, context) => Text('custom: ${context.blockIndex}'),
              },
            ),
            items: [
              ConversationItem(
                id: 1,
                role: ConversationRole.assistant,
                blocks: const [
                  TextBlock('plain'),
                  CustomBlock(type: token),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('plain'), findsOneWidget);
    expect(find.text('custom: 1'), findsOneWidget);
  });
}

import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('a tapped link in Markdown reaches onTapLink', (tester) async {
    final taps = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarkdownBlockView(
            source: 'See [the rooftop](app:s3b2).',
            selectable: false,
            onTapLink: (text, href, title) => taps.add(href),
          ),
        ),
      ),
    );
    await tester.tapOnText(find.textRange.ofSubstring('the rooftop'));
    expect(taps, ['app:s3b2']);
  });
}

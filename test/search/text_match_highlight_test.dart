import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  RenderTextMatches matchesIn(WidgetTester tester, Object id) =>
      tester.renderObject(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (w) => w is TextMatchHighlight && w.id == id,
              ),
              matching: find.byElementPredicate(
                (e) =>
                    e is RenderObjectElement &&
                    e.renderObject is RenderTextMatches,
              ),
            )
            .first,
      );

  /// Forty messages, some taller than the screen, in a searchable viewport.
  Future<TextSearchController> pumpChat(
    WidgetTester tester,
    List<String> messages,
  ) async {
    final conversation = ConversationController();
    final search = TextSearchController(
      onShowText: (id) => conversation.scrollToItem(id, animated: false),
    );
    addTearDown(search.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextSearchScope(
            controller: search,
            child: Stack(
              children: [
                ConversationViewport(
                  controller: conversation,
                  items: [
                    for (var i = 0; i < messages.length; i++)
                      ConversationItem(
                        id: i,
                        role: ConversationRole.assistant,
                        blocks: [CustomBlock(type: 'text')],
                      ),
                  ],
                  builders: ConversationBuilders(
                    itemBuilder: (_, item, index) => TextMatchHighlight(
                      id: item.id,
                      child: MarkdownBody(data: messages[index]),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: search,
                  builder: (_, _) => search.isOpen
                      ? TextSearchBar(controller: search)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    search.open([
      for (var i = 0; i < messages.length; i++)
        SearchableText(i, SearchPattern.plainMarkdown(messages[i])),
    ]);
    await tester.pumpAndSettle();
    return search;
  }

  testWidgets('boxes the words through Markdown', (tester) async {
    final search = await pumpChat(tester, ['An **old** lamp\n\n*lamp* oil']);
    await tester.enterText(find.byType(TextField), 'old lamp');
    await tester.pumpAndSettle();
    expect(matchesIn(tester, 0).matchBoxes, hasLength(1));
    await tester.enterText(find.byType(TextField), 'lamp');
    await tester.pumpAndSettle();
    expect(matchesIn(tester, 0).matchBoxes, hasLength(2));
    expect(find.text('1/2'), findsOneWidget);
    search.close();
    await tester.pumpAndSettle();
    expect(matchesIn(tester, 0).matchBoxes, isEmpty);
  });

  testWidgets('brings a match deep in a far, tall message into view', (
    tester,
  ) async {
    final filler = List.filled(60, 'Some words of the story.').join('\n\n');
    final search = await pumpChat(tester, [
      for (var i = 0; i < 40; i++)
        i == 25 ? '$filler\n\nThe hidden lantern\n\n$filler' : filler,
    ]);
    await tester.enterText(find.byType(TextField), 'lantern');
    await tester.pumpAndSettle();
    expect(search.matches, hasLength(1));
    final box = matchesIn(tester, 25);
    final match = box.localToGlobal(box.matchBoxes.single.first.topLeft);
    expect(match.dy, inInclusiveRange(60, 400));
  });

  testWidgets('Enter, Shift+Enter and Esc work the bar', (tester) async {
    final search = await pumpChat(tester, ['lamp', 'lamp', 'lamp']);
    await tester.enterText(find.byType(TextField), 'lamp');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(search.currentIndex, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(search.currentIndex, 0);
    await tester.enterText(find.byType(TextField), 'nowhere');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(search.isOpen, isFalse);
  });
}

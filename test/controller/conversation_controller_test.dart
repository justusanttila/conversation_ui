import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detached controller safely rejects all scroll intents', () async {
    final controller = ConversationController();

    expect(await controller.scrollToBottom(), isFalse);
    expect(await controller.scrollToItem('missing'), isFalse);
    expect(await controller.ensureStreamingItemVisible(), isFalse);
    expect(controller.isNearBottom(), isFalse);
  });

  test('the same scroll intent can be issued repeatedly', () async {
    final controller = ConversationController();
    var calls = 0;
    controller.attach(
      scrollToBottom: (_) async => ++calls > 0,
      scrollToItem: (_, _, _) async => true,
      cancelScroll: () {},
    );

    expect(await controller.scrollToBottom(), isTrue);
    expect(await controller.scrollToBottom(), isTrue);
    expect(calls, 2);
  });
}

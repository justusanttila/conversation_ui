import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detached controller safely rejects all scroll intents', () async {
    final controller = ConversationController();

    expect(await controller.scrollToBottom(), isFalse);
    expect(await controller.scrollToTop(), isFalse);
    expect(await controller.scrollToItem('missing'), isFalse);
    expect(await controller.ensureStreamingItemVisible(), isFalse);
    expect(controller.isNearBottom(), isFalse);
  });

  test('the same scroll intent can be issued repeatedly', () async {
    final controller = ConversationController();
    var calls = 0;
    controller.attach(
      scrollToBottom: (_) async => ++calls > 0,
      scrollToTop: (_) async => true,
      scrollToItem: (_, _, _) async => true,
      cancelScroll: () {},
      isNearBottom: (threshold) => threshold == 12,
    );

    expect(await controller.scrollToBottom(), isTrue);
    expect(await controller.scrollToBottom(), isTrue);
    expect(await controller.scrollToTop(), isTrue);
    expect(calls, 2);
    expect(controller.isNearBottom(threshold: 12), isTrue);
    expect(controller.isNearBottom(threshold: 13), isFalse);
  });

  test('a retired viewport cannot detach a newer attachment', () async {
    final controller = ConversationController();
    final retiredViewport = Object();
    final activeViewport = Object();
    controller.attach(
      scrollToBottom: (_) async => false,
      scrollToTop: (_) async => false,
      scrollToItem: (_, _, _) async => false,
      cancelScroll: () {},
      owner: retiredViewport,
    );
    controller.attach(
      scrollToBottom: (_) async => true,
      scrollToTop: (_) async => true,
      scrollToItem: (_, _, _) async => true,
      cancelScroll: () {},
      owner: activeViewport,
    );

    controller.detach(owner: retiredViewport);

    expect(controller.isAttached, isTrue);
    expect(await controller.scrollToBottom(), isTrue);
  });
}

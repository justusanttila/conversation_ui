import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'copies blocks defensively and retains a stable ID across replacement',
    () {
      final source = <ConversationBlock>[const TextBlock('one')];
      final item = ConversationItem(
        id: 'message-1',
        role: ConversationRole.user,
        blocks: source,
      );
      source.add(const TextBlock('two'));

      final replacement = item.copyWith(blocks: const [TextBlock('updated')]);

      expect(item.blocks, hasLength(1));
      expect(replacement.id, 'message-1');
      expect(replacement.blocks.single, isA<TextBlock>());
    },
  );

  test('status progress must be normalized', () {
    expect(
      () => StatusBlock(label: 'Working', progress: 1.1),
      throwsAssertionError,
    );
  });
}

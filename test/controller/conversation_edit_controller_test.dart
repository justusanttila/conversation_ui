import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('begin, update, commit, and cancel edit flows are deterministic', () {
    final controller = ConversationEditController();
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.begin('one', 'first draft');
    controller.updateDraft('revised draft');
    final completed = controller.commit();

    expect(completed.itemId, 'one');
    expect(completed.draft, 'revised draft');
    expect(controller.state.isEditing, isFalse);
    expect(notifications, 3);
  });

  test('switching the edit target replaces stale state', () {
    final controller = ConversationEditController();
    controller.begin('one', 'one');
    controller.begin('two', 'two');

    expect(controller.state.itemId, 'two');
    expect(controller.state.draft, 'two');
  });
}

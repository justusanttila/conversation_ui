import '../model/conversation_item.dart';

enum ConversationActionKind {
  copy,
  edit,
  retry,
  regenerate,
  cancel,
  accept,
  reject,
  custom,
}

class ConversationActionIntent {
  final ConversationActionKind kind;
  final ConversationItemId itemId;
  final int? blockIndex;
  final Object? actionKey;

  const ConversationActionIntent({
    required this.kind,
    required this.itemId,
    this.blockIndex,
    this.actionKey,
  });
}

typedef ConversationActionCallback = void Function(ConversationActionIntent);

class ConversationActionPolicy {
  final Set<ConversationActionKind> Function(ConversationItem item) visible;
  final bool Function(ConversationItem item, ConversationActionKind kind)
  enabled;
  final ConversationActionCallback? onIntent;

  const ConversationActionPolicy({
    this.visible = _noActions,
    this.enabled = _enabled,
    this.onIntent,
  });

  static Set<ConversationActionKind> _noActions(ConversationItem _) =>
      const <ConversationActionKind>{};
  static bool _enabled(ConversationItem _, ConversationActionKind _) => true;
}

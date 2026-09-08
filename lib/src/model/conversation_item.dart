import 'conversation_block.dart';

typedef ConversationItemId = Object;

enum ConversationRole { user, assistant, system, custom }

/// Immutable presentation data with an ID that is stable across rebuilds.
class ConversationItem {
  final ConversationItemId id;
  final ConversationRole role;
  final List<ConversationBlock> blocks;
  final bool isStreaming;
  final Object? metadata;

  ConversationItem({
    required this.id,
    required this.role,
    required List<ConversationBlock> blocks,
    this.isStreaming = false,
    this.metadata,
  }) : blocks = List<ConversationBlock>.unmodifiable(blocks);

  ConversationItem copyWith({
    ConversationItemId? id,
    ConversationRole? role,
    List<ConversationBlock>? blocks,
    bool? isStreaming,
    Object? metadata = _notProvided,
  }) {
    return ConversationItem(
      id: id ?? this.id,
      role: role ?? this.role,
      blocks: blocks ?? this.blocks,
      isStreaming: isStreaming ?? this.isStreaming,
      metadata: identical(metadata, _notProvided) ? this.metadata : metadata,
    );
  }
}

const Object _notProvided = Object();

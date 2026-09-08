/// Generic content that can be displayed inside a [ConversationItem].
sealed class ConversationBlock {
  const ConversationBlock();
}

class TextBlock extends ConversationBlock {
  final String text;

  const TextBlock(this.text);
}

class MarkdownBlock extends ConversationBlock {
  final String source;

  const MarkdownBlock(this.source);
}

enum ActivityPhase { queued, running, succeeded, failed, cancelled }

class StatusBlock extends ConversationBlock {
  final String label;
  final ActivityPhase phase;
  final double? progress;

  const StatusBlock({
    required this.label,
    this.phase = ActivityPhase.running,
    this.progress,
  }) : assert(progress == null || (progress >= 0 && progress <= 1));
}

/// An opaque payload whose presentation is supplied by the consumer.
class CardBlock<T> extends ConversationBlock {
  final T data;
  final Object? key;

  const CardBlock(this.data, {this.key});
}

/// A tokenized escape hatch for a consumer-specific block.
class CustomBlock extends ConversationBlock {
  final Object type;
  final Object? data;

  const CustomBlock({required this.type, this.data});
}

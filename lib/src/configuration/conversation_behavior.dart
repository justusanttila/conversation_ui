enum InitialConversationPosition { none, top, bottom }

/// Product-neutral scroll and motion defaults for a conversation surface.
class ConversationBehavior {
  final InitialConversationPosition initialPosition;
  final bool followStreamingWhenNearBottom;
  final bool keepBottomOnKeyboardOpen;
  final double nearBottomThreshold;
  final Duration scrollDuration;
  final bool reducedMotion;

  const ConversationBehavior({
    this.initialPosition = InitialConversationPosition.bottom,
    this.followStreamingWhenNearBottom = true,
    this.keepBottomOnKeyboardOpen = true,
    this.nearBottomThreshold = 80,
    this.scrollDuration = const Duration(milliseconds: 250),
    this.reducedMotion = false,
  }) : assert(nearBottomThreshold >= 0);

  const ConversationBehavior.chat() : this();
  const ConversationBehavior.ideation() : this();
  const ConversationBehavior.assistant() : this();
  const ConversationBehavior.readOnly() : this();
}

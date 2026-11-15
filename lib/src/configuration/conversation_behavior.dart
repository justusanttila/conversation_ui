enum InitialConversationPosition { none, top, bottom }

/// Product-neutral scroll and motion defaults for a conversation surface.
class ConversationBehavior {
  final InitialConversationPosition initialPosition;

  /// Keeps the newest content in view while a streaming item grows, as long
  /// as the reader is within [nearBottomThreshold] of the end.
  final bool followStreamingWhenNearBottom;

  /// Keeps the newest content in view when items are added at the end (a
  /// message, a tool row, a card) while the reader is within
  /// [nearBottomThreshold] of the end and has not scrolled up. Useful when
  /// replies arrive as several items rather than one streaming item.
  final bool followAppendedItemsWhenNearBottom;

  /// Keeps the end in view when the viewport shrinks or the keyboard opens
  /// while the reader is near the end.
  final bool keepBottomOnKeyboardOpen;

  /// Keeps the end in view when `bottomInset` changes (for example a composer
  /// that grows) while the reader is near the end.
  final bool followBottomOnInsetChange;

  /// Releases the reserved trailing space (see
  /// `ConversationViewport.reserveTrailingViewport`) as soon as the streaming
  /// item ends, instead of leaving blank space under a short reply.
  final bool releaseReserveWhenStreamEnds;

  final double nearBottomThreshold;
  final Duration scrollDuration;
  final bool reducedMotion;

  const ConversationBehavior({
    this.initialPosition = InitialConversationPosition.bottom,
    this.followStreamingWhenNearBottom = true,
    this.followAppendedItemsWhenNearBottom = false,
    this.keepBottomOnKeyboardOpen = true,
    this.followBottomOnInsetChange = true,
    this.releaseReserveWhenStreamEnds = true,
    this.nearBottomThreshold = 80,
    this.scrollDuration = const Duration(milliseconds: 250),
    this.reducedMotion = false,
  }) : assert(nearBottomThreshold >= 0);

  /// Never moves the scroll position on its own near the end; only explicit
  /// controller calls and the reader scroll.
  const ConversationBehavior.manualScroll({
    InitialConversationPosition initialPosition =
        InitialConversationPosition.none,
    double nearBottomThreshold = 80,
    Duration scrollDuration = const Duration(milliseconds: 250),
    bool reducedMotion = false,
  }) : this(
         initialPosition: initialPosition,
         followStreamingWhenNearBottom: false,
         keepBottomOnKeyboardOpen: false,
         followBottomOnInsetChange: false,
         nearBottomThreshold: nearBottomThreshold,
         scrollDuration: scrollDuration,
         reducedMotion: reducedMotion,
       );

  const ConversationBehavior.chat() : this();
  const ConversationBehavior.ideation() : this();
  const ConversationBehavior.assistant() : this();
  const ConversationBehavior.readOnly() : this();
}

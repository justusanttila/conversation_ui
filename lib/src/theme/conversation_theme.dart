import 'package:material_ui/material_ui.dart';

class ConversationThemeData {
  final EdgeInsetsGeometry viewportPadding;
  final EdgeInsetsGeometry itemPadding;
  final EdgeInsetsGeometry bubblePadding;
  final double maxBubbleWidth;
  final double blockSpacing;
  final Decoration? userBubbleDecoration;
  final Decoration? assistantBubbleDecoration;
  final TextStyle? userTextStyle;
  final TextStyle? assistantTextStyle;

  /// Duration used when a streamed conversation row first becomes visible.
  final Duration streamingFadeDuration;

  /// Duration used while several streamed rows are waiting to be presented.
  final Duration bufferedStreamingFadeDuration;

  /// Number of newly inserted rows that switches to the buffered duration.
  final int bufferedStreamingItemThreshold;

  const ConversationThemeData({
    this.viewportPadding = const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 12,
    ),
    this.itemPadding = const EdgeInsets.only(bottom: 12),
    this.bubblePadding = const EdgeInsets.all(12),
    this.maxBubbleWidth = 560,
    this.blockSpacing = 8,
    this.userBubbleDecoration,
    this.assistantBubbleDecoration,
    this.userTextStyle,
    this.assistantTextStyle,
    this.streamingFadeDuration = const Duration(milliseconds: 220),
    this.bufferedStreamingFadeDuration = const Duration(milliseconds: 70),
    this.bufferedStreamingItemThreshold = 3,
  }) : assert(bufferedStreamingItemThreshold > 0);

  ConversationThemeData copyWith({
    EdgeInsetsGeometry? viewportPadding,
    EdgeInsetsGeometry? itemPadding,
    EdgeInsetsGeometry? bubblePadding,
    double? maxBubbleWidth,
    double? blockSpacing,
    Decoration? userBubbleDecoration,
    Decoration? assistantBubbleDecoration,
    TextStyle? userTextStyle,
    TextStyle? assistantTextStyle,
    Duration? streamingFadeDuration,
    Duration? bufferedStreamingFadeDuration,
    int? bufferedStreamingItemThreshold,
  }) {
    return ConversationThemeData(
      viewportPadding: viewportPadding ?? this.viewportPadding,
      itemPadding: itemPadding ?? this.itemPadding,
      bubblePadding: bubblePadding ?? this.bubblePadding,
      maxBubbleWidth: maxBubbleWidth ?? this.maxBubbleWidth,
      blockSpacing: blockSpacing ?? this.blockSpacing,
      userBubbleDecoration: userBubbleDecoration ?? this.userBubbleDecoration,
      assistantBubbleDecoration:
          assistantBubbleDecoration ?? this.assistantBubbleDecoration,
      userTextStyle: userTextStyle ?? this.userTextStyle,
      assistantTextStyle: assistantTextStyle ?? this.assistantTextStyle,
      streamingFadeDuration:
          streamingFadeDuration ?? this.streamingFadeDuration,
      bufferedStreamingFadeDuration:
          bufferedStreamingFadeDuration ?? this.bufferedStreamingFadeDuration,
      bufferedStreamingItemThreshold:
          bufferedStreamingItemThreshold ?? this.bufferedStreamingItemThreshold,
    );
  }
}

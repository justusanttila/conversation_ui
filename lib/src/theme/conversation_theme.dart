import 'package:flutter/material.dart';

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
  });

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
    );
  }
}

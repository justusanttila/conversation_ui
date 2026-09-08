import 'package:flutter/widgets.dart';

import '../model/conversation_block.dart';
import '../model/conversation_item.dart';

class ConversationBlockContext {
  final ConversationItem item;
  final ConversationBlock block;
  final int blockIndex;

  const ConversationBlockContext({
    required this.item,
    required this.block,
    required this.blockIndex,
  });
}

typedef ConversationBlockBuilder =
    Widget Function(BuildContext context, ConversationBlockContext block);
typedef ConversationItemBuilder =
    Widget Function(BuildContext context, ConversationItem item, int index);

/// Fine-grained rendering overrides. Supplying one builder leaves the rest of
/// the conversation mechanics and default renderers intact.
class ConversationBuilders {
  final ConversationItemBuilder? itemBuilder;
  final Map<Type, ConversationBlockBuilder> blockBuilders;
  final Map<Object, ConversationBlockBuilder> customBlockBuilders;
  final WidgetBuilder? emptyBuilder;
  final WidgetBuilder? loadingBuilder;

  const ConversationBuilders({
    this.itemBuilder,
    this.blockBuilders = const <Type, ConversationBlockBuilder>{},
    this.customBlockBuilders = const <Object, ConversationBlockBuilder>{},
    this.emptyBuilder,
    this.loadingBuilder,
  });
}

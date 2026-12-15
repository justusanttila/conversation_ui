import 'package:material_ui/material_ui.dart';

import '../configuration/conversation_action_policy.dart';
import '../configuration/conversation_behavior.dart';
import '../configuration/conversation_builders.dart';
import '../controller/conversation_controller.dart';
import '../model/conversation_item.dart';
import '../theme/conversation_theme.dart';
import 'chat_conversation_view.dart';

/// Chat composition with an ideation behavior preset and card-builder slots.
class IdeationConversationView extends StatelessWidget {
  final List<ConversationItem> items;
  final ConversationController controller;
  final ChatComposerConfig? composer;
  final ConversationItemId? streamingItemId;
  final bool isLoading;
  final ConversationBuilders builders;
  final ConversationActionPolicy? actions;
  final ConversationThemeData theme;
  final Widget? clearAction;
  final ValueChanged<bool>? onNearBottomChanged;

  const IdeationConversationView({
    super.key,
    required this.items,
    required this.controller,
    this.composer,
    this.streamingItemId,
    this.isLoading = false,
    this.builders = const ConversationBuilders(),
    this.actions,
    this.theme = const ConversationThemeData(),
    this.clearAction,
    this.onNearBottomChanged,
  });

  @override
  Widget build(BuildContext context) {
    final configuredComposer = composer;
    return ChatConversationView(
      items: items,
      controller: controller,
      streamingItemId: streamingItemId,
      isLoading: isLoading,
      behavior: const ConversationBehavior.ideation(),
      builders: builders,
      actions: actions,
      theme: theme,
      onNearBottomChanged: onNearBottomChanged,
      composer: configuredComposer == null
          ? null
          : ChatComposerConfig(
              textController: configuredComposer.textController,
              focusNode: configuredComposer.focusNode,
              mode: configuredComposer.mode,
              hintText: configuredComposer.hintText,
              status: configuredComposer.status,
              onSubmit: configuredComposer.onSubmit,
              onCancel: configuredComposer.onCancel,
              leading: configuredComposer.leading,
              trailing: configuredComposer.trailing ?? clearAction,
              above: configuredComposer.above,
              submitInsideField: configuredComposer.submitInsideField,
              submitOnEnter: configuredComposer.submitOnEnter,
              actionBuilder: configuredComposer.actionBuilder,
              decoration: configuredComposer.decoration,
            ),
    );
  }
}

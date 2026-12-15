import 'package:material_ui/material_ui.dart';

import '../composer/conversation_composer.dart';
import '../configuration/conversation_action_policy.dart';
import '../configuration/conversation_behavior.dart';
import '../configuration/conversation_builders.dart';
import '../controller/conversation_controller.dart';
import '../model/conversation_item.dart';
import '../theme/conversation_theme.dart';
import '../viewport/conversation_viewport.dart';

class ChatComposerConfig {
  final TextEditingController textController;
  final FocusNode focusNode;
  final ComposerMode mode;
  final String hintText;
  final String? status;
  final ValueChanged<String>? onSubmit;
  final VoidCallback? onCancel;
  final Widget? leading;
  final Widget? trailing;
  final Widget? above;
  final bool submitInsideField;

  /// See [ConversationComposer.submitOnEnter].
  final bool submitOnEnter;

  /// See [ConversationComposer.actionBuilder].
  final ComposerActionBuilder? actionBuilder;

  /// See [ConversationComposer.decoration].
  final InputDecoration? decoration;

  const ChatComposerConfig({
    required this.textController,
    required this.focusNode,
    this.mode = ComposerMode.compose,
    this.hintText = 'Write a message…',
    this.status,
    this.onSubmit,
    this.onCancel,
    this.leading,
    this.trailing,
    this.above,
    this.submitInsideField = false,
    this.submitOnEnter = false,
    this.actionBuilder,
    this.decoration,
  });
}

/// The default complete chat surface. Consumers only adapt their data and
/// callbacks; scrolling and composition remain shared mechanics.
class ChatConversationView extends StatelessWidget {
  final List<ConversationItem> items;
  final ConversationController controller;
  final ChatComposerConfig? composer;
  final ConversationItemId? streamingItemId;
  final bool isLoading;
  final ConversationBehavior behavior;
  final ConversationBuilders builders;
  final ConversationActionPolicy? actions;
  final ConversationThemeData theme;
  final ValueChanged<bool>? onNearBottomChanged;

  /// See [ConversationViewport.reserveTrailingViewport].
  final bool reserveTrailingViewport;

  /// See [ConversationViewport.reserveAnchorItemId].
  final ConversationItemId? reserveAnchorItemId;

  /// See [ConversationViewport.reserveAnchorAlignment].
  final double reserveAnchorAlignment;

  const ChatConversationView({
    super.key,
    required this.items,
    required this.controller,
    this.composer,
    this.streamingItemId,
    this.isLoading = false,
    this.behavior = const ConversationBehavior.chat(),
    this.builders = const ConversationBuilders(),
    this.actions,
    this.theme = const ConversationThemeData(),
    this.onNearBottomChanged,
    this.reserveTrailingViewport = false,
    this.reserveAnchorItemId,
    this.reserveAnchorAlignment = 0,
  });

  @override
  Widget build(BuildContext context) {
    final composer = this.composer;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            Expanded(
              child: ConversationViewport(
                items: items,
                controller: controller,
                streamingItemId: streamingItemId,
                isLoading: isLoading,
                behavior: behavior,
                builders: builders,
                actions: actions,
                theme: theme,
                onNearBottomChanged: onNearBottomChanged,
                reserveTrailingViewport: reserveTrailingViewport,
                reserveAnchorItemId: reserveAnchorItemId,
                reserveAnchorAlignment: reserveAnchorAlignment,
              ),
            ),
            if (composer != null)
              ConversationComposer(
                controller: composer.textController,
                focusNode: composer.focusNode,
                mode: composer.mode,
                hintText: composer.hintText,
                status: composer.status,
                onSubmit: composer.onSubmit,
                onCancel: composer.onCancel,
                leading: composer.leading,
                trailing: composer.trailing,
                above: composer.above,
                submitInsideField: composer.submitInsideField,
                submitOnEnter: composer.submitOnEnter,
                actionBuilder: composer.actionBuilder,
                decoration: composer.decoration,
              ),
          ],
        );
      },
    );
  }
}

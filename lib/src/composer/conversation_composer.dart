import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum ComposerMode { compose, edit, busy, blocked, disabled }

class ConversationComposer extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ComposerMode mode;
  final String hintText;
  final String? status;
  final ValueChanged<String>? onSubmit;
  final VoidCallback? onCancel;
  final Widget? leading;
  final Widget? trailing;
  final Widget? above;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onHeightChanged;
  final bool submitOnShiftEnter;

  const ConversationComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    this.mode = ComposerMode.compose,
    this.hintText = 'Write a message…',
    this.status,
    this.onSubmit,
    this.onCancel,
    this.leading,
    this.trailing,
    this.above,
    this.onChanged,
    this.onHeightChanged,
    this.submitOnShiftEnter = true,
  });

  @override
  State<ConversationComposer> createState() => _ConversationComposerState();
}

class _ConversationComposerState extends State<ConversationComposer> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant ConversationComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onTextChanged);
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    widget.onChanged?.call(widget.controller.text);
    widget.onHeightChanged?.call();
    if (mounted) setState(() {});
  }

  bool get _canSubmit =>
      widget.controller.text.trim().isNotEmpty &&
      widget.onSubmit != null &&
      (widget.mode == ComposerMode.compose || widget.mode == ComposerMode.edit);

  void _submit() {
    if (!_canSubmit) return;
    widget.onSubmit!(widget.controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = widget.mode == ComposerMode.busy;
    final enabled = widget.mode != ComposerMode.disabled && !isBusy;
    final effectiveHint = isBusy && widget.status != null
        ? widget.status!
        : widget.hintText;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.above != null) widget.above!,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.enter &&
                        widget.submitOnShiftEnter &&
                        HardwareKeyboard.instance.isShiftPressed &&
                        _canSubmit) {
                      _submit();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    key: const Key('conversation-composer-field'),
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    enabled: enabled,
                    readOnly: isBusy,
                    minLines: 1,
                    // Keep the composer compact while allowing longer
                    // prompts to remain editable in the field's own scroll
                    // viewport after ten visible rows.
                    maxLines: 10,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: effectiveHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isBusy)
                IconButton(
                  key: const Key('conversation-composer-cancel'),
                  tooltip: 'Stop generation',
                  onPressed: widget.onCancel,
                  icon: const Icon(Icons.stop),
                )
              else
                IconButton(
                  key: const Key('conversation-composer-submit'),
                  tooltip: widget.mode == ComposerMode.edit
                      ? 'Save edit'
                      : 'Send message',
                  onPressed: _canSubmit ? _submit : null,
                  icon: Icon(
                    widget.mode == ComposerMode.edit ? Icons.check : Icons.send,
                  ),
                ),
              if (widget.trailing != null) ...[
                const SizedBox(width: 4),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

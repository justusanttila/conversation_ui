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

  /// Enter on a hardware keyboard sends, and Shift+Enter starts a new line,
  /// as most chat apps do. Without it Enter starts a new line (and, with
  /// [submitOnShiftEnter], Shift+Enter sends). A soft keyboard's Enter always
  /// starts a new line; its send is the button.
  final bool submitOnEnter;
  final bool submitInsideField;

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
    this.submitOnEnter = false,
    this.submitInsideField = false,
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

  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyUpEvent ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    // Enter while an input method is composing a word confirms the word.
    if (widget.controller.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (widget.submitOnEnter) {
      if (shift) return KeyEventResult.ignored;
      // A held Enter, or one with nothing to send, adds no stray lines.
      if (event is KeyDownEvent) _submit();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        shift &&
        widget.submitOnShiftEnter &&
        _canSubmit) {
      _submit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _actionButton(bool isBusy) {
    if (isBusy) {
      return IconButton(
        key: const Key('conversation-composer-cancel'),
        tooltip: 'Stop generation',
        onPressed: widget.onCancel,
        icon: const Icon(Icons.stop),
      );
    }
    final canSubmit = _canSubmit;
    return IconButton(
      key: const Key('conversation-composer-submit'),
      tooltip: widget.mode == ComposerMode.edit ? 'Save edit' : 'Send message',
      onPressed: canSubmit ? _submit : null,
      style: IconButton.styleFrom(
        disabledForegroundColor: Theme.of(
          context,
        ).colorScheme.onSurface.withValues(alpha: 0.38),
      ),
      icon: Icon(widget.mode == ComposerMode.edit ? Icons.check : Icons.send),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = widget.mode == ComposerMode.busy;
    // Keep the field enabled while busy so an embedded cancel button remains
    // interactive. `readOnly` prevents edits during generation.
    final enabled = widget.mode != ComposerMode.disabled;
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
                  onKeyEvent: (_, event) => _onKey(event),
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
                      suffixIcon: widget.submitInsideField
                          ? _actionButton(isBusy)
                          : null,
                    ),
                  ),
                ),
              ),
              if (!widget.submitInsideField) ...[
                const SizedBox(width: 8),
                _actionButton(isBusy),
              ],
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

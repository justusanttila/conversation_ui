import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum ComposerMode { compose, edit, busy, blocked, disabled }

/// What the composer's action button does at the moment.
enum ComposerActionKind { send, saveEdit, stop }

/// The composer's action button as an app draws it: what it does, the
/// tooltip that says so, and the callback, which is null while there is
/// nothing it can do (an empty message, or a blocked composer).
@immutable
class ComposerAction {
  final ComposerActionKind kind;
  final String tooltip;
  final VoidCallback? onPressed;

  /// The button sits inside the field, at its trailing end, rather than
  /// beside it, so it should be small enough to stay within the border.
  final bool insideField;

  const ComposerAction({
    required this.kind,
    required this.tooltip,
    required this.onPressed,
    required this.insideField,
  });
}

/// Draws the composer's action button in the app's own style.
typedef ComposerActionBuilder =
    Widget Function(BuildContext context, ComposerAction action);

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

  /// Draws the send, save and stop button in place of the default
  /// [IconButton], so it can match the app's other buttons. The composer
  /// still decides what the button does and when it can be pressed.
  final ComposerActionBuilder? actionBuilder;

  /// The field's look (border, fill, padding) in the app's own style. The
  /// composer still sets the hint and, with [submitInsideField], the button
  /// at the trailing end. Without it the field has a plain outline.
  final InputDecoration? decoration;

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
    this.actionBuilder,
    this.decoration,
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
    // On phones the soft keyboard goes away with the sent message. A focused
    // field would otherwise bring it back when the reply ends and the field
    // stops being read-only, covering the reply.
    if (_touchPlatform) widget.focusNode.unfocus();
    widget.onSubmit!(widget.controller.text.trim());
  }

  static bool get _touchPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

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

  /// Inside the field the button is small enough that its hover and press
  /// circle stays within the field's border instead of overlapping it.
  ButtonStyle? _insideStyle() {
    if (!widget.submitInsideField) return null;
    return const ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(32, 32)),
      fixedSize: WidgetStatePropertyAll(Size(32, 32)),
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  ComposerAction _action(bool isBusy) {
    if (isBusy) {
      return ComposerAction(
        kind: ComposerActionKind.stop,
        tooltip: 'Stop generation',
        onPressed: widget.onCancel,
        insideField: widget.submitInsideField,
      );
    }
    final edit = widget.mode == ComposerMode.edit;
    return ComposerAction(
      kind: edit ? ComposerActionKind.saveEdit : ComposerActionKind.send,
      tooltip: edit ? 'Save edit' : 'Send message',
      onPressed: _canSubmit ? _submit : null,
      insideField: widget.submitInsideField,
    );
  }

  Widget _defaultButton(ComposerAction action) => IconButton(
    tooltip: action.tooltip,
    onPressed: action.onPressed,
    style: _insideStyle(),
    icon: Icon(switch (action.kind) {
      ComposerActionKind.send => Icons.send,
      ComposerActionKind.saveEdit => Icons.check,
      ComposerActionKind.stop => Icons.stop,
    }),
  );

  Widget _actionButton(bool isBusy) {
    final action = _action(isBusy);
    // The keys stay on the button whoever draws it, so tests and apps can
    // find it the same way.
    return KeyedSubtree(
      key: Key(
        isBusy
            ? 'conversation-composer-cancel'
            : 'conversation-composer-submit',
      ),
      child:
          widget.actionBuilder?.call(context, action) ?? _defaultButton(action),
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
                    decoration:
                        (widget.decoration ??
                                const InputDecoration(
                                  border: OutlineInputBorder(),
                                ))
                            .copyWith(
                              hintText: effectiveHint,
                              suffixIcon: widget.submitInsideField
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: _actionButton(isBusy),
                                    )
                                  : null,
                              suffixIconConstraints: widget.submitInsideField
                                  ? const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    )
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

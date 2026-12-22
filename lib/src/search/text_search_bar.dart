import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'text_search.dart';

/// The search field with its count of matches and the arrows between them,
/// shown over the text while [controller] is open.
///
/// Enter goes to the next match and Shift+Enter to the one before; Esc
/// closes the search. It opens with the cursor in the field and the last
/// words selected, to search for again or type over.
class TextSearchBar extends StatefulWidget {
  const TextSearchBar({
    super.key,
    required this.controller,
    this.focusNode,
    this.hintText = 'Find',
  });

  final TextSearchController controller;

  /// The field's focus, for an app that moves to it on Ctrl+F.
  final FocusNode? focusNode;

  final String hintText;

  @override
  State<TextSearchBar> createState() => _TextSearchBarState();
}

class _TextSearchBarState extends State<TextSearchBar> {
  late final TextEditingController _text;
  FocusNode? _ownFocus;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    final query = widget.controller.query;
    _text = TextEditingController(text: query)
      ..selection = TextSelection(baseOffset: 0, extentOffset: query.length);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _text.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _submit() {
    if (HardwareKeyboard.instance.isShiftPressed) {
      widget.controller.previous();
    } else {
      widget.controller.next();
    }
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.controller.close,
        // The field's own submit action doesn't come with Shift held.
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): _submit,
      },
      child: Material(
        elevation: 4,
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final count = widget.controller.matches.length;
            final status = widget.controller.pattern == null
                ? ''
                : count == 0
                ? 'No matches'
                : '${widget.controller.currentIndex + 1}/$count';
            return Row(
              children: [
                const SizedBox(width: 12),
                Icon(
                  Icons.search,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    onChanged: widget.controller.search,
                    onSubmitted: (_) => _submit(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  status,
                  maxLines: 1,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_up),
                  tooltip: 'Previous match',
                  onPressed: count == 0 ? null : widget.controller.previous,
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down),
                  tooltip: 'Next match',
                  onPressed: count == 0 ? null : widget.controller.next,
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close search',
                  onPressed: widget.controller.close,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

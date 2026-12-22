import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'text_search.dart';

/// Gives the `TextMatchHighlight`s below it the search they show.
class TextSearchScope extends InheritedNotifier<TextSearchController> {
  const TextSearchScope({
    super.key,
    required TextSearchController controller,
    required super.child,
  }) : super(notifier: controller);

  static TextSearchController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TextSearchScope>()?.notifier;
}

/// Marks what a search found in the text [child] draws, behind the letters.
///
/// It looks at the text once it is laid out, so it works with whatever draws
/// it: Markdown, styled spans or plain text. Without a [TextSearchScope]
/// above it, it only draws the child.
class TextMatchHighlight extends StatefulWidget {
  const TextMatchHighlight({super.key, required this.id, required this.child});

  /// The [SearchableText.id] of the text the child draws.
  final Object id;

  final Widget child;

  @override
  State<TextMatchHighlight> createState() => _TextMatchHighlightState();
}

class _TextMatchHighlightState extends State<TextMatchHighlight>
    implements SearchTarget {
  final _box = GlobalKey();
  TextSearchController? _controller;

  /// Where down the screen a match is put: below the search bar, with more
  /// of the text after it than before.
  static const _alignment = 0.3;

  /// A match between these shares of the screen's height is left where it
  /// is.
  static const _clearTop = 0.15;
  static const _clearBottom = 0.65;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = TextSearchScope.maybeOf(context);
    if (identical(controller, _controller)) return;
    _controller?.detach(widget.id, this);
    _controller = controller?..attach(widget.id, this);
  }

  @override
  void didUpdateWidget(TextMatchHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id == widget.id) return;
    _controller
      ?..detach(oldWidget.id, this)
      ..attach(widget.id, this);
  }

  @override
  void dispose() {
    _controller?.detach(widget.id, this);
    super.dispose();
  }

  RenderTextMatches? get _render {
    final render = _box.currentContext?.findRenderObject();
    return render is RenderTextMatches && render.attached && render.hasSize
        ? render
        : null;
  }

  @override
  bool get isOnScreen {
    final render = _render;
    final position = Scrollable.maybeOf(context)?.position;
    if (render == null || position == null || !position.hasPixels) return false;
    final viewport = RenderAbstractViewport.maybeOf(render);
    if (viewport == null) return false;
    final top = viewport.getOffsetToReveal(render, 0).offset;
    return top + render.size.height > position.pixels &&
        top < position.pixels + position.viewportDimension;
  }

  @override
  void reveal(int ordinal, {required bool animated}) {
    final render = _render;
    final position = Scrollable.maybeOf(context)?.position;
    if (render == null || position == null || !position.hasPixels) return;
    final viewport = RenderAbstractViewport.maybeOf(render);
    if (viewport == null) return;
    final rect = render.rectOf(ordinal) ?? Offset.zero & render.size;
    final top = viewport.getOffsetToReveal(render, 0, rect: rect).offset;
    final height = position.viewportDimension;
    final down = (top - position.pixels) / height;
    if (down >= _clearTop && down <= _clearBottom) return;
    final target = (top - height * _alignment).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (animated && !MediaQuery.disableAnimationsOf(context)) {
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    } else {
      position.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = TextSearchScope.maybeOf(context);
    final shown = controller != null && controller.hasMatchesIn(widget.id);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return _TextMatches(
      key: _box,
      pattern: shown ? controller.pattern : null,
      current: controller?.currentOrdinalIn(widget.id),
      color: dark ? const Color(0x59FFC107) : const Color(0xFFFFECB3),
      currentColor: dark ? const Color(0xB3E65100) : const Color(0xFFFFB74D),
      child: widget.child,
    );
  }
}

class _TextMatches extends SingleChildRenderObjectWidget {
  const _TextMatches({
    super.key,
    required this.pattern,
    required this.current,
    required this.color,
    required this.currentColor,
    required super.child,
  });

  final RegExp? pattern;
  final int? current;
  final Color color;
  final Color currentColor;

  @override
  RenderTextMatches createRenderObject(BuildContext context) =>
      RenderTextMatches(
        pattern: pattern,
        current: current,
        color: color,
        currentColor: currentColor,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderTextMatches renderObject,
  ) => renderObject.update(
    pattern: pattern,
    current: current,
    color: color,
    currentColor: currentColor,
  );
}

/// Paints a box behind each place [_pattern] matches in the paragraphs below
/// it.
class RenderTextMatches extends RenderProxyBox {
  RenderTextMatches({
    required RegExp? pattern,
    required int? current,
    required Color color,
    required Color currentColor,
  }) : _pattern = pattern,
       _current = current,
       _color = color,
       _currentColor = currentColor;

  RegExp? _pattern;
  int? _current;
  Color _color;
  Color _currentColor;

  void update({
    required RegExp? pattern,
    required int? current,
    required Color color,
    required Color currentColor,
  }) {
    // The child may draw other text at the same size, which wouldn't paint
    // this again by itself.
    if (pattern != null || _pattern != null) markNeedsPaint();
    _pattern = pattern;
    _current = current;
    _color = color;
    _currentColor = currentColor;
  }

  /// The boxes of each match, in this box's coordinates and reading order. A
  /// match that wraps has a box on each line.
  @visibleForTesting
  List<List<Rect>> get matchBoxes {
    final pattern = _pattern;
    if (pattern == null) return const [];
    final found = <List<Rect>>[];
    void visit(RenderObject node) {
      if (node is RenderParagraph) {
        final text = node.text.toPlainText(includeSemanticsLabels: false);
        for (final match in pattern.allMatches(text)) {
          final transform = node.getTransformTo(this);
          found.add([
            for (final box in node.getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
            ))
              MatrixUtils.transformRect(transform, box.toRect()),
          ]);
        }
      }
      node.visitChildren(visit);
    }

    visitChildren(visit);
    return found;
  }

  /// The match drawn as the current one. The count can come out lower on the
  /// screen than in the text when Markdown hides a match; the last one
  /// stands in then.
  int? _shownIndex(int ordinal, int count) =>
      count == 0 ? null : ordinal.clamp(0, count - 1);

  /// Where match [ordinal] starts, or null when none is drawn.
  Rect? rectOf(int ordinal) {
    final boxes = matchBoxes;
    final index = _shownIndex(ordinal, boxes.length);
    return index == null ? null : boxes[index].firstOrNull;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_pattern != null) {
      final boxes = matchBoxes;
      final current = _current;
      final currentIndex = current == null
          ? null
          : _shownIndex(current, boxes.length);
      for (var index = 0; index < boxes.length; index++) {
        final paint = Paint()
          ..color = index == currentIndex ? _currentColor : _color;
        for (final box in boxes[index]) {
          context.canvas.drawRRect(
            RRect.fromRectAndRadius(
              box.shift(offset).inflate(1),
              const Radius.circular(3),
            ),
            paint,
          );
        }
      }
    }
    super.paint(context, offset);
  }
}

import 'package:flutter/widgets.dart';

/// A scroll controller whose position can be told, for one layout, where
/// the list should end up once the new content is measured. The viewport
/// moves there before anything is painted, so a change at the end of the
/// transcript never shows a frame at the old offset.
class EndHoldingScrollController extends ScrollController {
  /// While this returns an offset, each layout settles the list there. It
  /// is asked after every sliver has been measured, so it can use their new
  /// extents. Null leaves the scroll position alone.
  double? Function(ScrollMetrics metrics)? heldOffset;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _EndHoldingScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _EndHoldingScrollPosition extends ScrollPositionWithSingleContext {
  final EndHoldingScrollController controller;

  _EndHoldingScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final accepted = super.applyContentDimensions(
      minScrollExtent,
      maxScrollExtent,
    );
    final held = controller.heldOffset?.call(this);
    if (held == null) return accepted;
    final target = held.clamp(minScrollExtent, maxScrollExtent);
    if ((target - pixels).abs() < 0.5) return accepted;
    // Corrected during layout, the viewport lays out again at the new
    // offset within the same frame.
    correctPixels(target);
    return false;
  }
}

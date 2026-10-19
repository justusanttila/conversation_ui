import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Empty scroll space after a transcript, sized during layout so that a pinned
/// item at [pinOffset] stays reachable at the top of the viewport.
///
/// Computing the size in layout, from the sliver constraints, makes it react
/// in the same frame to anything that moves the transcript end or the
/// viewport height (a growing reply, a composer resizing, the keyboard), where
/// a value measured after the frame would be one frame stale and let the
/// scroll position clamp.
class ReservedTrailingSliver extends LeafRenderObjectWidget {
  const ReservedTrailingSliver({
    super.key,
    required this.pinOffset,
    required this.factor,
    this.pinAlignment = 0,
    this.onExtentChanged,
  });

  /// Scroll offset of the item to pin at the viewport top. When null, a full
  /// viewport is reserved until it is known.
  final double? pinOffset;

  /// Where in the viewport the pinned item will sit, 0 (top) to 1 (bottom).
  /// The reserve never exceeds the space this position needs.
  final double pinAlignment;

  /// Scales the reserve; animating it from 1 to 0 releases the space.
  final double factor;

  /// Reports the extent laid out, for callers that need the transcript end.
  final ValueChanged<double>? onExtentChanged;

  @override
  RenderReservedTrailingSliver createRenderObject(BuildContext context) =>
      RenderReservedTrailingSliver(
        pinOffset: pinOffset,
        factor: factor,
        pinAlignment: pinAlignment,
        onExtentChanged: onExtentChanged,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderReservedTrailingSliver renderObject,
  ) {
    renderObject
      ..pinOffset = pinOffset
      ..factor = factor
      ..pinAlignment = pinAlignment
      ..onExtentChanged = onExtentChanged;
  }
}

class RenderReservedTrailingSliver extends RenderSliver {
  RenderReservedTrailingSliver({
    required double? pinOffset,
    required double factor,
    required double pinAlignment,
    this.onExtentChanged,
  }) : _pinOffset = pinOffset,
       _factor = factor,
       _pinAlignment = pinAlignment;

  ValueChanged<double>? onExtentChanged;

  double? _pinOffset;
  set pinOffset(double? value) {
    if (_pinOffset == value) return;
    _pinOffset = value;
    markNeedsLayout();
  }

  double _pinAlignment;
  set pinAlignment(double value) {
    if (_pinAlignment == value) return;
    _pinAlignment = value;
    markNeedsLayout();
  }

  double _factor;
  set factor(double value) {
    if (_factor == value) return;
    _factor = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final viewport = constraints.viewportMainAxisExtent;
    // Pinning at alignment a leaves a of the viewport above the item, so the
    // item needs only (1 - a) of a viewport below its own top.
    final below = viewport * (1 - _pinAlignment.clamp(0.0, 1.0));
    final pin = _pinOffset;
    final needed = pin == null
        ? below
        : (pin + below - constraints.precedingScrollExtent).clamp(0.0, below);
    final extent = needed * _factor.clamp(0.0, 1.0);
    final painted = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: painted,
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
    );
    onExtentChanged?.call(extent);
  }
}

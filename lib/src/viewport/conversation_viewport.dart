import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:super_sliver_list/super_sliver_list.dart';

import '../configuration/conversation_action_policy.dart';
import '../configuration/conversation_behavior.dart';
import '../configuration/conversation_builders.dart';
import '../content/conversation_card.dart';
import '../content/markdown_block_view.dart';
import '../content/status_block_view.dart';
import '../content/text_block_view.dart';
import '../controller/conversation_controller.dart';
import '../model/conversation_block.dart';
import '../model/conversation_item.dart';
import '../theme/conversation_theme.dart';
import 'end_holding_scroll_controller.dart';
import 'reserved_trailing_sliver.dart';

/// A virtualized, stable-ID conversation list with private scroll mechanics.
class ConversationViewport extends StatefulWidget {
  final List<ConversationItem> items;
  final ConversationController controller;

  /// The item being written, if one is. It need not be the last: while
  /// it is wholly above the screen, its growth leaves what is on screen
  /// where it is instead of pushing it down.
  final ConversationItemId? streamingItemId;
  final bool isLoading;
  final double bottomInset;
  final ConversationBehavior behavior;
  final ConversationBuilders builders;
  final ConversationThemeData theme;
  final ConversationActionPolicy? actions;
  final ValueChanged<bool>? onNearBottomChanged;

  /// An item whose position decides [onAnchorBelowViewportChanged], such as
  /// the newest submitted message.
  final ConversationItemId? anchorItemId;

  /// Reports whether [anchorItemId] lies entirely below the visible area,
  /// i.e. the reader has scrolled up past it. Without an anchor this reports
  /// the opposite of near-bottom.
  final ValueChanged<bool>? onAnchorBelowViewportChanged;

  /// Adds one viewport of scroll space after the transcript, so a newly
  /// submitted item can be scrolled to the top while its reply grows below
  /// it. While set, the viewport does not follow the bottom on its own; once
  /// the reply has outgrown that space, a reader who scrolls down to its end
  /// is followed as it grows, until they scroll back up. The transcript end,
  /// not the reserved space, counts as the bottom.
  final bool reserveTrailingViewport;

  /// The item that [reserveTrailingViewport] makes room to pin at the top.
  /// When set, the reserved space is only as large as that takes and is eaten
  /// away as content below the item grows, with no visible movement. Without
  /// it, a full viewport is reserved.
  final ConversationItemId? reserveAnchorItemId;

  /// Where [reserveAnchorItemId] will be pinned, from 0 (viewport top) to 1,
  /// matching the alignment passed to [ConversationController.scrollToItem].
  /// The reserve is capped at the space that position needs.
  final double reserveAnchorAlignment;

  ConversationViewport({
    super.key,
    required this.items,
    required this.controller,
    this.streamingItemId,
    this.isLoading = false,
    this.bottomInset = 0,
    this.behavior = const ConversationBehavior.chat(),
    this.builders = const ConversationBuilders(),
    this.theme = const ConversationThemeData(),
    this.actions,
    this.onNearBottomChanged,
    this.anchorItemId,
    this.onAnchorBelowViewportChanged,
    this.reserveTrailingViewport = false,
    this.reserveAnchorItemId,
    this.reserveAnchorAlignment = 0,
  }) : assert(bottomInset >= 0),
       assert(
         _hasUniqueIds(items),
         'ConversationViewport item IDs must be unique.',
       );

  static bool _hasUniqueIds(List<ConversationItem> items) {
    final ids = <ConversationItemId>{};
    return items.every((item) => ids.add(item.id));
  }

  @override
  State<ConversationViewport> createState() => _ConversationViewportState();
}

class _ConversationViewportState extends State<ConversationViewport> {
  final EndHoldingScrollController _scrollController =
      EndHoldingScrollController();
  final ListController _listController = ListController();
  final Object _controllerAttachment = Object();
  bool _nearBottom = false;
  bool _hasPublishedNearBottom = false;
  bool? _publishedAnchorBelow;
  bool _hasAppliedInitialPosition = false;
  bool _hasScheduledNearBottomUpdate = false;
  bool _hasScheduledReserveUpdate = false;

  /// Set when the streaming item finishes while a reserve is held, so the
  /// space is released even though the app still passes the reserve flag.
  bool _reserveReleasedByStreamEnd = false;

  /// Without a streaming item there is no end-of-stream signal, so a reply
  /// that arrives whole (a new assistant item after the pinned one) ends the
  /// reserve itself. A newly sent user item does not.
  bool _nonStreamedReplyArrived(ConversationViewport oldWidget) {
    if (!widget.reserveTrailingViewport ||
        widget.streamingItemId != null ||
        oldWidget.streamingItemId != null ||
        widget.items.length <= oldWidget.items.length ||
        widget.items.isEmpty) {
      return false;
    }
    return widget.items.last.role == ConversationRole.assistant;
  }

  bool get _reserveActive =>
      widget.reserveTrailingViewport && !_reserveReleasedByStreamEnd;

  /// Whether reserved space is left below the pinned item, which then stays
  /// where it is pinned when the viewport gets shorter. Once a reply has
  /// eaten the space, a reader at its end sees it pushed up as without one.
  bool get _reserveHoldsSpace => _reserveActive && _renderedReserve > 0.5;

  /// Scroll offset of [ConversationViewport.reserveAnchorItemId], measured
  /// after layout; null until known (a full viewport is reserved meanwhile).
  /// The reserve itself is sized in layout from this, so it tracks the
  /// transcript end and viewport height within the same frame.
  double? _pinOffset;

  /// The extent the reserve laid out last, to find the transcript end.
  double _renderedReserve = 0;
  double _previousKeyboardInset = 0;
  int _scrollGeneration = 0;

  /// The viewport's height at the last metrics change, and whether the
  /// transcript end was in view as of the last scroll: when the viewport
  /// gets shorter (a keyboard opening under a Scaffold, which removes its
  /// inset from the body's MediaQuery), what was at the bottom stays there.
  double? _lastViewportDimension;
  bool _atBottomBeforeResize = false;

  /// Set when the reader, during a turn whose reply has outgrown its
  /// reserved space, scrolls down to the end themselves: from then on the
  /// growing reply is followed. A reply is never followed on its own, and
  /// scrolling back up, or the next turn, ends it.
  bool _followsReply = false;

  /// Set the moment the user scrolls toward the start, which stops every
  /// automatic follow of the bottom until they scroll back to the end or
  /// something asks explicitly to scroll to the bottom.
  bool _detached = false;

  /// Set by [ConversationController.holdBottom] until the frame after it has
  /// been laid out: every layout of that frame keeps the transcript end at
  /// the bottom, so new content at the end is never drawn below the screen.
  bool _holdingBottom = false;

  @override
  void initState() {
    super.initState();
    _scrollController
      ..addListener(_updateNearBottom)
      ..addListener(_trackBottomForResize)
      ..heldOffset = _heldOffset;
    _listController.addListener(_scheduleAnchorCheck);
    _attachController(widget.controller);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_applyInitialPosition());
    });
  }

  @override
  void didUpdateWidget(covariant ConversationViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.detach(owner: _controllerAttachment);
      _attachController(widget.controller);
    }

    if (!oldWidget.reserveTrailingViewport && widget.reserveTrailingViewport ||
        (oldWidget.streamingItemId == null && widget.streamingItemId != null)) {
      _reserveReleasedByStreamEnd = false;
    } else if (widget.behavior.releaseReserveWhenStreamEnds &&
        ((oldWidget.streamingItemId != null &&
                widget.streamingItemId == null) ||
            _nonStreamedReplyArrived(oldWidget))) {
      _reserveReleasedByStreamEnd = true;
    }
    if (!oldWidget.reserveTrailingViewport && widget.reserveTrailingViewport ||
        oldWidget.reserveAnchorItemId != widget.reserveAnchorItemId) {
      _pinOffset = null;
      _followsReply = false;
    }
    _scheduleReserveUpdate();
    final itemsChanged = !_sameItemIds(oldWidget.items, widget.items);
    final streamingChanged =
        oldWidget.streamingItemId != widget.streamingItemId ||
        _streamingItemMutated(oldWidget.items, widget.items);
    final bottomInsetChanged = oldWidget.bottomInset != widget.bottomInset;
    final wasNearBottom = _nearBottom;
    if (!_hasAppliedInitialPosition &&
        widget.items.isNotEmpty &&
        (oldWidget.items.isEmpty || oldWidget.isLoading)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_applyInitialPosition());
      });
    }
    final grew =
        (widget.streamingItemId != null &&
            (streamingChanged || itemsChanged) &&
            widget.behavior.followStreamingWhenNearBottom) ||
        (widget.behavior.followAppendedItemsWhenNearBottom &&
            _appendedAtEnd(oldWidget.items, widget.items));
    if (wasNearBottom &&
        !_detached &&
        !_reserveActive &&
        ((bottomInsetChanged && widget.behavior.followBottomOnInsetChange) ||
            grew)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _nearBottom && !_detached) {
          unawaited(_scrollToBottom(false));
        }
      });
    } else if (_followsReply && !_detached && _reserveActive && grew) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _followsReply && !_detached) {
          unawaited(_scrollToBottom(false));
        }
      });
    }
    _scheduleNearBottomUpdate();
  }

  Future<void> _applyInitialPosition() async {
    if (!mounted ||
        _hasAppliedInitialPosition ||
        !_scrollController.hasClients) {
      return;
    }

    switch (widget.behavior.initialPosition) {
      case InitialConversationPosition.bottom:
        await _scrollToBottom(false);
      case InitialConversationPosition.top:
        _scrollController.jumpTo(0);
      case InitialConversationPosition.none:
        break;
    }
    _hasAppliedInitialPosition = true;
    _updateNearBottom();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset > _previousKeyboardInset &&
        _nearBottom &&
        !_detached &&
        !_reserveActive &&
        widget.behavior.keepBottomOnKeyboardOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _nearBottom && !_detached) {
          unawaited(_scrollToBottom(false));
        }
      });
    }
    _previousKeyboardInset = inset;
  }

  void _attachController(ConversationController controller) {
    controller.attach(
      scrollToBottom: _scrollToBottom,
      scrollToTop: _scrollToTop,
      scrollToItem: _scrollToItem,
      cancelScroll: _cancelScroll,
      isNearBottom: _isNearBottom,
      holdBottom: _holdBottom,
      owner: _controllerAttachment,
    );
    controller.setNearBottom(_nearBottom);
  }

  @override
  void dispose() {
    widget.controller.detach(owner: _controllerAttachment);
    _listController.removeListener(_scheduleAnchorCheck);
    _scrollController
      ..removeListener(_updateNearBottom)
      ..removeListener(_trackBottomForResize)
      ..dispose();
    super.dispose();
  }

  bool _sameItemIds(
    List<ConversationItem> before,
    List<ConversationItem> after,
  ) {
    if (before.length != after.length) return false;
    for (var index = 0; index < before.length; index++) {
      if (before[index].id != after[index].id) return false;
    }
    return true;
  }

  /// Whether [after] ends with an item [before] did not have.
  bool _appendedAtEnd(
    List<ConversationItem> before,
    List<ConversationItem> after,
  ) {
    if (after.isEmpty) return false;
    final last = after.last.id;
    return !before.any((item) => item.id == last);
  }

  bool _streamingItemMutated(
    List<ConversationItem> before,
    List<ConversationItem> after,
  ) {
    final id = widget.streamingItemId;
    if (id == null) return false;
    final oldIndex = before.indexWhere((item) => item.id == id);
    final newIndex = after.indexWhere((item) => item.id == id);
    return oldIndex != newIndex ||
        (oldIndex >= 0 && !identical(before[oldIndex], after[newIndex]));
  }

  Future<bool> _scrollToBottom(bool animated) async {
    if (!mounted || !_scrollController.hasClients) return false;
    final generation = ++_scrollGeneration;
    _detached = false;
    if (widget.items.isEmpty) {
      if (!animated) _scrollController.jumpTo(0);
      return true;
    }
    try {
      if (animated && !widget.behavior.reducedMotion) {
        _listController.animateToItem(
          index: widget.items.length,
          scrollController: _scrollController,
          duration: (_) => widget.behavior.scrollDuration,
          curve: (_) => Curves.fastOutSlowIn,
          alignment: _bottomAlignment,
          rect: _bottomRect,
        );
      } else {
        _listController.jumpToItem(
          index: widget.items.length,
          scrollController: _scrollController,
          alignment: _bottomAlignment,
          rect: _bottomRect,
        );
      }
      return generation == _scrollGeneration;
    } catch (_) {
      if (!mounted || !_scrollController.hasClients) return false;
      final target = _transcriptEndOffset;
      if (animated && !widget.behavior.reducedMotion) {
        await _scrollController.animateTo(
          target,
          duration: widget.behavior.scrollDuration,
          curve: Curves.fastOutSlowIn,
        );
      } else {
        _scrollController.jumpTo(target);
      }
      return generation == _scrollGeneration;
    }
  }

  void _holdBottom() {
    if (_holdingBottom) return;
    _holdingBottom = true;
    _detached = false;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _holdingBottom = false)
      ..ensureVisualUpdate();
  }

  double? _heldOffset(ScrollMetrics metrics) {
    final still = _offsetKeepingStill(metrics);
    if (!_holdingBottom) return still;
    // The reserve sits after the transcript, so the end is the maximum
    // minus whatever is currently reserved.
    return metrics.maxScrollExtent - _renderedReserve;
  }

  /// The streaming item and its extent as last laid out.
  ConversationItemId? _measuredStreamingId;
  double? _measuredStreamingExtent;

  /// The offset that keeps what is on screen still when the streaming item
  /// has changed size while wholly above the screen, or null to leave the
  /// position alone. A reader who scrolled on past a reply being written
  /// reads on undisturbed; one who can see it watches it push on down.
  double? _offsetKeepingStill(ScrollMetrics metrics) {
    final id = widget.streamingItemId;
    final index = id == null
        ? -1
        : widget.items.indexWhere((item) => item.id == id);
    if (index < 0 ||
        !_listController.isAttached ||
        index >= _listController.numberOfItems) {
      _measuredStreamingId = null;
      _measuredStreamingExtent = null;
      return null;
    }
    final (extent, estimated) = _listController.extentForIndex(index);
    final previous = _measuredStreamingId == id
        ? _measuredStreamingExtent
        : null;
    _measuredStreamingId = id;
    _measuredStreamingExtent = estimated ? null : extent;
    if (previous == null || estimated) return null;
    final delta = extent - previous;
    if (delta.abs() < 0.5) return null;
    var top = widget.theme.viewportPadding
        .resolve(Directionality.of(context))
        .top;
    for (var i = 0; i < index; i++) {
      top += _listController.extentForIndex(i).$1;
    }
    if (top + previous > metrics.pixels + 0.5) return null;
    return metrics.pixels + delta;
  }

  /// Aligns the trailing inset row to the viewport end. Without reserved
  /// space, leading alignment simply clamps to the maximum scroll extent.
  double get _bottomAlignment => _reserveActive ? 1 : 0;

  /// With reserved space, reveals the inset row plus the list's own bottom
  /// padding, which [_bottomAlignment] would otherwise leave below the fold.
  Rect? get _bottomRect {
    if (!_reserveActive) return null;
    final padding = widget.theme.viewportPadding.resolve(
      Directionality.of(context),
    );
    return Rect.fromLTWH(0, 0, 0, widget.bottomInset + padding.bottom);
  }

  /// The offset that shows the end of the transcript at the viewport bottom.
  double get _transcriptEndOffset {
    final position = _scrollController.position;
    // The reserve sits after the transcript, so the end is the maximum
    // minus whatever is currently reserved.
    return (position.maxScrollExtent - _renderedReserve).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
  }

  void _scheduleReserveUpdate() {
    if (!_reserveActive || _hasScheduledReserveUpdate) return;
    _hasScheduledReserveUpdate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _hasScheduledReserveUpdate = false;
      if (mounted) _updateReserve();
    });
  }

  /// Measures where the anchor sits, which only changes when the content
  /// above it does (not while a reply streams in below).
  void _updateReserve() {
    final anchorId = widget.reserveAnchorItemId;
    if (!_reserveActive ||
        anchorId == null ||
        !_scrollController.hasClients ||
        !_listController.isAttached) {
      return;
    }
    final index = widget.items.indexWhere((item) => item.id == anchorId);
    if (index < 0 || index >= _listController.numberOfItems) return;
    // Sum the extents above the anchor rather than asking the list for the
    // offset to reveal it: that call expects a jump to follow and leaves an
    // estimate behind, which the list later "corrects" toward, clamping
    // against an extent that ignores the reserve and moving the pin.
    final padding = widget.theme.viewportPadding.resolve(
      Directionality.of(context),
    );
    var anchorTop = padding.top;
    for (var i = 0; i < index; i++) {
      anchorTop += _listController.extentForIndex(i).$1;
    }
    if (!anchorTop.isFinite) return;
    final current = _pinOffset;
    if (current == null || (anchorTop - current).abs() > 0.5) {
      setState(() => _pinOffset = anchorTop);
    }
  }

  Future<bool> _scrollToTop(bool animated) async {
    if (!mounted || !_scrollController.hasClients) return false;
    final generation = ++_scrollGeneration;
    if (animated && !widget.behavior.reducedMotion) {
      await _scrollController.animateTo(
        0,
        duration: widget.behavior.scrollDuration,
        curve: Curves.fastOutSlowIn,
      );
    } else {
      _scrollController.jumpTo(0);
    }
    return generation == _scrollGeneration;
  }

  Future<bool> _scrollToItem(
    ConversationItemId id,
    bool animated,
    double alignment,
  ) async {
    final index = widget.items.indexWhere((item) => item.id == id);
    if (!mounted || !_scrollController.hasClients || index < 0) return false;
    final generation = ++_scrollGeneration;
    try {
      if (animated && !widget.behavior.reducedMotion) {
        _listController.animateToItem(
          index: index,
          scrollController: _scrollController,
          duration: (_) => widget.behavior.scrollDuration,
          curve: (_) => Curves.fastOutSlowIn,
          alignment: alignment,
        );
      } else {
        _listController.jumpToItem(
          index: index,
          scrollController: _scrollController,
          alignment: alignment,
        );
      }
      return generation == _scrollGeneration;
    } catch (_) {
      return false;
    }
  }

  void _cancelScroll() {
    _scrollGeneration++;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.offset);
    }
  }

  void _updateNearBottom() {
    if (!_scrollController.hasClients) return;
    if (_detached && _reachedEndAgain()) _detached = false;
    _startFollowingReply();
    _updateAnchorBelow();
    final isNear = _isNearBottom(widget.behavior.nearBottomThreshold);
    if (_hasPublishedNearBottom && isNear == _nearBottom) return;
    _nearBottom = isNear;
    _hasPublishedNearBottom = true;
    widget.controller.setNearBottom(isNear);
    widget.onNearBottomChanged?.call(isNear);
  }

  void _updateAnchorBelow() {
    final callback = widget.onAnchorBelowViewportChanged;
    if (callback == null || !_scrollController.hasClients) return;
    final below = _isAnchorBelowViewport();
    if (below == _publishedAnchorBelow) return;
    _publishedAnchorBelow = below;
    callback(below);
  }

  /// The list learns which items show only when it lays out, after the
  /// scroll that moved them, so the last scroll of a fling would leave the
  /// anchor's state stale until the next one. The list says when they
  /// change, mid-layout, so the check waits for the frame to finish.
  void _scheduleAnchorCheck() {
    if (_anchorCheckScheduled) return;
    _anchorCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _anchorCheckScheduled = false;
      if (mounted) _updateAnchorBelow();
    });
  }

  bool _anchorCheckScheduled = false;

  bool _isAnchorBelowViewport() {
    final index = widget.items.indexWhere(
      (item) => item.id == widget.anchorItemId,
    );
    if (index < 0 || !_listController.isAttached) {
      return !_isNearBottom(null);
    }
    final visible = _listController.visibleRange;
    if (visible == null) return !_isNearBottom(null);
    return index > visible.$2;
  }

  /// Starts following the reply when the reader has scrolled down to its
  /// end themselves, past the space reserved for it.
  void _startFollowingReply() {
    if (_followsReply || !_reserveActive || _renderedReserve > 0.5) return;
    final scrollingToEnd =
        _scrollController.position.userScrollDirection ==
        ScrollDirection.reverse;
    if (scrollingToEnd && _isNearBottom(null)) {
      _followsReply = true;
      _detached = false;
    }
  }

  /// Back at the end: within the near-bottom threshold while the user is
  /// scrolling toward it, or flush with it once they have stopped.
  bool _reachedEndAgain() {
    // Flutter's "reverse" is toward the end: the content moves up.
    final scrollingToEnd =
        _scrollController.position.userScrollDirection ==
        ScrollDirection.reverse;
    return _isNearBottom(scrollingToEnd ? null : 2);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final towardStart =
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null &&
            (notification.scrollDelta ?? 0) < 0) ||
        (notification is UserScrollNotification &&
            notification.direction == ScrollDirection.forward);
    if (towardStart) _followsReply = false;
    if (towardStart && !_detached) {
      _detached = true;
      _scrollGeneration++;
    }
    return false;
  }

  void _scheduleNearBottomUpdate() {
    if (_hasScheduledNearBottomUpdate) return;
    _hasScheduledNearBottomUpdate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _hasScheduledNearBottomUpdate = false;
      if (mounted) _updateNearBottom();
    });
  }

  void _trackBottomForResize() => _atBottomBeforeResize = _isNearBottom(null);

  bool _onScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    _scheduleReserveUpdate();
    final viewport = notification.metrics.viewportDimension;
    final previous = _lastViewportDimension;
    _lastViewportDimension = viewport;
    if (previous != null &&
        viewport < previous &&
        _atBottomBeforeResize &&
        !_detached &&
        !_reserveHoldsSpace &&
        widget.behavior.keepBottomOnKeyboardOpen &&
        _scrollController.hasClients) {
      final position = _scrollController.position;
      final target = (position.pixels + previous - viewport).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (target != position.pixels) _scrollController.jumpTo(target);
    }
    if (_scrollController.hasClients) _trackBottomForResize();
    return false;
  }

  bool _isNearBottom(double? threshold) {
    if (!_scrollController.hasClients) return false;
    return _scrollController.position.pixels >=
        _transcriptEndOffset -
            (threshold ?? widget.behavior.nearBottomThreshold);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return widget.builders.loadingBuilder?.call(context) ??
          const Center(child: CircularProgressIndicator());
    }
    if (widget.items.isEmpty && widget.streamingItemId == null) {
      return widget.builders.emptyBuilder?.call(context) ??
          const Center(child: Text('No messages yet'));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onScrollMetrics,
        child: _scrollView(),
      ),
    );
  }

  Widget _scrollView() {
    final reserve = _reserveActive;
    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: widget.theme.viewportPadding,
          sliver: SuperSliverList(
            listController: _listController,
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                if (index < widget.items.length) {
                  final item = widget.items[index];
                  return KeyedSubtree(
                    key: _ConversationItemKey(item.id),
                    child:
                        widget.builders.itemBuilder?.call(
                          context,
                          item,
                          index,
                        ) ??
                        _DefaultConversationItem(
                          item: item,
                          theme: widget.theme,
                          builders: widget.builders,
                          actions: widget.actions,
                        ),
                  );
                }
                return SizedBox(
                  key: ValueKey<String>(
                    'conversation-bottom-inset-${widget.bottomInset}',
                  ),
                  height: widget.bottomInset,
                );
              },
              childCount: widget.items.length + 1,
              findChildIndexCallback: _findChildIndex,
            ),
          ),
        ),
        // Space after the transcript so a pinned item can reach the top. It
        // is sized in layout to only what that needs, so a growing reply eats
        // it away without moving anything, and it appears at once but shrinks
        // over time when released, letting the scroll position settle.
        TweenAnimationBuilder<double>(
          key: const ValueKey<String>('conversation-reserved-viewport'),
          tween: Tween<double>(end: reserve ? 1 : 0),
          duration: reserve || widget.behavior.reducedMotion
              ? Duration.zero
              : widget.behavior.scrollDuration,
          curve: Curves.easeOutCubic,
          builder: (context, factor, _) => ReservedTrailingSliver(
            pinOffset: widget.reserveAnchorItemId == null ? null : _pinOffset,
            factor: factor,
            pinAlignment: widget.reserveAnchorAlignment,
            onExtentChanged: (extent) => _renderedReserve = extent,
          ),
        ),
      ],
    );
  }

  int? _findChildIndex(Key key) {
    if (key is! _ConversationItemKey) return null;
    final index = widget.items.indexWhere((item) => item.id == key.value);
    return index == -1 ? null : index;
  }
}

class _ConversationItemKey extends ValueKey<ConversationItemId> {
  const _ConversationItemKey(super.value);
}

class _DefaultConversationItem extends StatelessWidget {
  final ConversationItem item;
  final ConversationThemeData theme;
  final ConversationBuilders builders;
  final ConversationActionPolicy? actions;

  const _DefaultConversationItem({
    required this.item,
    required this.theme,
    required this.builders,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = item.role == ConversationRole.user;
    final textStyle = isUser
        ? theme.userTextStyle ?? Theme.of(context).textTheme.bodyMedium
        : theme.assistantTextStyle ?? Theme.of(context).textTheme.bodyMedium;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < item.blocks.length; index++) ...[
          if (index > 0) SizedBox(height: theme.blockSpacing),
          _buildBlock(context, item.blocks[index], index, textStyle),
        ],
        if (actions != null && actions!.visible(item).isNotEmpty)
          Wrap(
            children: [
              for (final action in actions!.visible(item))
                IconButton(
                  key: Key('conversation-action-${item.id}-${action.name}'),
                  tooltip: action.name,
                  onPressed: actions!.enabled(item, action)
                      ? () => actions!.onIntent?.call(
                          ConversationActionIntent(
                            kind: action,
                            itemId: item.id,
                          ),
                        )
                      : null,
                  icon: Icon(_iconFor(action)),
                ),
            ],
          ),
      ],
    );
    final decoration = isUser
        ? theme.userBubbleDecoration ??
              BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              )
        : theme.assistantBubbleDecoration ??
              BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              );
    return Padding(
      padding: theme.itemPadding,
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: theme.maxBubbleWidth),
          child: DecoratedBox(
            decoration: decoration,
            child: Padding(padding: theme.bubblePadding, child: content),
          ),
        ),
      ),
    );
  }

  Widget _buildBlock(
    BuildContext context,
    ConversationBlock block,
    int index,
    TextStyle? textStyle,
  ) {
    final data = ConversationBlockContext(
      item: item,
      block: block,
      blockIndex: index,
    );
    final exactBuilder = builders.blockBuilders[block.runtimeType];
    if (exactBuilder != null) return exactBuilder(context, data);
    if (block case CustomBlock(:final type)) {
      final customBuilder = builders.customBlockBuilders[type];
      if (customBuilder != null) return customBuilder(context, data);
    }
    return switch (block) {
      TextBlock(:final text) => TextBlockView(text: text, style: textStyle),
      MarkdownBlock(:final source) => MarkdownBlockView(source: source),
      StatusBlock() => StatusBlockView(block: block),
      CardBlock() => ConversationCard(
        body: Text('Card content requires a card builder.', style: textStyle),
      ),
      CustomBlock() => Text(
        'Unsupported conversation content',
        style: textStyle,
      ),
    };
  }

  IconData _iconFor(ConversationActionKind kind) => switch (kind) {
    ConversationActionKind.copy => Icons.copy,
    ConversationActionKind.edit => Icons.edit,
    ConversationActionKind.retry ||
    ConversationActionKind.regenerate => Icons.refresh,
    ConversationActionKind.cancel => Icons.stop,
    ConversationActionKind.accept => Icons.check,
    ConversationActionKind.reject => Icons.close,
    ConversationActionKind.custom => Icons.more_horiz,
  };
}

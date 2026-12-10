import 'package:flutter/foundation.dart';

import '../model/conversation_item.dart';

typedef ConversationScrollToBottom = Future<bool> Function(bool animated);
typedef ConversationScrollToTop = Future<bool> Function(bool animated);
typedef ConversationScrollToItem =
    Future<bool> Function(
      ConversationItemId id,
      bool animated,
      double alignment,
    );
typedef ConversationCancelScroll = void Function();
typedef ConversationNearBottom = bool Function(double? threshold);
typedef ConversationHoldBottom = void Function();

/// A hook-free, implementation-private seam for controlling a viewport.
class ConversationController extends ChangeNotifier {
  ConversationScrollToBottom? _scrollToBottom;
  ConversationScrollToTop? _scrollToTop;
  ConversationScrollToItem? _scrollToItem;
  ConversationCancelScroll? _cancelScroll;
  ConversationNearBottom? _isNearBottom;
  ConversationHoldBottom? _holdBottom;
  Object? _attachmentOwner;
  bool _nearBottom = false;

  bool get isAttached => _scrollToBottom != null;
  bool get nearBottom => _nearBottom;

  Future<bool> scrollToBottom({bool animated = true}) =>
      _scrollToBottom?.call(animated) ?? Future<bool>.value(false);

  Future<bool> scrollToTop({bool animated = false}) =>
      _scrollToTop?.call(animated) ?? Future<bool>.value(false);

  Future<bool> scrollToItem(
    ConversationItemId id, {
    bool animated = true,
    double alignment = 0.1,
  }) =>
      _scrollToItem?.call(id, animated, alignment) ?? Future<bool>.value(false);

  Future<bool> ensureStreamingItemVisible() => scrollToBottom();

  bool isNearBottom({double? threshold}) =>
      _isNearBottom?.call(threshold) ?? _nearBottom;

  void cancelActiveScroll() => _cancelScroll?.call();

  /// Keeps the end of the transcript at the bottom of the screen through the
  /// next layout, for a change the app makes to the end itself, such as
  /// swapping the last reply for another version of it. A scroll asked for
  /// after the frame comes one frame late, so a longer replacement would be
  /// drawn once with its end below the screen before jumping into place.
  /// Call it before the change is built; it moves the list in the same
  /// layout that measures the new content.
  void holdBottom() => _holdBottom?.call();

  void attach({
    required ConversationScrollToBottom scrollToBottom,
    required ConversationScrollToTop scrollToTop,
    required ConversationScrollToItem scrollToItem,
    required ConversationCancelScroll cancelScroll,
    ConversationNearBottom? isNearBottom,
    ConversationHoldBottom? holdBottom,
    Object? owner,
  }) {
    _scrollToBottom = scrollToBottom;
    _scrollToTop = scrollToTop;
    _scrollToItem = scrollToItem;
    _cancelScroll = cancelScroll;
    _isNearBottom = isNearBottom;
    _holdBottom = holdBottom;
    _attachmentOwner = owner;
  }

  /// Detaches only when [owner] still owns the current viewport attachment.
  /// This prevents a retiring widget from clearing a replacement widget's
  /// callbacks when both briefly share this controller during keyed rebuilds.
  void detach({Object? owner}) {
    if (owner != null && !identical(owner, _attachmentOwner)) return;
    _scrollToBottom = null;
    _scrollToTop = null;
    _scrollToItem = null;
    _cancelScroll = null;
    _isNearBottom = null;
    _holdBottom = null;
    _attachmentOwner = null;
    _setNearBottom(false);
  }

  void setNearBottom(bool value) => _setNearBottom(value);

  void _setNearBottom(bool value) {
    if (_nearBottom == value) return;
    _nearBottom = value;
    notifyListeners();
  }
}

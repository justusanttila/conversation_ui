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

/// A hook-free, implementation-private seam for controlling a viewport.
class ConversationController extends ChangeNotifier {
  ConversationScrollToBottom? _scrollToBottom;
  ConversationScrollToTop? _scrollToTop;
  ConversationScrollToItem? _scrollToItem;
  ConversationCancelScroll? _cancelScroll;
  ConversationNearBottom? _isNearBottom;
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

  void attach({
    required ConversationScrollToBottom scrollToBottom,
    required ConversationScrollToTop scrollToTop,
    required ConversationScrollToItem scrollToItem,
    required ConversationCancelScroll cancelScroll,
    ConversationNearBottom? isNearBottom,
  }) {
    _scrollToBottom = scrollToBottom;
    _scrollToTop = scrollToTop;
    _scrollToItem = scrollToItem;
    _cancelScroll = cancelScroll;
    _isNearBottom = isNearBottom;
  }

  void detach() {
    _scrollToBottom = null;
    _scrollToTop = null;
    _scrollToItem = null;
    _cancelScroll = null;
    _isNearBottom = null;
    _setNearBottom(false);
  }

  void setNearBottom(bool value) => _setNearBottom(value);

  void _setNearBottom(bool value) {
    if (_nearBottom == value) return;
    _nearBottom = value;
    notifyListeners();
  }
}

import 'package:flutter/foundation.dart';

import '../model/conversation_item.dart';

class ConversationEditState {
  final ConversationItemId? itemId;
  final String draft;

  const ConversationEditState({this.itemId, this.draft = ''});

  bool get isEditing => itemId != null;
}

/// State-management-neutral edit coordination for a conversation composer.
class ConversationEditController extends ChangeNotifier {
  ConversationEditState _state = const ConversationEditState();

  ConversationEditState get state => _state;

  void begin(ConversationItemId itemId, String draft) {
    _state = ConversationEditState(itemId: itemId, draft: draft);
    notifyListeners();
  }

  void updateDraft(String draft) {
    if (!_state.isEditing || _state.draft == draft) return;
    _state = ConversationEditState(itemId: _state.itemId, draft: draft);
    notifyListeners();
  }

  ConversationEditState commit() {
    final completed = _state;
    cancel();
    return completed;
  }

  void cancel() {
    if (!_state.isEditing) return;
    _state = const ConversationEditState();
    notifyListeners();
  }
}

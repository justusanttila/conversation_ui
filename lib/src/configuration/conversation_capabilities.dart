class ConversationCapabilities {
  final bool canEdit;
  final bool canRetry;
  final bool canAccept;
  final bool canReject;

  const ConversationCapabilities({
    this.canEdit = false,
    this.canRetry = false,
    this.canAccept = false,
    this.canReject = false,
  });
}

# conversation_ui

Flutter widgets for a conversation with an AI model: a transcript that
scrolls well while a reply streams in, a composer, and Markdown that fades
in as it arrives. It knows nothing about any AI provider. The app turns its
own messages into `ConversationItem`s and handles the callbacks.

## What is here

- **`ChatConversationView`** is the whole surface: the transcript above and
  the composer below. `IdeationConversationView` is the same with a slot
  for a clear action.
- **`ConversationViewport`** is the transcript on its own. It keeps the end
  in view while a reply grows and the reader is near the end, stops
  following the moment the reader scrolls away, and holds its place when
  the keyboard opens or the composer grows. With `reserveTrailingViewport`
  a newly sent message can be pinned at the top while its reply grows
  below it.
- **`ConversationComposer`** is the text field with its send, save and stop
  button. Its mode (`ComposerMode`) says whether it is composing, editing,
  busy, blocked or disabled, and `actionBuilder` lets the app draw the
  button in its own style.
- **`ConversationController`** scrolls the transcript from outside: to the
  end, to the top, or to an item by its id. It also reports whether the
  reader is near the end.
- **Blocks.** An item holds a list of blocks: `TextBlock`, `MarkdownBlock`,
  `StatusBlock` (a label with a phase and optional progress), `CardBlock`
  for the app's own data, and `CustomBlock` as an escape hatch.
- **`StreamingContentFade`** and **`StreamingMarkdownDocument`** fade each
  newly arrived piece of text in while keeping line breaks and Markdown as
  they will be in the finished reply. `docs/streaming-reveal-notes.md` says
  why it is built the way it is.
- **`TextSearchController`** finds words in the texts the app gives it and
  steps through the places. `TextSearchBar` is its field with the count and
  arrows, and `TextMatchHighlight`, under a `TextSearchScope`, marks the
  matches in whatever text a row draws, Markdown included. An app that shows
  pages instead of rows opens them itself (`onShowText`, `readersPlace`).
- **`MarkdownBlockView`** renders Markdown with tables that scroll sideways
  and, unless turned off, TeX such as `$\rightarrow$` shown as the
  characters it stands for (`withMathAsText`).

## Install

The package is not on pub.dev. Depend on it from git:

```yaml
dependencies:
  conversation_ui:
    git:
      url: https://github.com/justusanttila/conversation_ui.git
```

or by path, beside the app:

```yaml
dependencies:
  conversation_ui:
    path: ../packages/conversation_ui
```

## Usage

```dart
import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _conversation = ConversationController();
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _items = <ConversationItem>[];

  void _send(String message) {
    setState(() {
      _items.add(
        ConversationItem(
          id: _items.length,
          role: ConversationRole.user,
          blocks: [TextBlock(message)],
        ),
      );
    });
    _text.clear();
    _conversation.scrollToBottom();
    // Ask the model here, and add or replace an assistant item as the
    // reply streams in.
  }

  @override
  void dispose() {
    _conversation.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ChatConversationView(
          items: _items,
          controller: _conversation,
          composer: ChatComposerConfig(
            textController: _text,
            focusNode: _focus,
            onSubmit: _send,
            submitOnEnter: true,
          ),
        ),
      ),
    );
  }
}
```

The widgets are built on `material_ui`, which replaced the SDK's Material
library in Flutter 3.50. `MarkdownBlockView` wraps flutter_markdown_plus,
which still reads the SDK's theme, in `MaterialUiCompatibilityBridge`
itself, so an app needs no bridge of its own for it.

A streaming reply is an item with `isStreaming: true` whose blocks the app
replaces as text arrives. Pass its id as `streamingItemId` so the viewport
follows it. Item ids must be unique and stay the same across rebuilds.

## Making it the app's own

- `ConversationThemeData` sets the paddings, the bubble width and
  decorations, the text styles and the fade durations.
- `ConversationBehavior` sets where the transcript opens, when it follows
  the end, and the scroll duration. `ConversationBehavior.manualScroll()`
  never moves the transcript on its own.
- `ConversationBuilders` replaces how an item, a block type or a
  `CustomBlock` is drawn, and what shows while the transcript is empty or
  loading. Supplying one builder leaves the rest as it is.
- `ConversationActionPolicy` says which actions (copy, edit, retry and so
  on) an item offers and receives them as `ConversationActionIntent`s.

## Development

```
dart format lib test
flutter analyze
flutter test
```

## License

MIT. See [LICENSE](LICENSE).

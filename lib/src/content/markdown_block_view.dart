import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as markdown;

class MarkdownBlockView extends StatelessWidget {
  final String source;
  final MarkdownStyleSheet? styleSheet;
  final markdown.ExtensionSet? extensionSet;

  const MarkdownBlockView({
    super.key,
    required this.source,
    this.styleSheet,
    this.extensionSet,
  });

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: source,
      selectable: true,
      styleSheet: styleSheet,
      extensionSet: extensionSet,
    );
  }
}

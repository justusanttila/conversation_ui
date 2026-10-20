import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as markdown;

class MarkdownBlockView extends StatelessWidget {
  final String source;
  final MarkdownStyleSheet? styleSheet;
  final markdown.ExtensionSet? extensionSet;
  final bool selectable;

  /// Called with a link's text, href and title when it is tapped. Without
  /// it, links are set as links but do nothing.
  final MarkdownTapLinkCallback? onTapLink;

  const MarkdownBlockView({
    super.key,
    required this.source,
    this.styleSheet,
    this.extensionSet,
    this.selectable = true,
    this.onTapLink,
  });

  @override
  Widget build(BuildContext context) {
    // Tables keep their columns as wide as their text and scroll sideways,
    // rather than squeezing every column into a narrow panel. (The package
    // scrolls a table only with fixed or intrinsic column widths.)
    final sheet = styleSheet ?? MarkdownStyleSheet.fromTheme(Theme.of(context));
    final width = sheet.tableColumnWidth;
    final scrolling =
        width is FixedColumnWidth || width is IntrinsicColumnWidth;
    return MarkdownBody(
      data: source,
      selectable: selectable,
      styleSheet: scrolling
          ? sheet
          : sheet.copyWith(tableColumnWidth: const IntrinsicColumnWidth()),
      extensionSet: extensionSet,
      onTapLink: onTapLink,
    );
  }
}

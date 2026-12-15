// flutter_markdown_plus still builds on the SDK's Material library: its
// style sheet takes that library's ThemeData, and its widgets read that
// library's Theme. Remove with the bridge below once it moves to
// material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy show Theme;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as markdown;

import 'markdown_math.dart';

class MarkdownBlockView extends StatelessWidget {
  final String source;
  final MarkdownStyleSheet? styleSheet;
  final markdown.ExtensionSet? extensionSet;
  final bool selectable;

  /// Called with a link's text, href and title when it is tapped. Without
  /// it, links are set as links but do nothing.
  final MarkdownTapLinkCallback? onTapLink;

  /// Whether math such as `$\rightarrow$` shows as the characters it stands
  /// for ([withMathAsText]) rather than as written.
  final bool mathAsText;

  const MarkdownBlockView({
    super.key,
    required this.source,
    this.styleSheet,
    this.extensionSet,
    this.selectable = true,
    this.onTapLink,
    this.mathAsText = true,
  });

  @override
  Widget build(BuildContext context) {
    // The bridge hands the app's theme and localizations to the markdown
    // widgets, which look them up in the SDK's Material library.
    // ignore: deprecated_member_use
    return MaterialUiCompatibilityBridge(
      child: Builder(builder: _buildMarkdown),
    );
  }

  Widget _buildMarkdown(BuildContext context) {
    // Tables keep their columns as wide as their text and scroll sideways,
    // rather than squeezing every column into a narrow panel. (The package
    // scrolls a table only with fixed or intrinsic column widths.)
    final sheet =
        styleSheet ?? MarkdownStyleSheet.fromTheme(legacy.Theme.of(context));
    final width = sheet.tableColumnWidth;
    final scrolling =
        width is FixedColumnWidth || width is IntrinsicColumnWidth;
    return MarkdownBody(
      data: mathAsText ? withMathAsText(source) : source,
      selectable: selectable,
      styleSheet: scrolling
          ? sheet
          : sheet.copyWith(tableColumnWidth: const IntrinsicColumnWidth()),
      extensionSet: extensionSet,
      onTapLink: onTapLink,
    );
  }
}

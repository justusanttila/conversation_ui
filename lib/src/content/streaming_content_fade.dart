import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as markdown;

/// The source range and current alpha of one received streaming delta.
@immutable
class StreamingTextRange {
  const StreamingTextRange({
    required this.start,
    required this.end,
    required this.opacity,
  });

  final int start;
  final int end;
  final double opacity;
}

/// Builds a single [TextSpan] tree for a streaming document.
///
/// Ranges are in source order. Implementations should use [TextSpan]s only:
/// WidgetSpan makes a chunk indivisible and changes normal line wrapping.
typedef StreamingTextSpanBuilder =
    TextSpan Function(
      BuildContext context,
      String source,
      List<StreamingTextRange> ranges,
    );

/// Builds a cached streaming document from the current source and its ranges.
typedef StreamingContentWidgetBuilder =
    Widget Function(
      BuildContext context,
      String source,
      List<StreamingTextRange> ranges,
    );

/// Reveals appended text ranges with one shared animation clock.
///
/// [builder] remains the authoritative static renderer. Supply [spanBuilder]
/// for a streaming renderer that maps source ranges to visible text. This
/// separates markdown parsing from animation frames and keeps an app's final
/// markdown renderer unchanged.
class StreamingContentFade extends StatefulWidget {
  const StreamingContentFade({
    super.key,
    required this.content,
    required this.isStreaming,
    required this.builder,
    this.spanBuilder,
    this.streamingBuilder,
    this.fadeDuration = const Duration(milliseconds: 200),
    this.curve = Curves.easeOut,
  }) : assert(fadeDuration > Duration.zero);

  final String content;
  final bool isStreaming;
  final Widget Function(BuildContext context, String content) builder;
  final StreamingTextSpanBuilder? spanBuilder;
  final StreamingContentWidgetBuilder? streamingBuilder;
  final Duration fadeDuration;
  final Curve curve;

  @override
  State<StreamingContentFade> createState() => _StreamingContentFadeState();
}

class _StreamingContentFadeState extends State<StreamingContentFade>
    with SingleTickerProviderStateMixin {
  final List<_Arrival> _arrivals = <_Arrival>[];
  late final Ticker _ticker;
  String _content = '';
  bool _showStreamingRenderer = false;
  Duration _elapsed = Duration.zero;
  Duration _tickerBase = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _content = widget.content;
    if (widget.isStreaming && _content.isNotEmpty) {
      _append(_content, 0);
      _showStreamingRenderer = _hasStreamingRenderer;
      _startTicker();
    }
  }

  @override
  void didUpdateWidget(covariant StreamingContentFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.content != _content) {
      if (widget.isStreaming && widget.content.startsWith(_content)) {
        _append(widget.content.substring(_content.length), _content.length);
        _showStreamingRenderer = _hasStreamingRenderer;
        _startTicker();
      } else {
        _arrivals.clear();
        if (widget.isStreaming && widget.content.isNotEmpty) {
          _append(widget.content, 0);
          _showStreamingRenderer = _hasStreamingRenderer;
          _startTicker();
        }
      }
      _content = widget.content;
    }

    if (!widget.isStreaming && oldWidget.isStreaming) {
      if (_hasActiveRanges(_elapsed)) {
        _showStreamingRenderer = _hasStreamingRenderer;
        _startTicker();
      } else {
        _showStreamingRenderer = false;
      }
    }
  }

  void _append(String delta, int start) {
    if (delta.isEmpty) return;
    final safeStart = _graphemeStart(widget.content, start);
    if (safeStart < start && _arrivals.isNotEmpty) {
      final previous = _arrivals.removeLast();
      if (previous.start < safeStart) {
        _arrivals.add(_Arrival(previous.start, safeStart, previous.arrivedAt));
      }
    }
    _arrivals.add(_Arrival(safeStart, start + delta.length, _elapsed));
  }

  int _graphemeStart(String source, int offset) {
    var start = 0;
    for (final grapheme in source.characters) {
      final end = start + grapheme.length;
      if (offset <= end) return offset == end ? end : start;
      start = end;
    }
    return offset;
  }

  bool get _hasStreamingRenderer =>
      widget.streamingBuilder != null || widget.spanBuilder != null;

  void _startTicker() {
    if (!_ticker.isActive && _showStreamingRenderer) {
      _tickerBase = _elapsed;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    _elapsed = _tickerBase + elapsed;
    _pruneSettled();
    if (!_hasActiveRanges(_elapsed)) {
      _ticker.stop();
      if (!widget.isStreaming && mounted) {
        setState(() => _showStreamingRenderer = false);
      }
      return;
    }
    if (mounted) setState(() {});
  }

  /// Drops arrivals whose fade has completed.
  ///
  /// Without this the range list grows for the entire stream (one entry per
  /// received delta), making the per-frame opacity lookup progressively more
  /// expensive. Settled arrivals render at full opacity anyway, so removing
  /// them is a no-op visually and keeps the working set bounded by the number
  /// of concurrently fading deltas.
  void _pruneSettled() {
    var settled = 0;
    for (final arrival in _arrivals) {
      if (_elapsed - arrival.arrivedAt >= widget.fadeDuration) {
        settled++;
      } else {
        // Arrivals are appended in time order, so the first un-settled one
        // ends the run of settled arrivals.
        break;
      }
    }
    if (settled > 0) _arrivals.removeRange(0, settled);
  }

  bool _hasActiveRanges(Duration now) =>
      _arrivals.any((arrival) => now - arrival.arrivedAt < widget.fadeDuration);

  List<StreamingTextRange> _ranges(Duration now) => _arrivals
      .map((arrival) {
        final elapsed = now - arrival.arrivedAt;
        final linear =
            elapsed.inMicroseconds / widget.fadeDuration.inMicroseconds;
        return StreamingTextRange(
          start: arrival.start,
          end: arrival.end,
          opacity: widget.curve.transform(linear.clamp(0.0, 1.0)),
        );
      })
      .toList(growable: false);

  @override
  Widget build(BuildContext context) {
    final streamingBuilder = widget.streamingBuilder;
    if (_showStreamingRenderer && streamingBuilder != null) {
      return streamingBuilder(context, widget.content, _ranges(_elapsed));
    }
    final spanBuilder = widget.spanBuilder;
    if (!_showStreamingRenderer || spanBuilder == null) {
      return widget.builder(context, widget.content);
    }
    return RichText(
      text: spanBuilder(context, widget.content, _ranges(_elapsed)),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class _Arrival {
  const _Arrival(this.start, this.end, this.arrivedAt);

  final int start;
  final int end;
  final Duration arrivedAt;
}

/// Splits plain text into alpha-adjusted [TextSpan]s for [spanBuilder].
TextSpan streamingPlainTextSpanBuilder({
  required String source,
  required List<StreamingTextRange> ranges,
  TextStyle? style,
}) {
  final children = <InlineSpan>[];
  for (final range in ranges) {
    if (range.start >= range.end || range.end > source.length) continue;
    final baseColor = style?.color ?? const Color(0xFF000000);
    final fadedColor = baseColor.withValues(alpha: baseColor.a * range.opacity);
    children.add(
      TextSpan(
        text: source.substring(range.start, range.end),
        style:
            style?.copyWith(color: fadedColor) ?? TextStyle(color: fadedColor),
      ),
    );
  }
  return TextSpan(style: style, children: children);
}

/// A lightweight streaming adapter for the inline markdown styles used by
/// [MarkdownBody]. It maps source positions to visible characters, so marker
/// characters such as `**`, backticks, and link URLs never receive an alpha.
/// Block layout continues to be supplied by the application's static markdown
/// renderer once a response settles.
TextSpan streamingMarkdownTextSpanBuilder({
  required BuildContext context,
  required String source,
  required List<StreamingTextRange> ranges,
  MarkdownStyleSheet? styleSheet,
}) {
  final base = styleSheet?.p ?? DefaultTextStyle.of(context).style;
  final strong = styleSheet?.strong;
  final emphasis = styleSheet?.em;
  final code = styleSheet?.code;
  final link = styleSheet?.a;
  final output = <_VisibleGlyph>[];
  var index = 0;
  var bold = false;
  var italic = false;
  var inlineCode = false;

  while (index < source.length) {
    final linkMatch = RegExp(
      r'^\[([^\]]*)\]\([^)]*\)',
    ).matchAsPrefix(source, index);
    if (linkMatch != null) {
      final label = linkMatch.group(1)!;
      final labelStart = index + 1;
      for (var i = 0; i < label.length; i++) {
        output.add(_VisibleGlyph(label[i], labelStart + i, link ?? base));
      }
      index += linkMatch.group(0)!.length;
      continue;
    }
    if ((source.startsWith('**', index) || source.startsWith('__', index)) &&
        source.indexOf(source.substring(index, index + 2), index + 2) != -1) {
      bold = !bold;
      index += 2;
      continue;
    }
    if (source.codeUnitAt(index) == 0x60 &&
        source.indexOf('`', index + 1) != -1) {
      inlineCode = !inlineCode;
      index++;
      continue;
    }
    final marker = source[index];
    if ((marker == '*' || marker == '_') &&
        source.indexOf(marker, index + 1) != -1) {
      italic = !italic;
      index++;
      continue;
    }
    // A heading marker is source syntax; omit it only at the beginning of a
    // line, leaving ordinary # characters visible.
    if ((index == 0 || source[index - 1] == '\n') &&
        source.startsWith('# ', index)) {
      index += 2;
      continue;
    }
    final unit = source.codeUnitAt(index);
    final width =
        unit >= 0xd800 &&
            unit <= 0xdbff &&
            index + 1 < source.length &&
            source.codeUnitAt(index + 1) >= 0xdc00 &&
            source.codeUnitAt(index + 1) <= 0xdfff
        ? 2
        : 1;
    var style = base;
    if (bold) style = style.merge(strong);
    if (italic) style = style.merge(emphasis);
    if (inlineCode) style = style.merge(code);
    output.add(
      _VisibleGlyph(source.substring(index, index + width), index, style),
    );
    index += width;
  }

  final children = <InlineSpan>[];
  _VisibleGlyph? previous;
  var buffer = StringBuffer();
  void flush() {
    if (previous == null) return;
    final color =
        previous.style.color ??
        DefaultTextStyle.of(context).style.color ??
        Colors.black;
    final faded = _fadeStyle(previous.style, color, previous.opacity);
    children.add(TextSpan(text: buffer.toString(), style: faded));
    buffer = StringBuffer();
  }

  for (final glyph in output) {
    final opacity = _opacityAt(glyph.sourceOffset, ranges);
    final next = glyph.copyWith(opacity: opacity);
    if (previous != null &&
        (previous.style != next.style || previous.opacity != next.opacity)) {
      flush();
    }
    previous = next;
    buffer.write(next.text);
  }
  flush();
  return TextSpan(style: base, children: children);
}

double _opacityAt(int sourceOffset, List<StreamingTextRange> ranges) {
  for (final range in ranges) {
    if (sourceOffset >= range.start && sourceOffset < range.end) {
      return range.opacity;
    }
  }
  return 1;
}

class _VisibleGlyph {
  const _VisibleGlyph(
    this.text,
    this.sourceOffset,
    this.style, {
    this.opacity = 1,
  });

  final String text;
  final int sourceOffset;
  final TextStyle style;
  final double opacity;

  _VisibleGlyph copyWith({double? opacity}) => _VisibleGlyph(
    text,
    sourceOffset,
    style,
    opacity: opacity ?? this.opacity,
  );
}

/// Cached Markdown block renderer for [StreamingContentFade.streamingBuilder].
///
/// It keeps closed blocks on the application's established Markdown widget and
/// only rebuilds the still-growing final text block on animation frames.
class StreamingMarkdownDocument extends StatefulWidget {
  const StreamingMarkdownDocument({
    super.key,
    required this.source,
    required this.ranges,
    required this.blockBuilder,
    this.styleSheet,
    this.extensionSet,
    this.styleIdentity,
    this.selectable = true,
  });

  final String source;
  final List<StreamingTextRange> ranges;
  final Widget Function(BuildContext context, String source) blockBuilder;
  final MarkdownStyleSheet? styleSheet;
  final markdown.ExtensionSet? extensionSet;
  final Object? styleIdentity;
  final bool selectable;

  @override
  State<StreamingMarkdownDocument> createState() =>
      _StreamingMarkdownDocumentState();
}

class _StreamingMarkdownDocumentState extends State<StreamingMarkdownDocument> {
  String _parsedSource = '';
  List<_ParsedBlock> _blocks = const [];
  final Map<_BlockKey, Widget> _settledWidgets = <_BlockKey, Widget>{};
  final Map<_BlockKey, _ParsedBlock> _parsedBlocks =
      <_BlockKey, _ParsedBlock>{};

  // Glyph structure of the single active (growing) block. Its source changes
  // only when new content arrives, so this is recomputed once per content
  // update rather than once per animation frame. Only the per-frame opacity
  // mapping runs on top of it.
  String? _glyphSource;
  Object? _glyphStyleIdentity;
  List<_VisibleGlyph>? _glyphs;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(covariant StreamingMarkdownDocument oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.styleIdentity != oldWidget.styleIdentity) {
      _settledWidgets.clear();
      _glyphs = null;
      _glyphSource = null;
    }
    if (widget.source != _parsedSource) _parse();
  }

  void _parse() {
    _parsedSource = widget.source;
    final blocks = <_ParsedBlock>[];
    final separators = RegExp(r'\n[ \t]*\n').allMatches(widget.source).toList();
    final fences = _fencedRanges(widget.source);
    var start = 0;
    for (final separator in separators) {
      // An empty line in a code block is part of the code.
      if (fences.any(
        (fence) => separator.start > fence.start && separator.end <= fence.end,
      )) {
        continue;
      }
      if (separator.start > start) {
        blocks.add(_makeBlock(start, separator.start, complete: true));
      }
      start = separator.end;
    }
    if (start < widget.source.length || blocks.isEmpty) {
      blocks.add(_makeBlock(start, widget.source.length, complete: false));
    }
    _blocks = blocks;
    final validKeys = blocks
        .map((block) => _BlockKey(block.start, block.source))
        .toSet();
    _settledWidgets.removeWhere((key, _) => !validKeys.contains(key));
    _parsedBlocks.removeWhere((key, _) => !validKeys.contains(key));
  }

  static final _fence = RegExp(r'^ {0,3}(`{3,}(?!.*`)|~{3,})(.*)$');

  /// Where [source] has fenced code, from the opening fence to the end of the
  /// closing one. A fence still being written runs to the end.
  static List<({int start, int end})> _fencedRanges(String source) {
    if (!source.contains('```') && !source.contains('~~~')) return const [];
    final ranges = <({int start, int end})>[];
    String? open;
    var openedAt = 0;
    var offset = 0;
    for (final line in source.split('\n')) {
      final match = _fence.firstMatch(line);
      final marker = match?.group(1);
      if (open == null) {
        if (marker != null) {
          open = marker;
          openedAt = offset;
        }
      } else if (marker != null &&
          marker[0] == open[0] &&
          marker.length >= open.length &&
          match!.group(2)!.trim().isEmpty) {
        ranges.add((start: openedAt, end: offset + line.length));
        open = null;
      }
      offset += line.length + 1;
    }
    if (open != null) ranges.add((start: openedAt, end: source.length));
    return ranges;
  }

  _ParsedBlock _makeBlock(int start, int end, {required bool complete}) {
    final source = widget.source.substring(start, end);
    final key = _BlockKey(start, source);
    final cached = _parsedBlocks[key];
    if (cached != null && cached.complete == complete) {
      return cached;
    }
    // Quotes and ampersands stay as written, as MarkdownBody has them:
    // escaped, they would no longer be found in the source.
    final nodes = markdown.Document(
      extensionSet: widget.extensionSet,
      encodeHtml: false,
    ).parseLines(source.split('\n'));
    final block = _ParsedBlock(source, start, end, complete, nodes);
    _parsedBlocks[key] = block;
    return block;
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    _ParsedBlock? previousBlock;
    for (final block in _blocks) {
      if (children.isNotEmpty) {
        children.add(SizedBox(height: _blockGap(previousBlock, block)));
      }
      if (block.complete || !_canAnimate(block)) {
        children.add(
          _settledWidgets.putIfAbsent(
            _BlockKey(block.start, block.source),
            () => widget.blockBuilder(context, block.source),
          ),
        );
      } else {
        final span = _activeSpan(context, block);
        if (span == null) {
          children.add(widget.blockBuilder(context, block.source));
          continue;
        }
        final blockStyle = _blockTextStyle(context, block);
        // Match MarkdownBody's paragraph rendering exactly: a Text.rich whose
        // root span carries the block style, with no explicit StrutStyle.
        // Using RichText+StrutStyle here previously produced slightly different
        // line metrics than Text, which shifted the gap by a few pixels when a
        // block transitioned from active to settled.
        final rich = Text.rich(
          TextSpan(style: blockStyle, children: span.children),
          textScaler: widget.styleSheet?.textScaler,
          textAlign: TextAlign.start,
        );
        final padding = switch ((block.nodes.single as markdown.Element).tag) {
          'h1' => widget.styleSheet?.h1Padding,
          'h2' => widget.styleSheet?.h2Padding,
          'h3' => widget.styleSheet?.h3Padding,
          _ => widget.styleSheet?.pPadding,
        };
        Widget decorated = padding == null
            ? rich
            : Padding(padding: padding, child: rich);
        final tag = (block.nodes.single as markdown.Element).tag;
        if (tag == 'blockquote') {
          decorated = Container(
            padding: widget.styleSheet?.blockquotePadding,
            decoration: widget.styleSheet?.blockquoteDecoration,
            child: decorated,
          );
        } else if (tag == 'pre') {
          decorated = Container(
            padding: widget.styleSheet?.codeblockPadding,
            decoration: widget.styleSheet?.codeblockDecoration,
            child: decorated,
          );
        } else if (tag == 'ul' || tag == 'ol') {
          decorated = Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            child: decorated,
          );
        }
        children.add(
          widget.selectable ? SelectionArea(child: decorated) : decorated,
        );
      }
      previousBlock = block;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  double _blockGap(_ParsedBlock? previous, _ParsedBlock current) {
    // Match MarkdownBody exactly: it inserts a constant SizedBox of
    // styleSheet.blockSpacing between blocks, and MarkdownStyleSheet has no
    // default for that field — a custom sheet that omits it yields a null
    // height, i.e. no gap. Defaulting to 8 here previously introduced a gap
    // that the static render did not have.
    final defaultGap = widget.styleSheet?.blockSpacing ?? 0.0;
    if (previous == null) return 0;
    final previousTag = _rootTag(previous);
    final currentTag = _rootTag(current);
    // MarkdownBody collapses the paragraph spacing around a quote immediately
    // followed by a fenced code block by half the usual block gap.
    if (previousTag == 'blockquote' && currentTag == 'pre') {
      return defaultGap / 2;
    }
    return defaultGap;
  }

  String? _rootTag(_ParsedBlock block) =>
      block.nodes.length == 1 && block.nodes.single is markdown.Element
      ? (block.nodes.single as markdown.Element).tag
      : null;

  TextStyle _blockTextStyle(BuildContext context, _ParsedBlock block) =>
      switch (_rootTag(block)) {
        'h1' => widget.styleSheet?.h1,
        'h2' => widget.styleSheet?.h2,
        'h3' => widget.styleSheet?.h3,
        'blockquote' => widget.styleSheet?.blockquote,
        'pre' => widget.styleSheet?.code,
        _ => widget.styleSheet?.p,
      } ??
      DefaultTextStyle.of(context).style;

  bool _canAnimate(_ParsedBlock block) {
    if (block.nodes.length != 1 || block.nodes.single is! markdown.Element) {
      return false;
    }
    final tag = (block.nodes.single as markdown.Element).tag;
    return switch (tag) {
      'p' ||
      'h1' ||
      'h2' ||
      'h3' ||
      'blockquote' ||
      'pre' ||
      'ul' ||
      'ol' => true,
      _ => false,
    };
  }

  TextSpan? _activeSpan(BuildContext context, _ParsedBlock block) {
    final glyphs = _glyphsFor(context, block);
    if (glyphs == null) return null;
    return _glyphSpan(context, glyphs);
  }

  /// Returns the cached glyph structure of [block], rebuilding it only when
  /// the block source or the active style identity changes.
  List<_VisibleGlyph>? _glyphsFor(BuildContext context, _ParsedBlock block) {
    if (_glyphs != null &&
        _glyphSource == block.source &&
        _glyphStyleIdentity == widget.styleIdentity) {
      return _glyphs;
    }
    final glyphs = _buildGlyphs(context, block);
    _glyphSource = block.source;
    _glyphStyleIdentity = widget.styleIdentity;
    _glyphs = glyphs;
    return glyphs;
  }

  List<_VisibleGlyph>? _buildGlyphs(BuildContext context, _ParsedBlock block) {
    final root = block.nodes.single as markdown.Element;
    final base = _blockTextStyle(context, block);
    final glyphs = <_VisibleGlyph>[];
    var cursor = 0;
    var mappingFailed = false;
    var orderedIndex = int.tryParse(root.attributes['start'] ?? '') ?? 1;
    void visit(markdown.Node node, TextStyle style) {
      if (node is markdown.Text) {
        final text = node.text;
        final found = block.source.indexOf(text, cursor);
        if (found < 0) {
          mappingFailed = true;
          return;
        }
        final offset = found;
        for (var i = 0; i < text.length; i++) {
          // Outside code a line break in the source reads as a space, as in
          // MarkdownBody.
          final char = text[i] == '\n' && root.tag != 'pre' ? ' ' : text[i];
          glyphs.add(_VisibleGlyph(char, block.start + offset + i, style));
        }
        cursor = offset + text.length;
        return;
      }
      if (node is! markdown.Element) return;
      var next = style;
      switch (node.tag) {
        case 'li':
          if (glyphs.isNotEmpty) {
            glyphs.add(_VisibleGlyph('\n', -1, next));
          }
          final marker = root.tag == 'ol' ? '${orderedIndex++}. ' : '• ';
          glyphs.add(_VisibleGlyph(marker, -1, next));
        case 'strong':
          next = next.merge(widget.styleSheet?.strong);
        case 'em':
          next = next.merge(widget.styleSheet?.em);
        case 'code':
          next = next.merge(widget.styleSheet?.code);
        case 'a':
          next = next.merge(widget.styleSheet?.a);
        case 'br':
          glyphs.add(_VisibleGlyph('\n', -1, next));
      }
      for (final child in node.children ?? const <markdown.Node>[]) {
        visit(child, next);
      }
    }

    for (final child in root.children ?? const <markdown.Node>[]) {
      visit(child, base);
    }
    if (mappingFailed) return null;
    return glyphs;
  }

  TextSpan _glyphSpan(BuildContext context, List<_VisibleGlyph> glyphs) {
    final ranges = widget.ranges;
    final children = <InlineSpan>[];
    final buffer = StringBuffer();
    TextStyle? runStyle;
    var runOpacity = 1.0;
    var hasRun = false;
    var rangeIndex = 0;
    final defaultColor = DefaultTextStyle.of(context).style.color;

    void flush() {
      if (!hasRun) return;
      final color = runStyle?.color ?? defaultColor;
      children.add(
        TextSpan(
          text: buffer.toString(),
          style: color == null
              ? runStyle
              : _fadeStyle(runStyle!, color, runOpacity),
        ),
      );
      buffer.clear();
      hasRun = false;
    }

    for (final glyph in glyphs) {
      final offset = glyph.sourceOffset;
      // Ranges and glyphs are both in source order, so a single forward
      // cursor replaces a full range scan per glyph (O(n + r) not O(n * r)).
      while (rangeIndex < ranges.length && ranges[rangeIndex].end <= offset) {
        rangeIndex++;
      }
      final glyphOpacity =
          rangeIndex < ranges.length && offset >= ranges[rangeIndex].start
          ? ranges[rangeIndex].opacity
          : 1.0;
      if (hasRun && (runStyle != glyph.style || runOpacity != glyphOpacity)) {
        flush();
      }
      runStyle = glyph.style;
      runOpacity = glyphOpacity;
      hasRun = true;
      buffer.write(glyph.text);
    }
    flush();
    return TextSpan(children: children);
  }
}

class _ParsedBlock {
  const _ParsedBlock(
    this.source,
    this.start,
    this.end,
    this.complete,
    this.nodes,
  );
  final String source;
  final int start;
  final int end;
  final bool complete;
  final List<markdown.Node> nodes;
}

@immutable
class _BlockKey {
  const _BlockKey(this.start, this.source);
  final int start;
  final String source;

  @override
  bool operator ==(Object other) =>
      other is _BlockKey && other.start == start && other.source == source;

  @override
  int get hashCode => Object.hash(start, source);
}

TextStyle _fadeStyle(TextStyle style, Color color, double opacity) {
  final decorationColor = style.decorationColor;
  return style.copyWith(
    color: color.withValues(alpha: color.a * opacity),
    decorationColor: decorationColor?.withValues(
      alpha: decorationColor.a * opacity,
    ),
  );
}

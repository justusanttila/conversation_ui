import 'package:flutter/material.dart';

/// Displays streamed content with an independent fade per received block.
///
/// The widget receives content as a growing string. Rather than treating every
/// append as a separate block (which fragments a sentence across paragraphs
/// and produces odd line breaks), consecutive appends are merged into the
/// current block until a newline is reached. Each *block* then gets its own
/// fade animation, so a paragraph flows as one continuous piece of text that
/// fades in, and a new paragraph starts its own fade.
///
/// While [isStreaming] is true the blocks are rendered through [builder] (so
/// markdown formatting matches the final output) with their individual
/// opacities. Once streaming completes, [builder] renders the full content in
/// a single pass.
class StreamingContentFade extends StatefulWidget {
  final String content;
  final bool isStreaming;
  final Widget Function(BuildContext context, String content) builder;

  /// How long a single block takes to fade in.
  final Duration fadeDuration;

  /// Smoothing curve applied to every block's fade.
  final Curve curve;

  const StreamingContentFade({
    super.key,
    required this.content,
    required this.isStreaming,
    required this.builder,
    this.fadeDuration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOut,
  }) : assert(fadeDuration > Duration.zero);

  @override
  State<StreamingContentFade> createState() => _StreamingContentFadeState();
}

class _StreamingContentFadeState extends State<StreamingContentFade>
    with TickerProviderStateMixin {
  final List<_Chunk> _chunks = <_Chunk>[];
  String _content = '';

  @override
  void initState() {
    super.initState();
    _content = widget.content;
    if (widget.isStreaming && widget.content.isNotEmpty) {
      _appendDelta(widget.content);
    }
  }

  @override
  void didUpdateWidget(covariant StreamingContentFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fadeDuration != oldWidget.fadeDuration ||
        widget.curve != oldWidget.curve) {
      _reset();
    }
    if (widget.content != oldWidget.content) {
      if (widget.isStreaming) {
        if (widget.content.startsWith(_content)) {
          // Content grew: merge into the current block or start a new one.
          _appendDelta(widget.content.substring(_content.length));
        } else {
          // Content was replaced (retry/edit): fade the whole thing in again.
          _reset();
          _appendDelta(widget.content);
        }
      }
      _content = widget.content;
    }
    if (!widget.isStreaming && oldWidget.isStreaming) {
      // Streaming finished: drop the block animations; [build] hands off to
      // the builder for the final render.
      _reset();
    }
  }

  /// Appends a received delta, merging it into the current open block and
  /// splitting into new blocks only at newline boundaries.
  void _appendDelta(String delta) {
    if (delta.isEmpty) return;
    final segments = delta.split('\n');
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final hasMore = i < segments.length - 1;

      if (i == 0 && _chunks.isNotEmpty && !_chunks.last.closed) {
        // Continue the current open block so a sentence never fragments.
        _chunks.last.text += segment;
      } else if (segment.isNotEmpty) {
        _chunks.add(_createChunk(segment));
      }

      // A newline closes the current block; the following segment (if any)
      // begins a fresh one.
      if (hasMore && _chunks.isNotEmpty) {
        _chunks.last.closed = true;
      }
    }
  }

  _Chunk _createChunk(String text) {
    final controller = AnimationController(
      vsync: this,
      duration: widget.fadeDuration,
    );
    final opacity = CurvedAnimation(parent: controller, curve: widget.curve);
    controller.forward(from: 0);
    return _Chunk(text, controller, opacity);
  }

  void _reset() {
    for (final chunk in _chunks) {
      chunk.controller.dispose();
    }
    _chunks.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isStreaming || _chunks.isEmpty) {
      return widget.builder(context, widget.content);
    }

    // Each block is rendered through the same [builder] as the final content,
    // so streamed text matches the final markdown (headings, bold, code,
    // lists, etc.). Blocks stack vertically; each fades in via its own
    // composited FadeTransition.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final chunk in _chunks)
          FadeTransition(
            opacity: chunk.opacity,
            child: widget.builder(context, chunk.text),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }
}

/// A received block of text paired with its independent fade animation.
class _Chunk {
  String text;
  bool closed;
  final AnimationController controller;
  final Animation<double> opacity;

  _Chunk(this.text, this.controller, this.opacity, {this.closed = false});
}

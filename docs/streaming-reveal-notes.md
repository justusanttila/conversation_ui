# Streaming Reveal — Notes & Dead Ends

A working log of what we tried for the streaming text fade effect, why some
approaches failed, and what the fundamental constraints are. Written so the
reasoning can be revisited without re-deriving it from scratch.

---

## The goal

Streamed assistant text should fade in nicely. Specifically:

- Fade in **per received chunk/delta** (each new bit of text fades in
  independently, all with the same duration + curve, producing a soft
  "cumulative" fade).
- **Rows must wrap correctly** (same line breaks as the final, non-streaming
  render).
- **Markdown must render correctly** while streaming (bold, headings, code,
  lists, etc. — not raw `**`/`#` characters).
- Must not be laggy.

---

## The core constraint (the whole story in one paragraph)

A fade means *different parts of the text have different opacity at the same
instant*. But a single `Text`/`RichText` widget has **one shared opacity** — you
cannot say "this `Text` is 80% opaque for the first half and 100% for the second
half." So to fade only the newly-arrived text while keeping older text solid,
you must split the text into **separate widgets**, each with its own opacity.
And the moment you split into separate widgets, wrapping breaks, because the
paragraph is now N independent text runs instead of one contiguous run, and each
runs its own line-wrapping in isolation.

You can pick at most two of these three:

| | correct rows | per-delta fade | markdown |
|---|---|---|---|
| no fade (plain streaming) | ✅ | ❌ | ✅ |
| block-level fade (current) | ✅ | ~paragraph-level | ✅ |
| plain-text per-span alpha | ✅ | ✅ | ❌ (loses bold/headings/code) |
| glyph-mask fade | ✅ | ✅ | ✅ |

---

## Why "normal streaming" works without a fade

Normal streaming does exactly one thing each time new text arrives:

```dart
displayContent = fullAccumulatedString;   // keeps growing
MarkdownWidget(data: displayContent);      // ONE widget, the WHOLE string
```

There is only ever **one widget**, rendering the **entire** string. When the
next token arrives, that same single widget rebuilds with a slightly longer
string. Flutter lays out the whole paragraph as one contiguous run, so wrapping
is always correct.

The "token-sized chunks appearing" you see is **not** the UI splitting into
chunks — it's just the *string getting longer* over time. Each redraw is still
one whole, correctly-wrapped paragraph.

---

## Why a fade forces the split

Fade = per-chunk opacity. Per-chunk opacity is impossible in one widget. Multiple
widgets break shared wrapping. That's the whole tension. It is **structural**,
not incidental — normal streaming and fading are not "the same thing with a
fade bolted on."

---

## What we tried, in order

### 1. Character-column / row-major clip (original)

Estimated where lines wrap using `width / estimatedCharacterWidth`, then clipped
per-row with a vertical edge, plus a feather.

**Why it failed:** glyphs are not uniform width, so the wrap estimate was wrong,
and the active row got sliced vertically ("wonky", "splits a row vertically").

### 2. Vertical top-to-bottom reveal

Clipped to `size.height * progress` with a bottom feather.

**Why it failed:** revealed text top-to-bottom instead of left-to-right; not the
desired reading order.

### 3. Horizontal mask (`BlendMode.dstIn` gradient)

Painted the full child inside a `saveLayer` and applied a left-to-right gradient
mask.

**Why it failed:** the mask is constant vertically, so it fades *every* row's
left edge at once — producing "the whole right side is a weird pulsing feather"
instead of text revealing in reading order.

### 4. Substring typewriter

Passed only the revealed substring (`revealedContent`) to the builder, so the
text grew character-by-character and wrapped naturally.

**Why it failed:** rebuilt markdown on every animation frame (the substring
changed every ~16ms tick), so it was "very laggy" at ~500 words.

### 5. Per-token fade (word tokenization)

Tokenized into words, gave each word its own `AnimationController`/`FadeTransition`.

**Why it didn't stick:** two problems:
- `_tokenize` was re-doing work — but the stream already delivers deltas; the
  word-split wasn't actually "tokens."
- Rendered as plain text, so markdown formatting was lost while streaming.

### 6. Per-delta fade via `AnimatedBuilder` + alpha `TextSpan`

Faded each append delta by rebuilding a `Text.rich` with per-span alpha on every
frame.

**Why it failed:** `Listenable.merge(...)` + `AnimatedBuilder` rebuilt the whole
paragraph (all ~N spans) and re-laid-out text **every animation frame** (60/s).
That was the lag.

### 7. Per-delta fade via `WidgetSpan` + `FadeTransition`

Each delta became a `WidgetSpan` wrapping a `FadeTransition` (repaint-only,
composited), inside one `Text.rich`.

**Why it failed:** `WidgetSpan`s are unbreakable and each laid out independently,
so line splits landed "in very weird positions." Also still didn't match markdown.

### 8. Per-block markdown fade (current)

Render each delta through the *same markdown builder*, stacked in a `Column`,
each wrapped in its own `FadeTransition`. Merge consecutive appends into the
current block until a newline so a sentence never fragments.

**Status:** works. Correct rows, markdown matches, cheap compositing. Trade-off:
fade granularity is block/paragraph-level, not per-delta.

---

## The repainter idea (why it can't do the fade)

The question: *"If the repainter can tell what's new vs existing and make
instant changes, why can't it fade?"*

Short answer: **the repainter doesn't know "old vs new" at all, and it is
deliberately stateless.**

What actually happens on a content change:

1. The widget rebuilds with the **new full string** (the old string is gone — the
   widget's `data` field was overwritten).
2. The text render object is told "your text changed."
3. It re-lays-out the **whole new paragraph** and marks its paint layer dirty.
4. The compositor re-rasterizes the dirty region with the **current** state.

At no point does anything hold both "old glyphs" and "new glyphs" side by side.
The "dirty region" means "this rectangle needs redrawing," not "these 5 pixels
are new."

A fade needs **temporal continuity** — "this glyph exists at time T, interpolate
its opacity 0→1 over 200ms." The paint pipeline is stateless in exactly the way
you'd need it not to be:

- It knows the **final** state (full string).
- It does **not** know the previous frame's state.
- It has **no** notion of *when* a glyph appeared.

"Instant changes work" because drawing the final state needs zero history. A
fade *by definition* needs history — a transition needs both endpoints plus a
clock.

Even if you could diff old-vs-new pixels, you'd hit a harder wall: **glyph
identity doesn't survive text changes.** When `"The quick brown"` becomes
`"The quick brown fox"`, the renderer has no stable handle on "the word `brown`"
— it's just glyph indices in a re-laid-out paragraph, and `brown` may even have
moved (wrapped differently). So "fade the new part" isn't a pixel-region you can
compute from paint state; you'd have to *measure* where the new chars landed.

**The repainter is a renderer, not an animator.** It can say "region X is stale,
redraw it" but not "region X is new, fade it" — "new" requires comparing across
time, which the paint layer deliberately doesn't do (that's what makes it fast).

---

## Layout vs. paint (the "whole page" misconception)

Two separate passes, scoped differently:

- **Paint** *is* scoped. Flutter caches per-layer and only repaints subtrees whose
  content changed (`RepaintBoundary` isolates further). The whole chat page is
  **not** re-rasterized per chunk — only the affected message's layer is dirtied.

- **Layout** is *not* scoped the way you'd hope. When the markdown string changes,
  `MarkdownBody` produces a new tree and Flutter runs **layout over the message's
  whole subtree**. Text wrapping is not incremental: changing one char can re-wrap
  every subsequent line, because "does this word fit" depends on everything before it.

So the expensive part is **not paint** — it's **markdown re-parse + layout**, both
O(total content) per chunk.

---

## Markdown has no incremental mode

Every time the `data` string changes, `MarkdownBody`:

1. Re-parses the **entire** source into an AST.
2. Builds a widget for **every** block.
3. Flutter reconciles the whole tree.

So each chunk = full re-parse + full tree rebuild, fade or not. The fade adds
essentially nothing; the re-parse already dominates. This scales with **total
content length**, not chunk size.

If re-parse is the real bottleneck, the fix is orthogonal: only run markdown once
(when streaming completes) and render plain text while streaming — but that's the
"no markdown while streaming" trade-off again.

---

## The only way to get all three (per-delta + correct rows + markdown)

**Glyph-mask fade:** render the full markdown **once** (rows always correct),
then measure the glyph boxes for the newly-appended character range via
`RenderParagraph` (`getBoxesForSelection` / `computeLineMetrics`), and paint a
fade over just those rectangles in a custom `RenderObject`.

Cost: line-metric + glyph-box math runs on the **UI thread every frame**, and
boxes shift as new text re-wraps earlier lines, so geometry is re-derived
constantly. More CPU than the block fade, more complex (~150-250 lines).

---

## Cost comparison

| operation | cost | when |
|---|---|---|
| markdown re-parse | CPU, O(total length) | every chunk (fade-independent) |
| text re-layout | CPU | every chunk, changed blocks |
| block fade (`FadeTransition`) | ~free, GPU compositing | every frame during fade |
| glyph-mask geometry | CPU every frame | every frame during fade |

**Block fade is the cheapest correct option.** The glyph mask spends CPU to buy
back fade *granularity* that is likely invisible at large coalesced chunk sizes.

---

## Open question / next lever

Is the remaining lag dominated by re-parse, layout, or something per-frame (e.g.
the whole conversation list rebuilding, images, or a scroll listener doing O(N)
work)? Determining this first would tell us whether to:

1. Throttle/coalesce differently in `generation_notifier`.
2. Defer markdown parsing until streaming completes.
3. Profile the list/scrolling separately.

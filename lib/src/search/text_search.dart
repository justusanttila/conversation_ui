import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// One text a search looks in, such as a chat message or a paragraph.
@immutable
class SearchableText {
  const SearchableText(this.id, this.text);

  /// Names the text's row, and so the `TextMatchHighlight` that draws it.
  final Object id;

  /// The text as the reader sees it, without its Markdown
  /// ([SearchPattern.plainMarkdown]).
  final String text;
}

/// One place the words searched for were found.
@immutable
class TextMatch {
  const TextMatch({
    required this.id,
    required this.textIndex,
    required this.start,
    required this.ordinal,
  });

  final Object id;

  /// Which text it is in, and where in that text.
  final int textIndex;
  final int start;

  /// Which of its text's matches it is, from 0. The text is drawn without
  /// its Markdown, so a match is found again on the screen by counting.
  final int ordinal;
}

/// Turns what a reader types into what is looked for.
abstract final class SearchPattern {
  /// Quote marks and dashes a keyboard gives one way and a story writes
  /// another.
  static const _alike = ["'’‘ʼ", '"“”„«»', '-‐‑–—'];

  /// Matches [query] in any case, with straight and curly quotes and the
  /// kinds of dash alike, and a space in it matching a line break too. Null
  /// when there is nothing to look for.
  static RegExp? of(String query) {
    final words = query.trim();
    if (words.isEmpty) return null;
    final pattern = StringBuffer();
    var inSpace = false;
    for (final rune in words.runes) {
      final char = String.fromCharCode(rune);
      if (char.trim().isEmpty) {
        // One line break at most: an empty line ends a paragraph, and a
        // phrase isn't drawn across two.
        if (!inSpace) pattern.write(r'(?:[^\S\n]+\n?|\n)[^\S\n]*');
        inSpace = true;
        continue;
      }
      inSpace = false;
      final alike = _alike.where((set) => set.contains(char)).firstOrNull;
      pattern.write(
        alike == null
            ? RegExp.escape(char)
            : '(?:${alike.split('').map(RegExp.escape).join('|')})',
      );
    }
    return RegExp(pattern.toString(), caseSensitive: false, unicode: true);
  }

  static final _picture = RegExp(
    r'!\[[^\]]*\]\([^)]*\)|<img\b[^>]*>',
    caseSensitive: false,
  );
  static final _link = RegExp(r'\[([^\]\n]*)\]\([^)\n]*\)');
  static final _lineMark = RegExp(
    r'^ {0,3}(?:#{1,6} +|(?:> ?)+)',
    multiLine: true,
  );
  static final _emphasis = RegExp(
    r'\*+(?=\S)|(?<=\S)\*+|`+|(?<!\w)_+(?=\S)|(?<=\S)_+(?!\w)',
  );

  /// [markdown] without the marks a reader doesn't see: emphasis, headings,
  /// quotes, pictures and the addresses of links.
  static String plainMarkdown(String markdown) => markdown
      .replaceAll(_picture, '')
      .replaceAllMapped(_link, (m) => m[1]!)
      .replaceAll(_lineMark, '')
      .replaceAll(_emphasis, '');
}

/// A text on the screen that can bring one of its matches into view.
abstract interface class SearchTarget {
  /// Whether any of it is on the screen.
  bool get isOnScreen;

  /// Scrolls so that match [ordinal] can be read, gliding there when
  /// [animated].
  void reveal(int ordinal, {required bool animated});
}

/// Finds words in a transcript or a book and steps through the places.
///
/// The app hands it the texts in reading order ([setTexts]) and says how to
/// bring a row that isn't on the screen there ([onShowText]). Each row draws
/// its own matches with a `TextMatchHighlight`, and `TextSearchBar` is the
/// field with its count and arrows.
class TextSearchController extends ChangeNotifier {
  TextSearchController({this.onShowText, this.readersPlace});

  /// Scrolls to the row of the text with this id. The match is brought into
  /// view from there once the row is built.
  ///
  /// An app that shows a page at a time instead of a list has no
  /// `TextMatchHighlight`s to scroll to: it opens the page holding [current]
  /// here, and gives [readersPlace].
  Future<void> Function(Object id)? onShowText;

  /// Says where the reader is, as a text's id and an offset into it, for an
  /// app that shows pages. Without it, the place is taken from the rows on
  /// the screen.
  (Object, int)? Function()? readersPlace;

  List<SearchableText> _texts = const [];
  List<TextMatch> _matches = const [];
  Map<Object, int> _firstMatchOf = const {};
  final Map<Object, SearchTarget> _targets = {};
  String _query = '';
  RegExp? _pattern;
  int _current = -1;
  bool _isOpen = false;
  bool _disposed = false;
  int _showing = 0;

  bool get isOpen => _isOpen;
  String get query => _query;

  /// What is looked for, or null while the search is shut or empty.
  RegExp? get pattern => _isOpen ? _pattern : null;

  List<TextMatch> get matches => _matches;

  /// The index of the match the reader is at, or -1 without any.
  int get currentIndex => _current;

  TextMatch? get current => _current < 0 ? null : _matches[_current];

  /// Which of the matches in text [id] is the current one, or null when it
  /// is in another text.
  int? currentOrdinalIn(Object id) {
    final match = current;
    return match != null && match.id == id ? match.ordinal : null;
  }

  /// Opens the search on [texts]. The words of the last one are still there
  /// to be searched for again or typed over.
  void open(List<SearchableText> texts) {
    _isOpen = true;
    _texts = texts;
    final anchor = _readersPlace();
    _find();
    _moveTo(anchor);
    notifyListeners();
  }

  void close() {
    if (!_isOpen) return;
    _isOpen = false;
    _showing++;
    _texts = const [];
    _matches = const [];
    _firstMatchOf = const {};
    _current = -1;
    notifyListeners();
  }

  /// The texts changed, such as by a new message. The reader stays at the
  /// match they were at, or the next one when it is gone, and nothing
  /// scrolls.
  void setTexts(List<SearchableText> texts) {
    if (!_isOpen) return;
    final was = current;
    _texts = texts;
    _find();
    final at = was == null ? -1 : texts.indexWhere((text) => text.id == was.id);
    _moveTo(
      was == null
          ? _readersPlace()
          : (at < 0 ? was.textIndex : at, at < 0 ? 0 : was.start),
    );
    notifyListeners();
  }

  /// Looks for [query] and goes to the match nearest where the reader is:
  /// the first from the top of the screen on, or the last before it.
  void search(String query) {
    if (query == _query) return;
    final anchor = _readersPlace();
    _query = query;
    _pattern = SearchPattern.of(query);
    _find();
    _moveTo(anchor);
    notifyListeners();
    unawaited(_show());
  }

  void next() => _step(1);

  void previous() => _step(-1);

  void _step(int by) {
    if (_matches.isEmpty) return;
    _current = (_current + by) % _matches.length;
    notifyListeners();
    unawaited(_show());
  }

  void _find() {
    final pattern = _isOpen ? _pattern : null;
    final found = <TextMatch>[];
    final first = <Object, int>{};
    if (pattern != null) {
      for (var index = 0; index < _texts.length; index++) {
        final text = _texts[index];
        var ordinal = 0;
        for (final match in pattern.allMatches(text.text)) {
          if (ordinal == 0) first[text.id] = found.length;
          found.add(
            TextMatch(
              id: text.id,
              textIndex: index,
              start: match.start,
              ordinal: ordinal++,
            ),
          );
        }
      }
    }
    _matches = found;
    _firstMatchOf = first;
    _current = -1;
  }

  /// Whether text [id] has any matches, so a row without them has nothing to
  /// look for when it draws.
  bool hasMatchesIn(Object id) => _firstMatchOf.containsKey(id);

  /// The current match while it is on the screen, so that typing on doesn't
  /// move away from it, or the topmost text that is.
  (int, int)? _readersPlace() {
    if (readersPlace case final readersPlace?) {
      final place = readersPlace();
      if (place == null) return null;
      final (id, start) = place;
      final index = _texts.indexWhere((text) => text.id == id);
      return index < 0 ? null : (index, start);
    }
    final match = current;
    if (match != null && (_targets[match.id]?.isOnScreen ?? false)) {
      return (match.textIndex, match.start);
    }
    for (var index = 0; index < _texts.length; index++) {
      if (_targets[_texts[index].id]?.isOnScreen ?? false) return (index, 0);
    }
    return null;
  }

  void _moveTo((int, int)? anchor) {
    if (_matches.isEmpty) {
      _current = -1;
      return;
    }
    if (anchor == null) {
      _current = 0;
      return;
    }
    final (textIndex, start) = anchor;
    final at = _matches.indexWhere(
      (match) =>
          match.textIndex > textIndex ||
          (match.textIndex == textIndex && match.start >= start),
    );
    _current = at < 0 ? _matches.length - 1 : at;
  }

  /// Brings the current match into view, first scrolling to its row when
  /// that isn't built. A later call takes over from an earlier one.
  Future<void> _show() async {
    final turn = ++_showing;
    bool stale() => _disposed || turn != _showing;
    final match = current;
    if (match == null) return;
    await SchedulerBinding.instance.endOfFrame;
    if (stale()) return;
    final target = _targets[match.id];
    if (target != null) {
      target.reveal(match.ordinal, animated: true);
      return;
    }
    await onShowText?.call(match.id);
    if (readersPlace != null) return;
    // The row is built in the frame after the scroll, or a few later when
    // the list first has to measure its way there.
    for (var frame = 0; frame < 10; frame++) {
      await SchedulerBinding.instance.endOfFrame;
      if (stale()) return;
      final built = _targets[match.id];
      if (built == null) continue;
      built.reveal(match.ordinal, animated: false);
      return;
    }
  }

  void attach(Object id, SearchTarget target) => _targets[id] = target;

  /// Forgets [target], unless another row has since taken over the text.
  void detach(Object id, SearchTarget target) {
    if (identical(_targets[id], target)) _targets.remove(id);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<String> found(String query, String text) => [
    for (final match in SearchPattern.of(query)!.allMatches(text)) match[0]!,
  ];

  group('SearchPattern', () {
    test('finds words in any case, with special characters as they are', () {
      expect(found('LAMP', 'A lamp. Lamplight.'), ['lamp', 'Lamp']);
      expect(found('what?', 'What? whatx'), ['What?']);
      expect(found('äiti', 'Äiti tuli'), ['Äiti']);
      expect(found('灯台', '古い灯台の灯'), ['灯台']);
    });

    test('straight quotes and hyphens find the typographic ones', () {
      expect(found("don't", 'I don’t. I don\'t.'), ['don’t', "don't"]);
      expect(found('"no"', '“No”'), ['“No”']);
      expect(found('half-lit', 'half‑lit'), ['half‑lit']);
    });

    test('a space matches a line break but not a new paragraph', () {
      expect(found('old lamp', 'old\nlamp, old  lamp, old\n\nlamp'), [
        'old\nlamp',
        'old  lamp',
      ]);
    });

    test('only spaces is nothing to look for', () {
      expect(SearchPattern.of('  '), isNull);
    });

    test('plainMarkdown leaves what the reader sees', () {
      expect(
        SearchPattern.plainMarkdown(
          '# The *old* lamp\n> **Un**lit [here](https://a.b/lamp)\n'
          '![lamp](x.png)2 * 3 snake_case _soft_',
        ),
        'The old lamp\nUnlit here\n2 * 3 snake_case soft',
      );
    });
  });

  group('TextSearchController', () {
    const texts = [
      SearchableText('a', 'lamp and lamp'),
      SearchableText('b', 'nothing'),
      SearchableText('c', 'a lamp'),
    ];

    testWidgets('starts from the place an app showing pages gives', (
      tester,
    ) async {
      final shown = <Object>[];
      final search = TextSearchController(readersPlace: () => ('a', 1));
      search
        ..onShowText = ((id) async => shown.add((id, search.current!.start)))
        ..open(texts)
        ..search('lamp');
      expect(search.current?.start, 9);
      await tester.pump();
      expect(shown, [('a', 9)]);
      search.next();
      await tester.pump();
      expect(shown.last, ('c', 2));
    });

    test('steps through every match and round again', () {
      final search = TextSearchController()
        ..open(texts)
        ..search('lamp');
      expect(search.matches, hasLength(3));
      expect(search.currentIndex, 0);
      expect(search.currentOrdinalIn('a'), 0);
      search.next();
      expect(search.currentOrdinalIn('a'), 1);
      search.next();
      expect(search.currentOrdinalIn('a'), isNull);
      expect(search.currentOrdinalIn('c'), 0);
      search.next();
      expect(search.currentIndex, 0);
      search.previous();
      expect(search.currentIndex, 2);
    });

    test('starts from where the reader is', () {
      final search = TextSearchController()
        ..attach('b', _Shown())
        ..open(texts)
        ..search('lamp');
      expect(search.current!.id, 'c');
    });

    test('goes back to the last match when none follows the reader', () {
      final search = TextSearchController()
        ..attach('c', _Shown())
        ..open(texts)
        ..search('and');
      expect(search.current!.id, 'a');
    });

    test('stays at its match when texts are added before and after', () {
      final search = TextSearchController()
        ..open(texts)
        ..search('lamp')
        ..next()
        ..setTexts([
          const SearchableText('new', 'lamp'),
          ...texts,
          const SearchableText('last', 'lamp'),
        ]);
      expect(search.matches, hasLength(5));
      expect(search.currentOrdinalIn('a'), 1);
    });

    test('shut, it finds nothing, and opens again on the last words', () {
      final search = TextSearchController()
        ..open(texts)
        ..search('lamp')
        ..close();
      expect(search.pattern, isNull);
      expect(search.matches, isEmpty);
      search.open(texts);
      expect(search.query, 'lamp');
      expect(search.matches, hasLength(3));
    });
  });
}

class _Shown implements SearchTarget {
  @override
  bool get isOnScreen => true;

  @override
  void reveal(int ordinal, {required bool animated}) {}
}

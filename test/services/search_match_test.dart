import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/discovery/search_match.dart';

List<String> search(String query, List<String> titles) =>
    goodMatches(query, titles, (title) => title);

bool matches(String query, String title) => search(query, [title]).isNotEmpty;

void main() {
  test('keeps the searched title and drops what shares a word or nothing', () {
    expect(
      search('mr zombie', [
        'My Mr. Right Is a Zombie',
        'Mr. Zombie',
        'Mr. Y & Mr. J',
        'Zombieland Saga Gaiden: The First Zombie',
        'MÄR Omega',
        'Watashi no Oyome-kun',
        'Tianqi Yubao',
        'Mr. Kim Strikes It Rich with Auto-Hunting',
        "Mr. Tiger's Snacks",
        'Mr. Delivery Knight',
        'Zombie-Loan',
        'Ore no Vaccine dake ga Zombie-ka shita Sekai',
        'One Piece',
        'Mr Zombie',
      ]),
      ['Mr. Zombie', 'Mr Zombie', 'My Mr. Right Is a Zombie'],
    );
  });

  test('puts the title itself first, then those holding it in one piece', () {
    expect(
      search('one piece', [
        'A Piece of One Dream',
        'One Piece: Party',
        'One Piece',
        'One Piece (Official Colored)',
      ]),
      [
        'One Piece',
        'One Piece: Party',
        'One Piece (Official Colored)',
        'A Piece of One Dream',
      ],
    );
  });

  test('spelling, spaces, punctuation, accents and small words', () {
    for (final (query, title) in [
      ('rezero', 'Re:Zero kara Hajimeru Isekai Seikatsu'),
      ('re zero', 'Re:ZERO'),
      ('spider man', 'Spider-Man'),
      ('spiderman', 'Spider-Man'),
      ('spider man', 'Spiderman'),
      ("who's mr", 'Who’s Mr. Right?'),
      ('whos mr', "Who's Mr. Right?"),
      ('pokemon', 'Pokémon Adventures'),
      ('mar omega', 'MÄR Omega'),
      ('ＯＮＥ', 'One Piece'),
      ('spy and family', 'SPY×FAMILY'),
      ('spy x family', 'SPY×FAMILY'),
      ('spy family', 'SPY x FAMILY'),
      ('fullmetal alchemist', 'Full Metal Alchemist'),
      ('fulmetal alchemist', 'Fullmetal Alchemist'),
      ('jujustu kaisen', 'Jujutsu Kaisen'),
      ('the tutorial is too hard', 'Tutorial Is Too Hard'),
      ('mr zombies', 'Mr. Zombie'),
      ('one pie', 'One Piece'),
      ('komi san', 'Komi-san wa Komyushou desu'),
    ]) {
      expect(matches(query, title), isTrue, reason: '$query / $title');
    }
  });

  test('other scripts', () {
    expect(matches('古見', '古見さんは、コミュ症です。'), isTrue);
    expect(matches('コミュ症', '古見さんは、コミュ症です。'), isTrue);
    expect(matches('ゾンビ', '古見さんは、コミュ症です。'), isFalse);
    expect(matches('나 혼자만', '나 혼자만 레벨업'), isTrue);
    expect(matches('Ван Пис', 'ван-пис'), isTrue);
    // The same series under a name the source does not give.
    expect(matches('mr zombie', '江思先生'), isFalse);
  });

  test('numbers and short words are exact', () {
    expect(matches('area 10000', 'Area 10001'), isFalse);
    expect(matches('20', '20th Century Boys'), isFalse);
    expect(matches('mr', 'Mrs. Sato'), isFalse);
    expect(matches('mr', 'Mr. Zombie'), isTrue);
  });

  test('a search that names no title is left alone', () {
    for (final query in ['!!!', 'id:123', 'https://example.test/manga/1']) {
      expect(search(query, ['One Piece', 'B']), ['One Piece', 'B']);
    }
    expect(goodMatches<String?>('x', [null], (title) => title), isEmpty);
  });
}

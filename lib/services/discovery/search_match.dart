/// Which results of a source's search carry the searched title.
///
/// Many sites match any single word, or a title the app never gets to see:
/// "mr zombie" brings "Mr. Tiger's Snacks" from one and "One Piece" from
/// another. The app only gets the name each source lists, so that is what is
/// compared.
library;

/// The entries of [results] whose name matches [query], the closest first.
///
/// Entries that match equally well keep the source's own order.
List<T> goodMatches<T>(
  String query,
  Iterable<T> results,
  String? Function(T) nameOf,
) {
  // An address or id says nothing about the title it leads to.
  if (_addressQuery.hasMatch(query)) return results.toList();
  final wanted = _Words(query);
  if (wanted.all.isEmpty) return results.toList();

  final ranked = <List<T>>[[], [], []];
  for (final result in results) {
    final rank = _rank(wanted, _Words(nameOf(result) ?? ''));
    if (rank != null) ranked[rank].add(result);
  }
  return [for (final group in ranked) ...group];
}

final _addressQuery = RegExp(r'^\s*(https?://|id:)', caseSensitive: false);

/// 0 for the title itself, 1 for a title holding it in one piece, 2 for one
/// holding each of its words somewhere, null for anything else.
int? _rank(_Words query, _Words title) {
  if (title.all.isEmpty) return null;
  if (query.joined == title.joined) return 0;
  if (title.holds(query.joined)) return 1;
  final left = [...title.all];
  for (final word in query.meaningful) {
    final at = left.indexWhere((other) => _sameWord(word, other));
    if (at < 0) return null;
    // "Mr. Mr. Zombie" needs the word twice.
    left.removeAt(at);
  }
  return 2;
}

class _Words {
  _Words(String text) : all = _split(text);

  final List<String> all;

  late final String joined = all.join();

  /// Without the small words people leave out, unless there are no others.
  late final List<String> meaningful = () {
    final kept = all.where((word) => !_smallWords.contains(word)).toList();
    return kept.isEmpty ? all : kept;
  }();

  /// Whether [text] is in here in one piece, however it is spaced. It has to
  /// start where a word starts, except in scripts written without spaces.
  bool holds(String text) {
    if (_unspaced.hasMatch(text)) return joined.contains(text);
    // Short ones would match the start of any longer word.
    if (text.length < 3) return false;
    var start = 0;
    for (final word in all) {
      if (joined.startsWith(text, start)) return true;
      start += word.length;
    }
    return false;
  }

  static const _smallWords = {'a', 'an', 'the', 'and', 'of', 'to', 'in', 'x'};

  static final _unspaced = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}]',
    unicode: true,
  );
}

bool _sameWord(String wanted, String word) {
  if (wanted == word) return true;
  if (wanted.length >= 3 && word.startsWith(wanted)) return true;
  // One slip in a longer word, two in a very long one. Never in a number:
  // part 1999 is not part 1998.
  if (wanted.length < 5 || wanted.contains(RegExp(r'\d'))) return false;
  return _withinEdits(wanted, word, wanted.length >= 9 ? 2 : 1);
}

/// Whether [a] becomes [b] with at most [limit] letters added, dropped,
/// replaced or swapped with the next one.
bool _withinEdits(String a, String b, int limit) {
  if ((a.length - b.length).abs() > limit) return false;
  var beforeLast = <int>[];
  var last = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final row = [i];
    for (var j = 1; j <= b.length; j++) {
      var cost = last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      if (last[j] + 1 < cost) cost = last[j] + 1;
      if (row[j - 1] + 1 < cost) cost = row[j - 1] + 1;
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1] &&
          beforeLast[j - 2] + 1 < cost) {
        cost = beforeLast[j - 2] + 1;
      }
      row.add(cost);
    }
    beforeLast = last;
    last = row;
  }
  return last.last <= limit;
}

/// The words of [text], in lower case, without accents and punctuation.
List<String> _split(String text) {
  final plain = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    // Full-width letters and digits, as Japanese titles use.
    final char = String.fromCharCode(
      rune >= 0xFF01 && rune <= 0xFF5E ? rune - 0xFEE0 : rune,
    ).toLowerCase();
    plain.write(_plainLetters[char] ?? char);
  }
  return plain
      .toString()
      .replaceAll('&', ' and ')
      .replaceAll('×', ' x ')
      // "Who's" and "Whos" are one word; so are accents written apart.
      .replaceAll(RegExp('[\'’‘`´\u0300-\u036f]'), '')
      .split(RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true))
      .where((word) => word.isNotEmpty)
      .toList();
}

final _plainLetters = {
  for (final MapEntry(key: plain, value: accented) in const {
    'a': 'àáâãäåāăąǎạảấầẩẫậắằẳẵặ',
    'c': 'çćĉċč',
    'd': 'ďđ',
    'e': 'èéêëēĕėęěẹẻẽếềểễệ',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐỉị',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏőơǒọỏốồổỗộớờởỡợ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűųưǔụủứừửữự',
    'w': 'ŵ',
    'y': 'ýÿŷỳỵỷỹ',
    'z': 'źżž',
    'ae': 'æ',
    'oe': 'œ',
    'ss': 'ß',
  }.entries)
    for (final char in accented.split('')) char: plain,
};

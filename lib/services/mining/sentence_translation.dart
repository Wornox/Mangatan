import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mangayomi/src/rust/api/hoshidicts.dart';

/// Translates whole sentences with Google Translate's public web endpoint,
/// which needs no account or key.
class SentenceTranslator {
  SentenceTranslator({this._client});

  final http.Client? _client;

  static final _endpoint = Uri.https(
    'translate.googleapis.com',
    '/translate_a/single',
  );
  static const _timeout = Duration(seconds: 15);

  /// [text], written in [from], in the language [to]. Throws when there is no
  /// answer or none that can be read.
  Future<String> translate(
    String text, {
    required String from,
    String to = 'en',
  }) async {
    final client = _client ?? http.Client();
    try {
      final response = await client
          .post(
            _endpoint.replace(
              queryParameters: {
                'client': 'gtx',
                'sl': from,
                'tl': to,
                'dt': 't',
              },
            ),
            body: {'q': text},
          )
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', _endpoint);
      }
      return _parse(utf8.decode(response.bodyBytes));
    } finally {
      if (_client == null) client.close();
    }
  }

  /// The answer is a list whose first item lists the sentences, each as
  /// `[translation, original, ...]`.
  static String _parse(String body) {
    final decoded = jsonDecode(body);
    if (decoded case [final List<dynamic> sentences, ...]) {
      final text = [
        for (final sentence in sentences)
          if (sentence case [final String translated, ...]) translated,
      ].join().trim();
      if (text.isNotEmpty) return text;
    }
    throw const FormatException('No translation in the answer');
  }
}

final _kana = RegExp(r'[ぁ-ゖァ-ヺ]');
final _nonLatinLetter = RegExp(r'(?!\p{Script=Latin})\p{L}', unicode: true);

/// The language to translate [sentence] from, or null when it is English
/// already.
///
/// The text decides before [profileLanguage]: a Japanese book from a source
/// marked as English is read with an English profile.
String? sentenceSourceLanguage(String sentence, String profileLanguage) {
  if (_kana.hasMatch(sentence)) return 'ja';
  final profile = profileLanguage.trim().toLowerCase();
  final base = profile.split(RegExp('[-_]')).first;
  if (base.isEmpty) return 'auto';
  // Latin text under a Japanese profile is not Japanese: let Google decide.
  if (const {'ja', 'zh', 'ko'}.contains(base) &&
      !_nonLatinLetter.hasMatch(sentence)) {
    return 'auto';
  }
  if (base != 'en') return profile;
  return _nonLatinLetter.hasMatch(sentence) ? 'auto' : null;
}

/// One word of a sentence, as the dictionary explains it.
class SentenceWord {
  const SentenceWord({
    required this.surface,
    required this.expression,
    required this.reading,
    required this.wordTypes,
    required this.forms,
    required this.meanings,
  });

  /// The word as the sentence writes it, such as 食べた.
  final String surface;

  /// Its dictionary form, such as 食べる.
  final String expression;
  final String reading;

  /// What kind of word it is, such as "particle".
  final List<String> wordTypes;

  /// How the sentence changed the dictionary form, such as "past".
  final List<String> forms;

  /// Its first few senses.
  final List<String> meanings;
}

typedef SentenceLookup = Future<List<HoshiLookupResult>> Function(String text);

/// How many results [breakDownSentence] should be given to choose from.
const sentenceLookupMaxResults = 16;

const _maxMeanings = 3;
const _maxGlossesPerMeaning = 4;

/// Splits [sentence] into the words [lookup] knows, taking the longest one at
/// each position. Text no dictionary has is left out.
Future<List<SentenceWord>> breakDownSentence(
  String sentence,
  SentenceLookup lookup,
) async {
  final words = <SentenceWord>[];
  var start = 0;
  while (start < sentence.length) {
    final rest = sentence.substring(start);
    final first = String.fromCharCode(rest.runes.first);
    if (_notAWord.hasMatch(first) || first == 'ー') {
      start += first.length;
      continue;
    }
    // A lookup must not run on past the punctuation that ends the phrase.
    final phrase = rest.split(_notAWord).first;
    final best = _bestMatch(await lookup(phrase), phrase);
    if (best == null) {
      start += first.length;
      continue;
    }
    words.add(_explain(best));
    start += best.matched.length;
  }
  return words;
}

/// Punctuation, symbols and spaces.
final _notAWord = RegExp(r'[\s\p{P}\p{S}]', unicode: true);

final _katakana = RegExp(r'^[ァ-ヺー]+$');
final _hiragana = RegExp(r'[ぁ-ゖ]');

/// Words that share their spelling or sound with many others the dictionary
/// ranks as high, and the spelling or reading that is nearly always meant.
const _usualWord = {
  'こと': '事',
  'もの': '物',
  'とき': '時',
  'ところ': '所',
  '私': 'わたし',
  '人': 'ひと',
};

/// The longest match, and of those the one the dictionary ranks highest.
HoshiLookupResult? _bestMatch(List<HoshiLookupResult> results, String phrase) {
  HoshiLookupResult? best;
  var bestRank = (0, 0);
  for (final result in results) {
    final length = result.matched.length;
    if (length == 0 || length > phrase.length) continue;
    final term = result.term;
    // もいい is も and いい, not the loanword モイ.
    if (_katakana.hasMatch(term.expression) &&
        _hiragana.hasMatch(result.matched)) {
      continue;
    }
    final usual = _usualWord[result.matched];
    final isUsual =
        usual != null && (term.expression == usual || term.reading == usual);
    final rank = (length, isUsual ? 1 << 30 : term.score);
    if (best == null ||
        rank.$1 > bestRank.$1 ||
        (rank.$1 == bestRank.$1 && rank.$2 > bestRank.$2)) {
      best = result;
      bestRank = rank;
    }
  }
  return best;
}

SentenceWord _explain(HoshiLookupResult result) {
  final term = result.term;
  // One spelling can have several entries, and Jitendex stars the common one:
  // は is far more often the particle than "yes".
  final entries = [
    ...term.glossaries.where((entry) => entry.definitionTags.contains('★')),
    ...term.glossaries.where((entry) => !entry.definitionTags.contains('★')),
  ];
  var content = _GlossaryContent();
  for (final entry in entries) {
    content = _GlossaryContent.read(entry.glossary);
    if (content.meanings.isNotEmpty) break;
  }
  return SentenceWord(
    surface: result.matched,
    expression: term.expression,
    reading: term.reading,
    wordTypes: content.wordTypes.toSet().toList(growable: false),
    forms: [
      for (final group in result.trace.reversed)
        if (group.name.trim().isNotEmpty) group.name.trim(),
    ],
    meanings: content.meanings.take(_maxMeanings).toList(growable: false),
  );
}

/// The short text of a Yomitan definition, without examples and notes.
class _GlossaryContent {
  final wordTypes = <String>[];
  final meanings = <String>[];

  static _GlossaryContent read(String raw) {
    final content = _GlossaryContent();
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      decoded = raw;
    }
    content._visit(decoded);
    if (content.meanings.isEmpty) {
      // Not every dictionary marks its definitions: take the plain ones.
      final plain = [
        for (final item in decoded is List ? decoded : [decoded])
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
      content.meanings.addAll(plain);
    }
    return content;
  }

  void _visit(Object? node) {
    if (node is List) {
      node.forEach(_visit);
      return;
    }
    if (node is! Map) return;
    final data = node['data'];
    switch (data is Map ? data['content'] : null) {
      case 'part-of-speech-info':
        wordTypes.add(_text(node['content']));
      case 'glossary':
        final items = node['content'];
        final glosses = [
          for (final item in items is List ? items : [items])
            if (_text(item) case final text when text.isNotEmpty) text,
        ];
        if (glosses.isNotEmpty) {
          meanings.add(glosses.take(_maxGlossesPerMeaning).join('; '));
        }
      case 'extra-info' || 'forms' || 'attribution':
        return;
      default:
        _visit(node['content']);
    }
  }

  static String _text(Object? node) => switch (node) {
    final String text => text,
    final List<dynamic> items => items.map(_text).join(),
    {'tag': 'rt'} => '',
    {'content': final Object? content} => _text(content),
    _ => '',
  }.trim();
}

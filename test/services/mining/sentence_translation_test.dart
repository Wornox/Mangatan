import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/mining/sentence_translation.dart';
import 'package:mangayomi/src/rust/api/hoshidicts.dart';

/// A definition as Jitendex writes it.
String _glossary(String wordType, List<String> glosses) => jsonEncode([
  {
    'type': 'structured-content',
    'content': {
      'tag': 'div',
      'data': {'content': 'sense-group'},
      'content': [
        {
          'tag': 'span',
          'data': {'content': 'part-of-speech-info'},
          'content': wordType,
        },
        {
          'tag': 'div',
          'data': {'content': 'sense'},
          'content': [
            {
              'tag': 'ul',
              'data': {'content': 'glossary'},
              'content': [
                for (final gloss in glosses) {'tag': 'li', 'content': gloss},
              ],
            },
            {
              'tag': 'div',
              'data': {'content': 'extra-info'},
              'content': 'an example sentence',
            },
          ],
        },
      ],
    },
  },
]);

HoshiLookupResult _result(
  String matched,
  List<(String tags, String glossary)> glossaries, {
  String? expression,
  String reading = '',
  int score = 0,
  List<String> forms = const [],
}) => HoshiLookupResult(
  matched: matched,
  deinflected: expression ?? matched,
  trace: [
    for (final form in forms) HoshiTransformGroup(name: form, description: ''),
  ],
  preprocessorSteps: 0,
  term: HoshiTermResult(
    expression: expression ?? matched,
    reading: reading,
    rules: '',
    score: score,
    glossaries: [
      for (final (tags, glossary) in glossaries)
        HoshiGlossaryEntry(
          dictName: 'Jitendex',
          glossary: glossary,
          definitionTags: tags,
          termTags: '',
        ),
    ],
    frequencies: const [],
    pitches: const [],
  ),
);

void main() {
  test('the text decides its language before the profile does', () {
    expect(sentenceSourceLanguage('あ、山井ちゃん!', 'en'), 'ja');
    expect(sentenceSourceLanguage('あ、山井ちゃん!', 'ja'), 'ja');
    expect(sentenceSourceLanguage('無駄', 'ja'), 'ja');
    expect(sentenceSourceLanguage('無駄', 'en'), 'auto');
    expect(sentenceSourceLanguage('你好', 'zh'), 'zh');
    expect(sentenceSourceLanguage('Hola', 'es'), 'es');
    expect(sentenceSourceLanguage('Hola', ''), 'auto');
    expect(sentenceSourceLanguage('Bonjour', 'ja'), 'auto');
    expect(sentenceSourceLanguage('Good morning!', 'en'), isNull);
    expect(sentenceSourceLanguage('Good morning!', 'en-US'), isNull);
  });

  final dictionary = [
    _result('昨日', [
      ('★', _glossary('noun', ['yesterday'])),
    ], reading: 'きのう'),
    _result('は', [
      ('', _glossary('interjection', ['yes'])),
      ('★', _glossary('particle', ['indicates sentence topic'])),
    ], score: 200),
    _result(
      'は',
      [
        ('★', _glossary('noun', ['tooth'])),
      ],
      expression: '歯',
      score: 90,
    ),
    _result(
      '食べなかった',
      [
        ('★', _glossary('1-dan', ['to eat', 'to have'])),
      ],
      expression: '食べる',
      reading: 'たべる',
      forms: ['-た', 'negative'],
    ),
    _result('食べ', [
      ('', _glossary('noun', ['eating'])),
    ], score: 900),
    _result('もい', [
      ('', _glossary('interjection', ['hi'])),
    ], expression: 'モイ'),
    _result('も', [('', '["too","also"]')]),
    _result('いい', [('', 'good')]),
  ];
  final asked = <String>[];
  Future<List<HoshiLookupResult>> lookup(String text) async {
    asked.add(text);
    return [
      for (final entry in dictionary)
        if (text.startsWith(entry.matched)) entry,
    ];
  }

  setUp(asked.clear);

  test('explains each word of a sentence', () async {
    final words = await breakDownSentence('昨日は、食べなかった！', lookup);

    expect(words.map((word) => word.surface), ['昨日', 'は', '食べなかった']);
    expect(words[0].reading, 'きのう');
    expect(words[0].meanings, ['yesterday']);
    // The starred entry of the best ranked spelling.
    expect(words[1].wordTypes, ['particle']);
    expect(words[1].meanings, ['indicates sentence topic']);
    // The longest match, although a shorter one ranks higher.
    expect(words[2].expression, '食べる');
    expect(words[2].forms, ['negative', '-た']);
    expect(words[2].meanings, ['to eat; to have']);
    expect(asked, isNot(contains(contains('、'))));
  });

  test('leaves out what no dictionary has', () async {
    final words = await breakDownSentence('古見は…ー', lookup);
    expect(words.map((word) => word.surface), ['は']);
  });

  test('reads plain definitions, and hiragana as hiragana', () async {
    final words = await breakDownSentence('もいい', lookup);
    expect(words.map((word) => word.surface), ['も', 'いい']);
    expect(words[0].meanings, ['too', 'also']);
    expect(words[1].meanings, ['good']);
  });

  test('joins the sentences of a translation', () async {
    late http.Request request;
    final translator = SentenceTranslator(
      client: MockClient((sent) async {
        request = sent;
        return http.Response.bytes(
          utf8.encode(
            '[[["Oh, Yamai! ","あ、山井！",null],["Hello.","おは",null]],null,"ja"]',
          ),
          200,
        );
      }),
    );
    expect(
      await translator.translate('あ、山井！おは', from: 'ja'),
      'Oh, Yamai! Hello.',
    );
    expect(request.url.queryParameters, containsPair('sl', 'ja'));
    expect(request.url.queryParameters, containsPair('tl', 'en'));
    expect(request.bodyFields, {'q': 'あ、山井！おは'});
  });

  test('fails on an error or an answer without a translation', () async {
    for (final response in [
      http.Response('busy', 429),
      http.Response('[null]', 200),
    ]) {
      final translator = SentenceTranslator(
        client: MockClient((_) async => response),
      );
      await expectLater(translator.translate('猫', from: 'ja'), throwsException);
    }
  });
}

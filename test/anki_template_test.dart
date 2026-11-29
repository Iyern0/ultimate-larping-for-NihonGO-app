import 'package:flutter_test/flutter_test.dart';
import 'package:koe/data/anki/template.dart';

void main() {
  RenderedCard render(
    String front,
    String back,
    List<String> fields, {
    List<String>? names,
    String css = '',
    bool isCloze = false,
    int clozeOrdinal = 1,
    String? deckName,
    String? tags,
  }) {
    final type = AnkiNoteType(
      name: 'test',
      fieldNames: names ?? const ['Word', 'Reading', 'Meaning'],
      css: css,
      isCloze: isCloze,
      templates: [
        AnkiTemplate(name: 'card', questionFormat: front, answerFormat: back),
      ],
    );
    return renderCard(
      noteType: type,
      template: type.templates.first,
      fields: fields,
      clozeOrdinal: clozeOrdinal,
      deckName: deckName,
      tags: tags,
    );
  }

  test('fields, FrontSide and line breaks', () {
    final card = render('{{Word}}', '{{FrontSide}}<hr>{{Reading}}<br>{{Meaning}}',
        ['日本', 'にほん', 'Japan']);
    expect(card.front, '日本');
    expect(card.back, contains('日本'));
    expect(card.back, contains('---'));
    expect(card.back, contains('にほん'));
    expect(card.back, contains('Japan'));
    expect(card.simplified, isFalse);
  });

  test('sanitizes realistic Japanese Anki template HTML completely', () {
    final card = render(
      '''
      <!-- front template -->
      <style>.word { font-size: 40px; }</style>
      <div class="word"><span class="jp">{{furigana:Word}}</span></div>
      <script>console.log("hi")</script>
      ''',
      '''
      {{FrontSide}}
      <hr id=answer>
      <div class="reading"><ruby><rb>漢</rb><rp>(</rp><rt>かん</rt><rp>)</rp></ruby>字</div>
      <div class="meaning">{{Meaning}}</div>
      ''',
      ['お姉[ねえ]さん', '', 'older sister'],
    );

    for (final side in [card.front, card.back]) {
      expect(side, isNot(contains('<div')));
      expect(side, isNot(contains('<span')));
      expect(side, isNot(contains('<hr')));
      expect(side, isNot(contains('<style')));
      expect(side, isNot(contains('<script')));
      expect(side, isNot(contains('<!--')));
      expect(side, isNot(contains('<rp')));
      expect(side, isNot(contains('<rb')));
      expect(side, isNot(contains('console.log')));
    }
    expect(card.front, 'お{姉|ねえ}さん');
    expect(card.back, contains('{漢|かん}字'));
    expect(card.back, contains('older sister'));
    expect(card.back, contains('---'));
    expect(card.simplified, isTrue, reason: 'template contained style/script');
  });

  test('conditional blocks follow whether the field is filled', () {
    final present = render(
      '{{Word}}{{#Reading}} ({{Reading}}){{/Reading}}',
      '{{Meaning}}',
      ['日本', 'にほん', 'Japan'],
    );
    expect(present.front, contains('にほん'));

    final absent = render(
      '{{Word}}{{#Reading}} ({{Reading}}){{/Reading}}',
      '{{Meaning}}',
      ['日本', '', 'Japan'],
    );
    expect(absent.front, isNot(contains('(')));
  });

  test('inverted blocks render when the field is empty', () {
    final card = render('{{Word}}{{^Reading}} —{{/Reading}}', '{{Meaning}}',
        ['日本', '', 'Japan']);
    expect(card.front, contains('—'));
  });

  test('furigana, kanji, and kana filters handle Japanese scripts and spaces', () {
    final f1 = render('{{furigana:Word}}', '{{Meaning}}', ['お姉[ねえ]さん', '', '']);
    expect(f1.front, 'お{姉|ねえ}さん');

    final f2 = render('{{furigana:Word}}', '{{Meaning}}', ['食べ方[かた]', '', '']);
    expect(f2.front, '食べ{方|かた}');

    final f3 = render('{{furigana:Word}}', '{{Meaning}}', ['人々[ひとびと]', '', '']);
    expect(f3.front, '{人々|ひとびと}');

    final f4 = render('{{furigana:Word}}', '{{Meaning}}', ['お 酒[さけ]', '', '']);
    expect(f4.front, 'お{酒|さけ}');

    final kanjiOnly =
        render('{{kanji:Word}}', '{{kana:Word}}', ['お姉[ねえ]さん', '', '']);
    expect(kanjiOnly.front, 'お姉さん');
    expect(kanjiOnly.back, 'おねえさん');
  });

  test('sound and image markers survive inside furigana, kanji, and kana filters', () {
    final card = render(
      '{{furigana:Word}}[img:pic.jpg]',
      '{{kana:Word}}[sound:a.mp3]',
      ['日本[にほん][sound:word.mp3][img:kanji.png]', '', 'Japan'],
    );
    expect(card.front, '{日本|にほん}[sound:word.mp3][img:kanji.png][img:pic.jpg]');
    expect(card.back, 'にほん[sound:word.mp3][img:kanji.png][sound:a.mp3]');
  });

  test('ruby markup becomes Koe notation', () {
    final card = render('{{Word}}', '{{Meaning}}',
        ['<ruby>漢<rt>かん</rt></ruby>字', '', 'kanji']);
    expect(card.front, '{漢|かん}字');
  });

  test('sound markers survive into the rendered side', () {
    final card = render('{{Word}}', '{{Meaning}}[sound:a.mp3]', ['日本', '', 'Japan']);
    expect(card.back, contains('[sound:a.mp3]'));
  });

  test('chained filters and cloze masking work properly', () {
    final card = render(
      '{{furigana:cloze:Word}}',
      '{{furigana:cloze:Word}}<hr>{{Meaning}}',
      ['{{c1::漢字[かんじ]}}と{{c2::言葉::word}}', '', 'kanji and word'],
      isCloze: true,
      clozeOrdinal: 1,
    );
    expect(card.front, '[...]と言葉');
    expect(card.back, contains('{漢字|かんじ}と言葉'));
    expect(card.simplified, isTrue);

    final c2 = render(
      '{{cloze:Word}}',
      '{{cloze:Word}}',
      ['{{c1::日本}}は{{c2::島国::island}}です', '', ''],
      isCloze: true,
      clozeOrdinal: 2,
    );
    expect(c2.front, '日本は[island]です');
    expect(c2.back, '日本は島国です');
  });

  test('type filter hides answer on front and reveals on back', () {
    final card = render('{{type:Word}}', '{{type:Word}} — {{Meaning}}',
        ['日本', '', 'Japan']);
    expect(card.front, '');
    expect(card.back, '日本 — Japan');
    expect(card.simplified, isTrue);
  });

  test('built-in special fields and HTML entities decode accurately', () {
    final card = render(
      '{{Word}}',
      '{{Deck}} · {{Tags}} · {{Meaning}}',
      ['&apos;test&apos; &#x3042; &mdash; &amp;lt;', '', 'A &amp; B'],
      deckName: 'Core',
      tags: 'jlpt-n5',
    );
    expect(card.front, "'test' あ — &lt;");
    expect(card.back, 'Core · jlpt-n5 · A & B');
  });

  test('a field the notetype does not have marks the card simplified', () {
    final card = render('{{Word}}', '{{NotAField}}', ['日本', '', 'Japan']);
    expect(card.simplified, isTrue);
  });

  test('notetype css marks the card simplified', () {
    final card = render('{{Word}}', '{{Word}}', ['日本', '', 'Japan'],
        names: ['Word'], css: '.card { font-size: 20px }');
    expect(card.simplified, isTrue);
  });
}

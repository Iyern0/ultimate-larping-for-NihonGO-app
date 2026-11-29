import 'package:koe/data/anki/template.dart';
import 'package:flutter_test/flutter_test.dart';

/// The renderer is the only part of the import path that can be tested without
/// a phone: it is pure Dart. These cases mirror the subset in the design doc.
void main() {
  RenderedCard render(
    String front,
    String back,
    List<String> fields, {
    List<String>? names,
    String css = '',
  }) {
    final type = AnkiNoteType(
      name: 'test',
      fieldNames: names ?? const ['Word', 'Reading', 'Meaning'],
      css: css,
      templates: [AnkiTemplate(name: 'card', questionFormat: front, answerFormat: back)],
    );
    return renderCard(
      noteType: type,
      template: type.templates.first,
      fields: fields,
    );
  }

  test('fields, FrontSide and line breaks', () {
    final card = render('{{Word}}', '{{FrontSide}}<hr>{{Reading}}<br>{{Meaning}}',
        ['日本', 'にほん', 'Japan']);
    expect(card.front, '日本');
    expect(card.back, contains('日本'));
    expect(card.back, contains('にほん'));
    expect(card.back, contains('Japan'));
    expect(card.simplified, isFalse);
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

  test('furigana filter becomes Koe notation', () {
    final card = render('{{furigana:Word}}', '{{Meaning}}', ['漢字[かんじ]', '', 'kanji']);
    expect(card.front, '{漢字|かんじ}');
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

  test('an unsupported filter marks the card simplified', () {
    final card = render('{{type:Word}}', '{{Meaning}}', ['日本', '', 'Japan']);
    expect(card.simplified, isTrue);
  });

  test('a field the notetype does not have marks the card simplified', () {
    final card = render('{{Word}}', '{{NotAField}}', ['日本', '', 'Japan']);
    expect(card.simplified, isTrue);
  });

  test('cloze syntax marks the card simplified', () {
    final card = render('{{Word}}', '{{Word}}', ['{{c1::日本}}', '', 'Japan']);
    expect(card.simplified, isTrue);
  });

  test('notetype css marks the card simplified', () {
    final card = render('{{Word}}', '{{Word}}', ['日本', '', 'Japan'],
        names: ['Word'], css: '.card { font-size: 20px }');
    expect(card.simplified, isTrue);
  });
}

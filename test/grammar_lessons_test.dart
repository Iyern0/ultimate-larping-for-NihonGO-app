import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:koe/data/grammar_lessons.dart';
import 'package:koe/data/grammar_turns.dart';

void main() {
  final lessons = GrammarLessons.parse(
    File('assets/grammar/lessons.json').readAsStringSync(),
  );
  final library = GrammarLibrary.parse(
    File('assets/grammar/turns.json').readAsStringSync(),
  );

  test('every turn unit has a lesson, and no lesson is orphaned', () {
    expect(
      lessons.byUnit.keys.toSet(),
      library.units.map((unit) => unit.id).toSet(),
    );
  });

  test('each lesson teaches a form, three examples and five build items', () {
    for (final unit in library.units) {
      final lesson = lessons[unit.id]!;
      expect(lesson.form, isNotEmpty, reason: unit.id);
      expect(lesson.why, isNotEmpty, reason: unit.id);
      expect(lesson.examples, hasLength(3), reason: unit.id);
      expect(lesson.build, hasLength(5), reason: unit.id);
      for (final item in lesson.build) {
        expect(item.tokens.length, greaterThanOrEqualTo(2), reason: unit.id);
        expect(item.answer, isNotEmpty, reason: unit.id);
      }
    }
  });

  test('every example has its own bundled audio clip', () {
    for (final lesson in lessons.byUnit.values) {
      for (final example in lesson.examples) {
        final file = File('assets/${example.audio}');
        expect(file.existsSync(), isTrue, reason: example.audio);
        expect(file.lengthSync(), greaterThan(1000), reason: example.audio);
      }
    }
  });

  test('build tokens are unique inside one item', () {
    for (final lesson in lessons.byUnit.values) {
      for (final item in lesson.build) {
        expect(
          item.tokens.toSet().length,
          item.tokens.length,
          reason: '${lesson.unitId}: ${item.en}',
        );
      }
    }
  });

  test('a lesson without a form is rejected', () {
    expect(
      () => GrammarLessons.parse('{"units":[{"unit":"react","why":"x"}]}'),
      throwsFormatException,
    );
  });

  test('an example without audio is rejected', () {
    expect(
      () => GrammarLessons.parse(
        '{"units":[{"unit":"react","form":"f","why":"w",'
        '"examples":[{"jp":"あ","romaji":"a","en":"x"}],'
        '"build":[{"en":"e","tokens":["a","b"]}]}]}',
      ),
      throwsFormatException,
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koe/data/grammar_lessons.dart';
import 'package:koe/data/grammar_turns.dart';

void main() {
  late String raw;
  late List<GrammarLesson> lessons;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    raw = File('assets/grammar/lessons.json').readAsStringSync();
    lessons = parseGrammarLessons(raw);
  });

  test('every grammar unit has one lesson', () async {
    final library = await GrammarLibrary.load();
    final ids = lessons.map((l) => l.unitId).toSet();
    expect(ids, library.units.map((u) => u.id).toSet());
  });

  test('each lesson has three distinct registers and a fitting answer', () {
    for (final lesson in lessons) {
      final labels = lesson.registers.map((r) => r.label).toList();
      expect(labels.toSet().length, 3, reason: lesson.unitId);
      final jp = lesson.registers.map((r) => r.jp).toList();
      expect(jp.toSet().length, 3, reason: '${lesson.unitId} repeats a register');
      expect(lesson.answer, inInclusiveRange(0, 2), reason: lesson.unitId);
    }
  });

  test('each lesson has contracts, one natural reply and sayable chunks', () {
    for (final lesson in lessons) {
      expect(lesson.contracts.length, greaterThanOrEqualTo(3), reason: lesson.unitId);
      expect(lesson.replies.where((r) => r.natural).length, 1, reason: lesson.unitId);
      expect(lesson.chunks.length, greaterThanOrEqualTo(2), reason: lesson.unitId);
      expect(lesson.chunks.join(), lesson.model.jp, reason: lesson.unitId);
    }
  });

  test('every clip referenced by a lesson exists', () {
    for (final lesson in lessons) {
      final clips = <String>[
        lesson.model.audio,
        lesson.friend.audio,
        for (final register in lesson.registers) register.audio,
      ];
      for (final clip in clips) {
        expect(File('assets/audio/grammar/$clip').existsSync(), isTrue,
            reason: '${lesson.unitId} is missing $clip');
      }
    }
  });

  test('a lesson without a stance is rejected', () {
    final broken = raw.replaceFirst('"stance": "', '"note": "');
    expect(() => parseGrammarLessons(broken), throwsFormatException);
  });

  test('a lesson with two natural replies is rejected', () {
    final parsed = (raw.replaceFirst('"natural": false', '"natural": true'));
    expect(() => parseGrammarLessons(parsed), throwsFormatException);
  });

  test('an answer outside the registers is rejected', () {
    final broken = raw.replaceFirst('"answer": 0', '"answer": 9');
    expect(() => parseGrammarLessons(broken), throwsFormatException);
  });
}

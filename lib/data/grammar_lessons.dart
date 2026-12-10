import 'dart:convert';

import 'package:flutter/services.dart';

/// One annotated example sentence in a unit lesson.
class LessonExample {
  const LessonExample({
    required this.jp,
    required this.romaji,
    required this.en,
    required this.audio,
  });

  final String jp;
  final String romaji;
  final String en;

  /// Asset path without the `assets/` prefix, ready for `AssetSource`.
  final String audio;

  static LessonExample? parse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final jp = json['jp'];
    final romaji = json['romaji'];
    final en = json['en'];
    final audio = json['audio'];
    if (jp is! String || jp.isEmpty) return null;
    if (romaji is! String || romaji.isEmpty) return null;
    if (en is! String || en.isEmpty) return null;
    if (audio is! String || audio.isEmpty) return null;
    return LessonExample(jp: jp, romaji: romaji, en: en, audio: audio);
  }
}

/// One sentence the learner assembles from shuffled tiles.
class BuildItem {
  const BuildItem({required this.en, required this.tokens});

  final String en;
  final List<String> tokens;

  String get answer => tokens.join();

  static BuildItem? parse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final prompt = json['en'];
    final tokensJson = json['tokens'];
    if (prompt is! String || prompt.isEmpty) return null;
    if (tokensJson is! List) return null;
    final tokens = tokensJson.whereType<String>().where((t) => t.isNotEmpty).toList();
    if (tokens.length < 2) return null;
    return BuildItem(en: prompt, tokens: tokens);
  }
}

/// The "teach the form" half of a unit: the pattern, why it works, worked
/// examples with audio, and a short build drill.
class GrammarLesson {
  const GrammarLesson({
    required this.unitId,
    required this.form,
    required this.why,
    required this.examples,
    required this.build,
  });

  final String unitId;

  /// The pattern itself, e.g. `plain form + んだ`.
  final String form;

  /// Why the pattern exists, in plain English.
  final String why;

  final List<LessonExample> examples;
  final List<BuildItem> build;

  static GrammarLesson? parse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final unit = json['unit'];
    final form = json['form'];
    final why = json['why'];
    if (unit is! String || unit.isEmpty) return null;
    if (form is! String || form.isEmpty) return null;
    if (why is! String || why.isEmpty) return null;

    final examples = <LessonExample>[];
    for (final raw in (json['examples'] as List? ?? const [])) {
      final example = LessonExample.parse(raw);
      if (example == null) {
        throw const FormatException('A lesson example is missing jp/romaji/en/audio.');
      }
      examples.add(example);
    }
    final build = <BuildItem>[];
    for (final raw in (json['build'] as List? ?? const [])) {
      final item = BuildItem.parse(raw);
      if (item == null) {
        throw const FormatException('A build item needs en and at least two tokens.');
      }
      build.add(item);
    }
    if (examples.isEmpty) throw const FormatException('A lesson needs at least one example.');
    if (build.isEmpty) throw const FormatException('A lesson needs at least one build item.');
    return GrammarLesson(
      unitId: unit,
      form: form,
      why: why,
      examples: examples,
      build: build,
    );
  }
}

/// The lessons for every grammar unit, keyed by unit id.
class GrammarLessons {
  const GrammarLessons(this.byUnit);

  final Map<String, GrammarLesson> byUnit;

  GrammarLesson? operator [](String unitId) => byUnit[unitId];

  /// Loads the bundled lessons once; call again only after an asset change.
  static Future<GrammarLessons> load() async {
    return parse(await rootBundle.loadString('assets/grammar/lessons.json'));
  }

  static GrammarLessons parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('lessons.json must be an object.');
    }
    final units = decoded['units'];
    if (units is! List) {
      throw const FormatException('lessons.json needs a units list.');
    }
    final parsed = <String, GrammarLesson>{};
    for (final raw in units) {
      final lesson = GrammarLesson.parse(raw);
      if (lesson == null) {
        throw const FormatException('A lesson is missing unit/form/why.');
      }
      parsed[lesson.unitId] = lesson;
    }
    return GrammarLessons(parsed);
  }
}

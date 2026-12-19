import 'dart:convert';

import 'package:flutter/services.dart';

/// One line of Japanese with the reading and meaning that go with it.
class LessonLine {
  const LessonLine({
    required this.jp,
    required this.romaji,
    required this.en,
    required this.audio,
  });

  final String jp;
  final String romaji;
  final String en;
  final String audio;

  String? get audioPath => audio.isEmpty ? null : 'audio/grammar/$audio';

  static LessonLine fromJson(Object? raw, String field) {
    final map = _map(raw, field);
    return LessonLine(
      jp: _string(map, 'jp', field),
      romaji: _string(map, 'romaji', field),
      en: _string(map, 'en', field),
      audio: _string(map, 'audio', field),
    );
  }
}

/// The same content said at three social distances.
class RegisterLine {
  const RegisterLine({
    required this.label,
    required this.jp,
    required this.romaji,
    required this.note,
    required this.audio,
  });

  final String label;
  final String jp;
  final String romaji;
  final String note;
  final String audio;

  String? get audioPath => audio.isEmpty ? null : 'audio/grammar/$audio';

  static RegisterLine fromJson(Object? raw, String field) {
    final map = _map(raw, field);
    return RegisterLine(
      label: _string(map, 'label', field),
      jp: _string(map, 'jp', field),
      romaji: _string(map, 'romaji', field),
      note: _string(map, 'note', field),
      audio: _string(map, 'audio', field),
    );
  }
}

/// A base form and the spoken form a friend would actually use.
class ContractPair {
  const ContractPair({
    required this.base,
    required this.casual,
    required this.hint,
  });

  final String base;
  final String casual;
  final String hint;

  static ContractPair fromJson(Object? raw, String field) {
    final map = _map(raw, field);
    return ContractPair(
      base: _string(map, 'base', field),
      casual: _string(map, 'casual', field),
      hint: _string(map, 'hint', field),
    );
  }
}

/// One candidate reply to the friend's line. Exactly one is natural.
class ReplyOption {
  const ReplyOption({
    required this.jp,
    required this.romaji,
    required this.note,
    required this.natural,
  });

  final String jp;
  final String romaji;
  final String note;
  final bool natural;

  static ReplyOption fromJson(Object? raw, String field) {
    final map = _map(raw, field);
    return ReplyOption(
      jp: _string(map, 'jp', field),
      romaji: _string(map, 'romaji', field),
      note: _string(map, 'note', field),
      natural: map['natural'] == true,
    );
  }
}

/// One scene, one speech move: the model line, how it shifts with register,
/// what it contracts to in speech, and how to answer with it.
class GrammarLesson {
  const GrammarLesson({
    required this.unitId,
    required this.scene,
    required this.stance,
    required this.model,
    required this.registers,
    required this.answer,
    required this.contracts,
    required this.friend,
    required this.replies,
    required this.chunks,
  });

  final String unitId;

  /// One sentence of situation, e.g. "a friend asks why you stopped eating out".
  final String scene;

  /// What the form is doing socially, in one line.
  final String stance;
  final LessonLine model;
  final List<RegisterLine> registers;

  /// Index into [registers] of the one that fits [scene].
  final int answer;
  final List<ContractPair> contracts;
  final LessonLine friend;
  final List<ReplyOption> replies;

  /// The model line split into sayable pieces.
  final List<String> chunks;

  static GrammarLesson fromJson(Object? raw, String field) {
    final map = _map(raw, field);
    final registers = _list(map, 'registers', field)
        .map((e) => RegisterLine.fromJson(e, '$field.registers'))
        .toList();
    if (registers.length != 3) {
      throw FormatException('$field.registers must have exactly 3 entries');
    }
    final answer = map['answer'];
    if (answer is! int || answer < 0 || answer >= registers.length) {
      throw FormatException('$field.answer must index a register');
    }
    final contracts = _list(map, 'contracts', field)
        .map((e) => ContractPair.fromJson(e, '$field.contracts'))
        .toList();
    if (contracts.isEmpty) {
      throw FormatException('$field.contracts must not be empty');
    }
    final replies = _list(map, 'replies', field)
        .map((e) => ReplyOption.fromJson(e, '$field.replies'))
        .toList();
    if (replies.where((r) => r.natural).length != 1) {
      throw FormatException('$field.replies must have exactly one natural reply');
    }
    final chunks = _list(map, 'chunks', field)
        .map((e) => e is String ? e : throw FormatException('$field.chunks'))
        .toList();
    if (chunks.length < 2) {
      throw FormatException('$field.chunks must have at least 2 pieces');
    }
    return GrammarLesson(
      unitId: _string(map, 'unitId', field),
      scene: _string(map, 'scene', field),
      stance: _string(map, 'stance', field),
      model: LessonLine.fromJson(map['model'], '$field.model'),
      registers: registers,
      answer: answer,
      contracts: contracts,
      friend: LessonLine.fromJson(map['friend'], '$field.friend'),
      replies: replies,
      chunks: chunks,
    );
  }
}

List<GrammarLesson>? _cachedLessons;

Future<List<GrammarLesson>> loadGrammarLessons() async {
  final cached = _cachedLessons;
  if (cached != null) return cached;
  final raw = await rootBundle.loadString('assets/grammar/lessons.json');
  final parsed = parseGrammarLessons(raw);
  _cachedLessons = parsed;
  return parsed;
}

List<GrammarLesson> parseGrammarLessons(String json) {
  final decoded = jsonDecode(json);
  if (decoded is! List) throw const FormatException('lessons.json must be a list');
  final lessons = decoded
      .map((e) => GrammarLesson.fromJson(e, 'lessons'))
      .toList();
  final seen = <String>{};
  for (final lesson in lessons) {
    if (!seen.add(lesson.unitId)) {
      throw FormatException('duplicate lesson for ${lesson.unitId}');
    }
  }
  return lessons;
}

Map<String, Object?> _map(Object? raw, String field) {
  if (raw is! Map) throw FormatException('$field must be an object');
  return raw.map((k, v) => MapEntry(k as String, v));
}

String _string(Map<String, Object?> map, String key, String field) {
  final value = map[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$field.$key must be a non-empty string');
  }
  return value;
}

List<Object?> _list(Map<String, Object?> map, String key, String field) {
  final value = map[key];
  if (value is! List || value.isEmpty) {
    throw FormatException('$field.$key must be a non-empty list');
  }
  return value;
}

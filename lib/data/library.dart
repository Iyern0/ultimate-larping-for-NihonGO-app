import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

/// One example sentence from the offline library.
///
/// [furigana] uses the same `{base|reading}` notation as [FuriganaText]; it is
/// empty for the Tatoeba-supplied examples.
class LibraryExample {
  const LibraryExample({
    required this.japanese,
    this.furigana = '',
    this.english = '',
  });

  final String japanese;
  final String furigana;
  final String english;

  factory LibraryExample.fromJson(Map<String, dynamic> json) => LibraryExample(
        japanese: json['ja'] as String? ?? '',
        furigana: json['furigana'] as String? ?? '',
        english: json['en'] as String? ?? '',
      );
}

/// One grammar pattern: what it means, how it is built, and real sentences.
class GrammarPattern {
  const GrammarPattern({
    required this.id,
    required this.level,
    required this.pattern,
    required this.meaning,
    required this.formation,
    this.romaji = '',
    this.notes = '',
    this.tags = const [],
    this.examples = const [],
  });

  final String id;
  final String level;
  final String pattern;
  final String meaning;
  final String formation;
  final String romaji;
  final String notes;
  final List<String> tags;
  final List<LibraryExample> examples;

  factory GrammarPattern.fromJson(Map<String, dynamic> json) => GrammarPattern(
        id: json['id'] as String,
        level: json['level'] as String,
        pattern: json['pattern'] as String,
        meaning: json['meaning'] as String? ?? '',
        formation: json['formation'] as String? ?? '',
        romaji: json['romaji'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
        tags: (json['tags'] as List<dynamic>? ?? const []).cast<String>(),
        examples: (json['examples'] as List<dynamic>? ?? const [])
            .map((e) => LibraryExample.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

/// One vocabulary entry: the word, its reading, meanings and real sentences.
class LibraryWord {
  const LibraryWord({
    required this.id,
    required this.level,
    required this.word,
    required this.reading,
    required this.meanings,
    this.romaji = '',
    this.examples = const [],
  });

  final String id;
  final String level;
  final String word;
  final String reading;
  final String romaji;
  final List<String> meanings;
  final List<LibraryExample> examples;

  String get gloss => meanings.join('; ');

  factory LibraryWord.fromJson(Map<String, dynamic> json) => LibraryWord(
        id: json['id'] as String,
        level: json['level'] as String,
        word: json['word'] as String,
        reading: json['reading'] as String? ?? '',
        romaji: json['romaji'] as String? ?? '',
        meanings:
            (json['meanings'] as List<dynamic>? ?? const []).cast<String>(),
        examples: (json['examples'] as List<dynamic>? ?? const [])
            .map((e) => LibraryExample.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

/// Top-level isolate worker function that decodes & parses the 4.6 MB offline
/// pattern + word libraries off the UI thread.
Library _parseLibrary(String rawPatterns, String rawWords) {
  return Library(
    patterns: (jsonDecode(rawPatterns) as List<dynamic>)
        .map((e) => GrammarPattern.fromJson(e as Map<String, dynamic>))
        .toList(growable: false),
    words: (jsonDecode(rawWords) as List<dynamic>)
        .map((e) => LibraryWord.fromJson(e as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// Loads the offline library shipped in `assets/library/`.
class Library {
  Library({required this.patterns, required this.words});

  final List<GrammarPattern> patterns;
  final List<LibraryWord> words;

  List<GrammarPattern> patternsAt(String? level) => level == null
      ? patterns
      : patterns.where((p) => p.level == level).toList(growable: false);

  List<LibraryWord> wordsAt(String? level) => level == null
      ? words
      : words.where((w) => w.level == level).toList(growable: false);

  static Library? _cached;
  static Future<Library>? _inFlight;

  static Future<Library> load() {
    final cached = _cached;
    if (cached != null) return Future.value(cached);
    final pending = _inFlight;
    if (pending != null) return pending;

    final future = _loadImpl();
    _inFlight = future;
    return future;
  }

  static Future<Library> _loadImpl() async {
    try {
      final rawPatterns =
          await rootBundle.loadString('assets/library/patterns.json');
      final rawWords =
          await rootBundle.loadString('assets/library/words.json');
      final loaded =
          await Isolate.run(() => _parseLibrary(rawPatterns, rawWords));
      _cached = loaded;
      return loaded;
    } finally {
      _inFlight = null;
    }
  }
}

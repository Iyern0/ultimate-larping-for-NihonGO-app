import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:koe/data/grammar_turns.dart';

void main() {
  late GrammarLibrary library;
  late String raw;

  setUpAll(() {
    raw = File('assets/grammar/turns.json').readAsStringSync();
    library = GrammarLibrary.parse(raw);
  });

  test('six units, twenty turns each, ids unique', () {
    expect(library.units.length, 6);
    expect(library.units.map((u) => u.id).toList(),
        ['react', 'ask', 'explain', 'soften', 'compress', 'connect']);
    final ids = <String>{};
    for (final unit in library.units) {
      expect(unit.turns.length, 20, reason: unit.id);
      expect(unit.title, isNotEmpty);
      expect(unit.blurb, isNotEmpty);
      for (final turn in unit.turns) {
        expect(turn.id, startsWith('${unit.id}-'));
        expect(ids.add(turn.id), isTrue, reason: 'duplicate ${turn.id}');
        expect(turn.unitId, unit.id);
        expect(turn.promptJp, isNotEmpty);
        expect(turn.promptRomaji, isNotEmpty);
        expect(turn.promptEn, isNotEmpty);
      }
    }
    expect(ids.length, 120);
  });

  test('every turn answers in all three registers', () {
    for (final turn in library.allTurns) {
      expect(turn.replies.keys.toSet(), Audience.values.toSet(), reason: turn.id);
      for (final reply in turn.replies.values) {
        expect(reply.jp, isNotEmpty, reason: turn.id);
        expect(reply.romaji, isNotEmpty, reason: turn.id);
      }
      expect(turn.replyFor(Audience.friend).register, Audience.friend);
      expect(turn.replyFor(Audience.stranger).register, Audience.stranger);
    }
  });

  test('every prompt and reply has its audio file', () {
    final missing = <String>[];
    for (final turn in library.allTurns) {
      for (final asset in [
        turn.promptAudio,
        for (final reply in turn.replies.values) reply.audioAsset,
      ]) {
        expect(asset, startsWith('audio/grammar/'));
        if (!File('assets/$asset').existsSync()) missing.add(asset);
      }
    }
    expect(missing, isEmpty);
  });

  test('parse rejects a turn with no friend reply', () {
    final broken = raw.replaceFirst('"register": "friend"', '"register": "colleague"');
    expect(() => GrammarLibrary.parse(broken), throwsFormatException);
  });
}

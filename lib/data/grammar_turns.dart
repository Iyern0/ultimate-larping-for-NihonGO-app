import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

/// Who you are talking to. The register choice is part of the exercise.
enum Audience {
  friend('Friend'),
  colleague('Colleague'),
  stranger('Stranger');

  const Audience(this.label);
  final String label;

  static Audience fromId(String id) => Audience.values.firstWhere(
        (l) => l.name == id,
        orElse: () => Audience.friend,
      );
}

/// One model answer, in one register.
class TurnReply {
  const TurnReply({
    required this.register,
    required this.jp,
    required this.romaji,
    required this.note,
    required this.audioAsset,
  });

  final Audience register;
  final String jp;
  final String romaji;
  final String note;
  final String audioAsset;
}

/// One line of conversation: what you hear, and how you answer it.
class GrammarTurn {
  const GrammarTurn({
    required this.id,
    required this.unitId,
    required this.promptJp,
    required this.promptRomaji,
    required this.promptEn,
    required this.replies,
    required this.contrastJp,
    required this.contrastWhy,
    required this.note,
  });

  final String id;
  final String unitId;
  final String promptJp;
  final String promptRomaji;
  final String promptEn;
  final Map<Audience, TurnReply> replies;
  final String contrastJp;
  final String contrastWhy;
  final String note;

  String get promptAudio => 'audio/grammar/$id.mp3';

  bool supports(Audience listener) => replies.containsKey(listener);

  /// Falls back to the friend reply when a register was not authored.
  TurnReply replyFor(Audience listener) =>
      replies[listener] ?? replies[Audience.friend]!;

  List<TurnReply> get alternatives => [
        for (final entry in replies.entries)
          if (entry.key != Audience.friend) entry.value,
      ];
}

class GrammarUnit {
  const GrammarUnit({
    required this.id,
    required this.title,
    required this.blurb,
    required this.turns,
  });

  final String id;
  final String title;
  final String blurb;
  final List<GrammarTurn> turns;
}

/// The whole authored library, loaded from `assets/grammar/turns.json`.
class GrammarLibrary {
  GrammarLibrary._(this.units, this.byId);

  final List<GrammarUnit> units;
  final Map<String, GrammarTurn> byId;

  Iterable<GrammarTurn> get allTurns => byId.values;

  GrammarUnit? unitFor(String id) {
    for (final unit in units) {
      if (unit.id == id) return unit;
    }
    return null;
  }

  GrammarTurn? turnFor(String id) => byId[id];

  static GrammarLibrary? _cached;

  static Future<GrammarLibrary> load({AssetBundle? bundle}) async {
    final cached = _cached;
    if (cached != null) return cached;
    final raw = await (bundle ?? rootBundle).loadString('assets/grammar/turns.json');
    final parsed = parse(raw);
    _cached = parsed;
    return parsed;
  }

  /// Visible for tests.
  static GrammarLibrary parse(String raw) {
    final root = jsonDecode(raw) as Map<String, Object?>;
    final units = <GrammarUnit>[];
    final byId = <String, GrammarTurn>{};

    for (final rawUnit in (root['units'] as List<Object?>? ?? const [])) {
      final unit = rawUnit as Map<String, Object?>;
      final unitId = unit['id'] as String;
      final turns = <GrammarTurn>[];

      for (final rawTurn in (unit['turns'] as List<Object?>? ?? const [])) {
        final turn = rawTurn as Map<String, Object?>;
        final id = turn['id'] as String;
        final prompt = turn['prompt'] as Map<String, Object?>;
        final replies = <Audience, TurnReply>{};

        for (final rawReply in (turn['replies'] as List<Object?>? ?? const [])) {
          final reply = rawReply as Map<String, Object?>;
          final register = Audience.fromId(reply['register'] as String? ?? 'friend');
          replies[register] = TurnReply(
            register: register,
            jp: reply['jp'] as String,
            romaji: reply['romaji'] as String? ?? '',
            note: reply['note'] as String? ?? '',
            audioAsset: 'audio/grammar/${id}_${register.name}.mp3',
          );
        }

        if (!replies.containsKey(Audience.friend)) {
          throw FormatException('turn $id has no friend reply');
        }

        final contrast = turn['contrast'] as Map<String, Object?>? ?? const {};
        final parsedTurn = GrammarTurn(
          id: id,
          unitId: unitId,
          promptJp: prompt['jp'] as String,
          promptRomaji: prompt['romaji'] as String? ?? '',
          promptEn: prompt['en'] as String? ?? '',
          replies: replies,
          contrastJp: contrast['jp'] as String? ?? '',
          contrastWhy: contrast['why'] as String? ?? '',
          note: turn['note'] as String? ?? '',
        );
        turns.add(parsedTurn);
        byId[id] = parsedTurn;
      }

      units.add(GrammarUnit(
        id: unitId,
        title: unit['title'] as String? ?? unitId,
        blurb: unit['blurb'] as String? ?? '',
        turns: turns,
      ));
    }

    return GrammarLibrary._(units, byId);
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../services/conjugation.dart';

/// A common Japanese word entry from the offline Common Core dictionary.
class DictWord {
  const DictWord({
    required this.id,
    this.kanji,
    required this.reading,
    required this.romaji,
    required this.gloss,
    this.jlpt,
    this.pitch,
  });

  final int id;
  final String? kanji;
  final String reading;
  final String romaji;
  final String gloss;
  final int? jlpt;
  final int? pitch;

  String get headword => (kanji != null && kanji!.isNotEmpty) ? kanji! : reading;
}

/// A JLPT kanji entry with readings, meanings, radicals, and stroke count.
class DictKanji {
  const DictKanji({
    required this.char,
    required this.jlpt,
    required this.onyomi,
    required this.kunyomi,
    required this.meanings,
    required this.strokes,
    required this.radicals,
  });

  final String char;
  final int jlpt;
  final String onyomi;
  final String kunyomi;
  final String meanings;
  final int strokes;
  final List<String> radicals;
}

/// One Tatoeba Japanese–English example sentence pair.
class DictSentence {
  const DictSentence({required this.jp, required this.en});

  final String jp;
  final String en;
}

/// Read-only wrapper around the bundled `assets/koe_dict.db` SQLite pack.
///
/// Copies the asset database to the app databases directory once on first open.
/// Tests can set [testDictDbPath] to point directly at `assets/koe_dict.db`
/// via `sqflite_common_ffi`.
class DictionaryDatabase {
  DictionaryDatabase._();
  static final DictionaryDatabase instance = DictionaryDatabase._();

  Database? _cache;
  Future<Database>? _opening;

  @visibleForTesting
  String? testDictDbPath;

  @visibleForTesting
  Future<void> resetForTest() async {
    _opening = null;
    final cached = _cache;
    _cache = null;
    if (cached != null && cached.isOpen) {
      await cached.close();
    }
  }

  Future<Database> get db {
    final cached = _cache;
    if (cached != null && cached.isOpen) return Future.value(cached);
    final pending = _opening;
    if (pending != null) return pending;

    final future = _open();
    _opening = future;
    return future;
  }

  Future<String> _resolveDbDir() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        final supportDir = await getApplicationSupportDirectory();
        await supportDir.create(recursive: true);
        return supportDir.path;
      } catch (_) {
        // Pure-Dart FFI tests run without ServicesBinding initialized.
      }
    }
    return getDatabasesPath();
  }

  Future<Database> _open() async {
    try {
      final String path;
      if (testDictDbPath != null) {
        path = testDictDbPath!;
      } else {
        final dbDir = await _resolveDbDir();
        path = p.join(dbDir, 'koe_dict_v2.db');
        final file = File(path);
        final needsCopy =
            !await file.exists() || await file.length() < 1024 * 1024;
        if (needsCopy) {
          await file.parent.create(recursive: true);
          final legacy = File(p.join(dbDir, 'koe_dict_v1.db'));
          if (await legacy.exists()) {
            await legacy.delete().catchError((_) => legacy);
          }
          final data = await rootBundle.load('assets/koe_dict.db');
          final bytes = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
          final tmpFile = File('$path.tmp');
          await tmpFile.writeAsBytes(bytes, flush: true);
          if (await file.exists()) {
            await file.delete().catchError((_) => file);
          }
          await tmpFile.rename(path);
        }
      }

      final opened = await openDatabase(path, readOnly: true);
      _cache = opened;
      return opened;
    } finally {
      _opening = null;
    }
  }

  /// Exact dictionary lookup with conjugation deinflection fallback.
  Future<({DictWord word, String? inflectionNote})?> lookupSurface(
    String raw,
  ) async {
    final clean = raw
        .replaceAll(RegExp(r'[\s。、,.!?！？「」『』（）()\-\u3000]'), '')
        .trim();
    if (clean.isEmpty) return null;
    final d = await db;

    Future<DictWord?> findExact(String target) async {
      final rows = await d.rawQuery(
        '''
        SELECT id, kanji, reading, romaji, gloss, jlpt, pitch
        FROM words
        WHERE kanji = ? OR reading = ?
        ORDER BY CASE WHEN kanji = ? THEN 0 ELSE 1 END, COALESCE(jlpt, 0) DESC, id ASC
        LIMIT 1
        ''',
        [target, target, target],
      );
      return rows.isEmpty ? null : _mapWord(rows.first);
    }

    final direct = await findExact(clean);
    if (direct != null) return (word: direct, inflectionNote: null);

    for (final cand in ConjugationEngine.deinflect(clean)) {
      final hit = await findExact(cand.baseForm);
      if (hit != null) {
        return (
          word: hit,
          inflectionNote: 'from ${hit.headword} · ${cand.reason}',
        );
      }
    }
    return null;
  }

  /// Yomitan-style longest-match scan around [charIndex] inside unspaced Japanese
  /// text, checking inflected forms as well as dictionary headwords.
  Future<({DictWord word, String? inflectionNote})?> lookupAtOffset(
    String plainText,
    int charIndex,
  ) async {
    if (plainText.isEmpty) return null;
    final clamped = charIndex.clamp(0, plainText.length - 1);
    final starts = <int>[
      clamped,
      for (var back = 1; back <= 3; back++)
        if (clamped - back >= 0) clamped - back,
    ];
    const maxLen = 9;
    for (final start in starts) {
      final cap = (plainText.length - start).clamp(1, maxLen);
      for (var len = cap; len >= 1; len--) {
        // Avoid single-hiragana particle stealing a match before trying longer
        final sub = plainText.substring(start, start + len);
        if (RegExp(r'^[\s。、,.!?！？「」『』（）()]+$').hasMatch(sub)) continue;
        final hit = await lookupSurface(sub);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  /// Extracts unique CJK ideographs (`U+4E00..U+9FFF`) in display order.
  static List<String> extractKanji(String text) {
    final seen = <String>{};
    final out = <String>[];
    for (final rune in text.runes) {
      if (rune >= 0x4E00 && rune <= 0x9FFF) {
        final ch = String.fromCharCode(rune);
        if (seen.add(ch)) out.add(ch);
      }
    }
    return out;
  }

  /// Searches words across kanji, kana reading, romaji, and English gloss.
  Future<List<DictWord>> searchWords(String rawQuery, {int limit = 30}) async {
    final q = rawQuery.trim();
    if (q.isEmpty) return const [];
    final lower = q.toLowerCase();
    final d = await db;

    final rows = await d.rawQuery(
      '''
      SELECT id, kanji, reading, romaji, gloss, jlpt, pitch,
        CASE
          WHEN kanji = ? OR reading = ? OR romaji = ? THEN 0
          WHEN kanji LIKE ? OR reading LIKE ? OR romaji LIKE ? THEN 1
          WHEN LOWER(gloss) LIKE ? THEN 2
          ELSE 3
        END AS rank
      FROM words
      WHERE kanji LIKE ?
         OR reading LIKE ?
         OR romaji LIKE ?
         OR LOWER(gloss) LIKE ?
      ORDER BY rank ASC, COALESCE(jlpt, 0) DESC, LENGTH(reading) ASC, id ASC
      LIMIT ?
      ''',
      [
        q,
        q,
        lower,
        '$q%',
        '$q%',
        '$lower%',
        '%$lower%',
        '%$q%',
        '%$q%',
        '%$lower%',
        '%$lower%',
        limit,
      ],
    );

    return rows.map(_mapWord).toList();
  }

  /// Searches kanji by character, meaning, or reading.
  Future<List<DictKanji>> searchKanji(String rawQuery, {int limit = 18}) async {
    final q = rawQuery.trim();
    if (q.isEmpty) return const [];
    final lower = q.toLowerCase();
    final d = await db;
    final chars = extractKanji(q);

    if (chars.isNotEmpty) {
      final placeholders = List.filled(chars.length, '?').join(',');
      final rows = await d.rawQuery(
        '''
        SELECT char, jlpt, onyomi, kunyomi, meanings, strokes, radicals
        FROM kanji
        WHERE char IN ($placeholders)
        ORDER BY jlpt DESC
        ''',
        chars,
      );
      return rows.map(_mapKanji).toList();
    }

    final rows = await d.rawQuery(
      '''
      SELECT char, jlpt, onyomi, kunyomi, meanings, strokes, radicals
      FROM kanji
      WHERE LOWER(meanings) LIKE ?
         OR onyomi LIKE ?
         OR kunyomi LIKE ?
      ORDER BY jlpt DESC, strokes ASC
      LIMIT ?
      ''',
      ['%$lower%', '%$q%', '%$q%', limit],
    );
    return rows.map(_mapKanji).toList();
  }

  /// Looks up Kanjium pitch accent (`reading`, `downstep`) for a Japanese word.
  Future<({String reading, int downstep})?> lookupPitch(
    String surface, {
    String? reading,
  }) async {
    final s = surface.trim();
    if (s.isEmpty) return null;
    final d = await db;

    if (reading != null && reading.trim().isNotEmpty) {
      final r = reading.trim();
      final exact = await d.query(
        'pitch_accents',
        columns: ['reading', 'pattern'],
        where: 'surface = ? AND reading = ?',
        whereArgs: [s, r],
        limit: 1,
      );
      if (exact.isNotEmpty) {
        final ds = int.tryParse(exact.first['pattern'] as String);
        if (ds != null) {
          return (reading: exact.first['reading'] as String, downstep: ds);
        }
      }
    }

    final bySurface = await d.query(
      'pitch_accents',
      columns: ['reading', 'pattern'],
      where: 'surface = ?',
      whereArgs: [s],
      limit: 1,
    );
    if (bySurface.isNotEmpty) {
      final ds = int.tryParse(bySurface.first['pattern'] as String);
      if (ds != null) {
        return (reading: bySurface.first['reading'] as String, downstep: ds);
      }
    }

    final byWord = await d.query(
      'words',
      columns: ['reading', 'pitch'],
      where: 'kanji = ? OR reading = ?',
      whereArgs: [s, s],
      limit: 1,
    );
    if (byWord.isNotEmpty && byWord.first['pitch'] != null) {
      final ds = int.tryParse('${byWord.first['pitch']}');
      if (ds != null) {
        return (reading: byWord.first['reading'] as String, downstep: ds);
      }
    }
    return null;
  }

  /// Finds up to [limit] short spoken Tatoeba phrases for an Anki card's text.
  Future<List<DictSentence>> spokenChunksForText(
    String text, {
    int limit = 3,
  }) async {
    final clean = text
        .replaceAll(RegExp(r'\{([^{}|]+)\|[^{}|]+\}'), r'$1')
        .replaceAll(RegExp(r'\[(sound|img):[^\]]+\]'), '')
        .trim();
    if (clean.isEmpty) return const [];

    final firstLine = clean
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty && l != '---', orElse: () => '');
    final d = await db;

    // 1. Direct sentence match containing the headword/phrase (skip overly long).
    if (firstLine.isNotEmpty && firstLine.runes.length <= 12) {
      final direct = await d.rawQuery(
        '''
        SELECT jp, en FROM sentences
        WHERE jp LIKE ? AND LENGTH(jp) <= 32
        ORDER BY LENGTH(jp) ASC
        LIMIT ?
        ''',
        ['%$firstLine%', limit],
      );
      if (direct.isNotEmpty) {
        return direct
            .map(
              (r) => DictSentence(jp: r['jp'] as String, en: r['en'] as String),
            )
            .toList();
      }
    }

    // 2. Fallback to primary kanji sentences.
    final kanji = extractKanji(clean);
    if (kanji.isEmpty) return const [];
    final byKanji = await d.rawQuery(
      '''
      SELECT s.jp, s.en
      FROM sentences s
      JOIN sentence_kanji sk ON sk.sentence_id = s.id
      WHERE sk.kanji = ? AND LENGTH(s.jp) <= 32
      ORDER BY LENGTH(s.jp) ASC
      LIMIT ?
      ''',
      [kanji.first, limit],
    );
    return byKanji
        .map((r) => DictSentence(jp: r['jp'] as String, en: r['en'] as String))
        .toList();
  }

  /// Fetches full metadata for a single kanji character.
  Future<DictKanji?> getKanji(String char) async {
    final d = await db;
    final rows = await d.query(
      'kanji',
      where: 'char = ?',
      whereArgs: [char],
      limit: 1,
    );
    return rows.isEmpty ? null : _mapKanji(rows.first);
  }

  /// Fetches all kanji for one JLPT level (`5` = N5 .. `1` = N1).
  Future<List<DictKanji>> kanjiByJlpt(int level) async {
    final d = await db;
    final rows = await d.query(
      'kanji',
      where: 'jlpt = ?',
      whereArgs: [level],
      orderBy: 'strokes ASC, char ASC',
    );
    return rows.map(_mapKanji).toList();
  }

  /// Total kanji counts per JLPT level (`{5: 79, 4: 167, ...}`).
  Future<Map<int, int>> jlptCounts() async {
    final d = await db;
    final rows = await d.rawQuery(
      'SELECT jlpt, COUNT(*) AS cnt FROM kanji GROUP BY jlpt',
    );
    return {
      for (final r in rows) (r['jlpt'] as int): (r['cnt'] as int),
    };
  }

  /// Example sentences linked to a specific word id, falling back to kanji
  /// matches when the word has no direct Tatoeba link.
  Future<List<DictSentence>> examplesForWord(
    DictWord word, {
    int limit = 4,
  }) async {
    final d = await db;
    final direct = await d.rawQuery(
      '''
      SELECT s.jp, s.en
      FROM sentences s
      JOIN word_sentence ws ON ws.sentence_id = s.id
      WHERE ws.word_id = ?
      LIMIT ?
      ''',
      [word.id, limit],
    );
    if (direct.isNotEmpty) {
      return direct
          .map((r) => DictSentence(jp: r['jp'] as String, en: r['en'] as String))
          .toList();
    }

    final needle = word.headword;
    final fallback = await d.rawQuery(
      'SELECT jp, en FROM sentences WHERE jp LIKE ? LIMIT ?',
      ['%$needle%', limit],
    );
    return fallback
        .map((r) => DictSentence(jp: r['jp'] as String, en: r['en'] as String))
        .toList();
  }

  /// Example sentences containing a specific kanji character.
  Future<List<DictSentence>> examplesForKanji(
    String char, {
    int limit = 4,
  }) async {
    final d = await db;
    final rows = await d.rawQuery(
      '''
      SELECT s.jp, s.en
      FROM sentences s
      JOIN sentence_kanji sk ON sk.sentence_id = s.id
      WHERE sk.kanji = ?
      LIMIT ?
      ''',
      [char, limit],
    );
    return rows
        .map((r) => DictSentence(jp: r['jp'] as String, en: r['en'] as String))
        .toList();
  }

  /// Words containing a given kanji, sorted by JLPT & simplicity.
  Future<List<DictWord>> wordsForKanji(String char, {int limit = 6}) async {
    final d = await db;
    final rows = await d.rawQuery(
      '''
      SELECT id, kanji, reading, romaji, gloss, jlpt, pitch
      FROM words
      WHERE kanji LIKE ?
      ORDER BY COALESCE(jlpt, 0) DESC, LENGTH(kanji) ASC
      LIMIT ?
      ''',
      ['%$char%', limit],
    );
    return rows.map(_mapWord).toList();
  }

  /// KanjiVG SVG `d` stroke path strings (`0..109` viewBox) for one kana glyph.
  Future<List<String>> kanaStrokes(String glyph) async {
    final d = await db;
    final rows = await d.query(
      'kana_strokes',
      columns: ['paths_json'],
      where: 'glyph = ?',
      whereArgs: [glyph],
      limit: 1,
    );
    if (rows.isEmpty) return const [];
    final raw = jsonDecode(rows.first['paths_json'] as String) as List<dynamic>;
    return raw.cast<String>();
  }

  /// Loads all 92 kana stroke sets in one query for fast switching in Kana Lab.
  Future<Map<String, List<String>>> allKanaStrokes() async {
    final d = await db;
    final rows = await d.query('kana_strokes');
    return {
      for (final r in rows)
        r['glyph'] as String:
            (jsonDecode(r['paths_json'] as String) as List<dynamic>)
                .cast<String>(),
    };
  }

  static DictWord _mapWord(Map<String, Object?> r) {
    final rawPitch = r['pitch'];
    return DictWord(
      id: r['id'] as int,
      kanji: r['kanji'] as String?,
      reading: r['reading'] as String,
      romaji: r['romaji'] as String,
      gloss: r['gloss'] as String,
      jlpt: r['jlpt'] as int?,
      pitch: rawPitch == null ? null : int.tryParse('$rawPitch'),
    );
  }

  static DictKanji _mapKanji(Map<String, Object?> r) {
    final radRaw = (r['radicals'] as String?) ?? '';
    return DictKanji(
      char: r['char'] as String,
      jlpt: r['jlpt'] as int,
      onyomi: (r['onyomi'] as String?) ?? '',
      kunyomi: (r['kunyomi'] as String?) ?? '',
      meanings: r['meanings'] as String,
      strokes: r['strokes'] as int? ?? 0,
      radicals: radRaw.trim().isEmpty ? const [] : radRaw.trim().split(' '),
    );
  }
}

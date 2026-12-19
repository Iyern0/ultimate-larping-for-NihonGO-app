import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../services/fsrs.dart';
import 'anki/models.dart';
import 'anki/template.dart';
import 'dictionary_db.dart';

/// Single SQLite database for user state, imported Anki decks, FSRS-5 review
/// logs, hybrid JLPT kanji progress, and grammar completion. Everything stays
/// local and offline.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _cache;
  Future<Database>? _opening;

  @visibleForTesting
  String? testDbPath;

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

  Future<String> _resolveDbPath() async {
    if (testDbPath != null) return testDbPath!;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        final supportDir = await getApplicationSupportDirectory();
        await supportDir.create(recursive: true);
        return p.join(supportDir.path, 'koe.db');
      } catch (_) {
        // Pure-Dart FFI tests run without ServicesBinding initialized.
      }
    }
    return p.join(await getDatabasesPath(), 'koe.db');
  }

  Future<Database> _open() async {
    try {
      final path = await _resolveDbPath();
      final opened = await openDatabase(
        path,
        version: 6,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: _createSchema,
        onUpgrade: (d, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createVocabTable(d);
          if (oldVersion < 3) {
            await _createDrillTable(d, 'naturalness_state');
            await _createDrillTable(d, 'grammar_state');
          }
          if (oldVersion < 4) await _createAnkiTables(d);
          if (oldVersion < 5) await _cleanExistingAnkiCards(d);
          if (oldVersion < 6) await _migrateToV6(d);
        },
      );
      _cache = opened;
      return opened;
    } finally {
      _opening = null;
    }
  }

  Future<void> _createSchema(Database d, int version) async {
    await d.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await d.execute('''
      CREATE TABLE kana_state (
        id TEXT PRIMARY KEY,
        script TEXT NOT NULL,
        seen INTEGER NOT NULL DEFAULT 0,
        streak INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER,
        last_seen_at INTEGER
      )
    ''');
    await d.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day_index INTEGER NOT NULL,
        started_at INTEGER NOT NULL,
        completed_at INTEGER,
        minutes_planned INTEGER NOT NULL,
        minutes_spoken INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await d.execute('''
      CREATE TABLE errors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        utterance TEXT NOT NULL,
        said TEXT NOT NULL,
        better TEXT NOT NULL,
        category TEXT NOT NULL,
        times_seen INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        next_review_at INTEGER NOT NULL
      )
    ''');
    await d.execute('CREATE INDEX idx_kana_due ON kana_state(due_at)');
    await _createVocabTable(d);
    await _createDrillTable(d, 'naturalness_state');
    await _createDrillTable(d, 'grammar_state');
    await _createAnkiTables(d);
    await _createV6Tables(d);
  }

  Future<void> _createDrillTable(Database d, String name) async {
    await d.execute('''
      CREATE TABLE IF NOT EXISTS $name (
        id TEXT PRIMARY KEY,
        seen INTEGER NOT NULL DEFAULT 0,
        streak INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER,
        last_seen_at INTEGER
      )
    ''');
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_${name}_due ON $name(due_at)',
    );
  }

  Future<void> _createVocabTable(Database d) async {
    await d.execute('''
      CREATE TABLE IF NOT EXISTS vocab_state (
        id TEXT PRIMARY KEY,
        seen INTEGER NOT NULL DEFAULT 0,
        streak INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER,
        last_seen_at INTEGER
      )
    ''');
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_vocab_due ON vocab_state(due_at)',
    );
  }

  Future<void> _createAnkiTables(Database d) async {
    await d.execute('''
      CREATE TABLE IF NOT EXISTS decks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        source_file TEXT,
        imported_at INTEGER NOT NULL,
        card_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await d.execute('''
      CREATE TABLE IF NOT EXISTS anki_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
        guid TEXT,
        fields TEXT NOT NULL,
        tags TEXT
      )
    ''');
    await d.execute('''
      CREATE TABLE IF NOT EXISTS anki_cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL REFERENCES anki_notes(id) ON DELETE CASCADE,
        deck_id INTEGER NOT NULL,
        ordinal INTEGER NOT NULL,
        front TEXT NOT NULL,
        back TEXT NOT NULL,
        simplified INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await d.execute('''
      CREATE TABLE IF NOT EXISTS anki_state (
        id TEXT PRIMARY KEY,
        seen INTEGER NOT NULL DEFAULT 0,
        streak INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER,
        last_seen_at INTEGER
      )
    ''');
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_anki_state_due ON anki_state(due_at)',
    );
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_anki_cards_deck ON anki_cards(deck_id)',
    );
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_anki_notes_deck ON anki_notes(deck_id)',
    );
  }

  Future<void> _createV6Tables(Database d) async {
    await d.execute('''
      CREATE TABLE IF NOT EXISTS card_state (
        deck TEXT NOT NULL,
        card_id TEXT NOT NULL,
        state INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER,
        stability REAL NOT NULL DEFAULT 0,
        difficulty REAL NOT NULL DEFAULT 0,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        learning_step INTEGER NOT NULL DEFAULT 0,
        last_review_at INTEGER,
        suspended INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (deck, card_id)
      )
    ''');
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_card_state_due ON card_state (deck, suspended, due_at)',
    );

    await d.execute('''
      CREATE TABLE IF NOT EXISTS revlog (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        deck TEXT NOT NULL,
        card_id TEXT NOT NULL,
        grade INTEGER NOT NULL,
        reviewed_at INTEGER NOT NULL,
        elapsed_days REAL NOT NULL,
        scheduled_days REAL NOT NULL,
        state_before INTEGER NOT NULL,
        stability_before REAL,
        stability_after REAL,
        difficulty_before REAL,
        difficulty_after REAL
      )
    ''');
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_revlog_card ON revlog (deck, card_id, reviewed_at)',
    );
    await d.execute(
      'CREATE INDEX IF NOT EXISTS idx_revlog_time ON revlog (reviewed_at)',
    );

    await d.execute('''
      CREATE TABLE IF NOT EXISTS kanji_progress (
        char TEXT PRIMARY KEY,
        source TEXT NOT NULL,
        learned_at INTEGER NOT NULL
      )
    ''');

    await d.execute('''
      CREATE TABLE IF NOT EXISTS grammar_progress (
        pattern_id TEXT PRIMARY KEY,
        tier TEXT NOT NULL,
        completed_at INTEGER NOT NULL
      )
    ''');
  }

  /// v4 -> v5: strip raw template HTML left behind in already-imported cards.
  Future<void> _cleanExistingAnkiCards(Database d) async {
    final rows = await d.query('anki_cards', columns: ['id', 'front', 'back']);
    if (rows.isEmpty) return;
    final batch = d.batch();
    var updates = 0;
    for (final row in rows) {
      final id = row['id'] as int;
      final front = row['front'] as String? ?? '';
      final back = row['back'] as String? ?? '';
      final cleanedFront = cleanAnkiHtml(front).text;
      final cleanedBack = cleanAnkiHtml(back).text;
      if (cleanedFront != front || cleanedBack != back) {
        batch.update(
          'anki_cards',
          {'front': cleanedFront, 'back': cleanedBack},
          where: 'id = ?',
          whereArgs: [id],
        );
        updates++;
      }
    }
    if (updates > 0) {
      await batch.commit(noResult: true);
    }
  }

  /// v5 -> v6: create FSRS-5, kanji, and grammar tables, then migrate legacy
  /// card rows idempotently while keeping `due_at` verbatim and leaving legacy
  /// tables intact.
  Future<void> _migrateToV6(Database d) async {
    await _createV6Tables(d);
    const seedStability = [1.0, 3.0, 7.0, 14.0, 30.0];

    Future<void> migrateSimple(String table, String deckName) async {
      final rows = await d.query(table);
      if (rows.isEmpty) return;
      final batch = d.batch();
      for (final r in rows) {
        final seen = (r['seen'] as int?) ?? 0;
        final streak = (r['streak'] as int?) ?? 0;
        final lapses = (r['lapses'] as int?) ?? 0;
        final dueAt = r['due_at'] as int?;
        final lastSeenAt = r['last_seen_at'] as int?;
        final isReview = seen > 0;
        final stability = isReview
            ? seedStability[math.min(streak, seedStability.length - 1)]
            : 0.0;
        batch.insert(
          'card_state',
          {
            'deck': deckName,
            'card_id': r['id'] as String,
            'state': isReview ? 2 : 0,
            'due_at': dueAt,
            'stability': stability,
            'difficulty': isReview ? 5.0 : 0.0,
            'reps': seen,
            'lapses': lapses,
            'learning_step': 0,
            'last_review_at': lastSeenAt,
            'suspended': 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    }

    await migrateSimple('kana_state', 'kana');
    await migrateSimple('vocab_state', 'vocab');
    await migrateSimple('naturalness_state', 'naturalness');
    await migrateSimple('grammar_state', 'grammar');

    // Anki cards map to `anki:<deckId>`.
    final ankiRows = await d.rawQuery('''
      SELECT c.id AS card_id, c.deck_id AS deck_id,
             COALESCE(s.seen, 0) AS seen,
             COALESCE(s.streak, 0) AS streak,
             COALESCE(s.lapses, 0) AS lapses,
             s.due_at AS due_at,
             s.last_seen_at AS last_seen_at
      FROM anki_cards c
      LEFT JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
    ''');
    if (ankiRows.isNotEmpty) {
      final batch = d.batch();
      for (final r in ankiRows) {
        final seen = (r['seen'] as int?) ?? 0;
        final streak = (r['streak'] as int?) ?? 0;
        final lapses = (r['lapses'] as int?) ?? 0;
        final dueAt = r['due_at'] as int?;
        final lastSeenAt = r['last_seen_at'] as int?;
        final isReview = seen > 0;
        final stability = isReview
            ? seedStability[math.min(streak, seedStability.length - 1)]
            : 0.0;
        batch.insert(
          'card_state',
          {
            'deck': 'anki:${r['deck_id']}',
            'card_id': '${r['card_id']}',
            'state': isReview ? 2 : 0,
            'due_at': dueAt,
            'stability': stability,
            'difficulty': isReview ? 5.0 : 0.0,
            'reps': seen,
            'lapses': lapses,
            'learning_step': 0,
            'last_review_at': lastSeenAt,
            'suspended': 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    }
  }

  // ---------------------------------------------------------------- settings

  Future<String?> getSetting(String key) async {
    final rows = await (await db).query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    await (await db).insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<bool> getBoolSetting(String key, {required bool defaultValue}) async {
    final raw = await getSetting(key);
    if (raw == null) return defaultValue;
    return raw == '1' || raw.toLowerCase() == 'true';
  }

  Future<void> setBoolSetting(String key, bool value) =>
      setSetting(key, value ? '1' : '0');

  Future<double> getDoubleSetting(
    String key, {
    required double defaultValue,
  }) async {
    final raw = await getSetting(key);
    if (raw == null) return defaultValue;
    return double.tryParse(raw) ?? defaultValue;
  }

  Future<int> getIntSetting(String key, {required int defaultValue}) async {
    final raw = await getSetting(key);
    if (raw == null) return defaultValue;
    return int.tryParse(raw) ?? defaultValue;
  }

  Future<int> dayIndex() async {
    final stored = await getSetting('start_date');
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    if (stored == null) {
      await setSetting(
        'start_date',
        DateTime(now.year, now.month, now.day).toIso8601String(),
      );
      return 0;
    }
    final parsed = DateTime.parse(stored);
    final startUtc = DateTime.utc(parsed.year, parsed.month, parsed.day);
    final diff = todayUtc.difference(startUtc).inDays;
    return diff < 0 ? 0 : diff;
  }

  // -------------------------------------------------------------------- kana

  Future<List<String>> dueKana(String script, {int limit = 10}) async {
    final prefix = script == 'katakana' ? 'k-%' : 'h-%';
    final rows = await (await db).rawQuery(
      '''
      SELECT card_id FROM card_state
      WHERE deck = 'kana'
        AND card_id LIKE ?
        AND suspended = 0
        AND (due_at IS NULL OR due_at <= ?)
      ORDER BY (CASE WHEN reps > 0 THEN 0 ELSE 1 END) ASC,
        COALESCE(due_at, 0) ASC,
        COALESCE(last_review_at, 0) ASC
      LIMIT ?
      ''',
      [prefix, DateTime.now().millisecondsSinceEpoch, limit],
    );
    return rows.map((r) => r['card_id'] as String).toList();
  }

  Future<void> seedKana(Iterable<String> ids, String script) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.insert(
        'kana_state',
        {'id': id, 'script': script},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      batch.insert(
        'card_state',
        {'deck': 'kana', 'card_id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> recordKana(String id, {required bool correct}) async {
    await _recordLegacyMirror(table: 'kana_state', id: id, correct: correct);
    await _recordCardStateSimple(
      deck: 'kana',
      cardId: id,
      grade: correct ? FsrsGrade.good : FsrsGrade.again,
    );
  }

  Future<({int seen, int solid, int total})> kanaProgress(String script) async {
    final d = await db;
    final prefix = script == 'katakana' ? 'k-%' : 'h-%';
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            where == null
                ? "SELECT COUNT(*) FROM card_state WHERE deck = 'kana' AND card_id LIKE ?"
                : "SELECT COUNT(*) FROM card_state WHERE deck = 'kana' AND card_id LIKE ? AND $where",
            [prefix],
          ),
        ) ??
        0;
    return (
      seen: await count('reps > 0'),
      solid: await count('reps >= 2 AND lapses = 0 OR state = 2'),
      total: await count(null),
    );
  }

  /// Combined Hiragana + Katakana mastery count out of 92.
  Future<({int mastered, int total})> totalKanaMastery() async {
    final d = await db;
    final total = Sqflite.firstIntValue(
          await d.rawQuery(
            "SELECT COUNT(*) FROM card_state WHERE deck = 'kana'",
          ),
        ) ??
        0;
    final mastered = Sqflite.firstIntValue(
          await d.rawQuery(
            "SELECT COUNT(*) FROM card_state WHERE deck = 'kana' AND (state = 2 OR reps >= 2)",
          ),
        ) ??
        0;
    return (mastered: mastered, total: total == 0 ? 92 : total);
  }

  // ------------------------------------------------------- legacy drills/vocab

  Future<List<String>> dueVocab({int limit = 10}) =>
      _dueSimple('vocab_state', limit: limit);

  Future<void> seedVocab(Iterable<String> ids) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.insert(
        'vocab_state',
        {'id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      batch.insert(
        'card_state',
        {'deck': 'vocab', 'card_id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> recordVocab(String id, {required bool correct}) =>
      _recordLegacyMirror(table: 'vocab_state', id: id, correct: correct);

  Future<({int seen, int solid, int total})> vocabProgress() =>
      drillProgress('vocab_state');

  Future<List<String>> dueDrill(String table, {int limit = 10}) =>
      _dueSimple(table, limit: limit);

  Future<List<String>> _dueSimple(String table, {int limit = 10}) async {
    final rows = await (await db).rawQuery(
      '''
      SELECT id FROM $table
      WHERE due_at IS NULL OR due_at <= ?
      ORDER BY (CASE WHEN seen > 0 THEN 0 ELSE 1 END) ASC,
        COALESCE(due_at, 0) ASC,
        COALESCE(last_seen_at, 0) ASC
      LIMIT ?
      ''',
      [DateTime.now().millisecondsSinceEpoch, limit],
    );
    return rows.map((r) => r['id'] as String).toList();
  }

  Future<void> seedDrill(String table, Iterable<String> ids) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.insert(
        table,
        {'id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> recordDrill(String table, String id, {required bool correct}) =>
      _recordLegacyMirror(table: table, id: id, correct: correct);

  Future<({int seen, int solid, int total})> drillProgress(String table) async {
    final d = await db;
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            where == null
                ? 'SELECT COUNT(*) FROM $table'
                : 'SELECT COUNT(*) FROM $table WHERE $where',
          ),
        ) ??
        0;
    return (
      seen: await count('seen > 0'),
      solid: await count('streak >= 2'),
      total: await count(null),
    );
  }

  Future<void> _recordLegacyMirror({
    required String table,
    required String id,
    required bool correct,
  }) async {
    final d = await db;
    await d.transaction((txn) async {
      final rows = await txn.query(
        table,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      final current = rows.isEmpty ? null : rows.first;
      final streak = (current?['streak'] as int? ?? 0);
      final lapses = (current?['lapses'] as int? ?? 0);
      const ladderDays = [1, 3, 7, 14, 30];
      final nextStreak = correct ? (streak + 1) : 0;
      final step = nextStreak.clamp(1, ladderDays.length).toInt() - 1;
      final interval = correct ? ladderDays[step] : 0;
      final now = DateTime.now();

      final values = <String, Object?>{
        'seen': (current?['seen'] as int? ?? 0) + 1,
        'streak': nextStreak,
        'lapses': correct ? lapses : lapses + 1,
        'due_at': now.add(Duration(days: interval)).millisecondsSinceEpoch,
        'last_seen_at': now.millisecondsSinceEpoch,
      };
      if (current == null) {
        await txn.insert(table, {'id': id, ...values});
      } else {
        await txn.update(table, values, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<void> _recordCardStateSimple({
    required String deck,
    required String cardId,
    required FsrsGrade grade,
  }) async {
    final d = await db;
    final now = DateTime.now();
    await d.transaction((txn) async {
      final existing = await txn.query(
        'card_state',
        where: 'deck = ? AND card_id = ?',
        whereArgs: [deck, cardId],
        limit: 1,
      );
      final card = existing.isEmpty
          ? const FsrsCardState.fresh()
          : cardStateFromRow(existing.first);
      final res = Fsrs.review(
        card: card,
        grade: grade,
        now: now,
        applyFuzz: false,
      );
      await txn.insert(
        'card_state',
        cardStateToRow(deck, cardId, res.nextState),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert('revlog', {
        'deck': deck,
        'card_id': cardId,
        'grade': grade.value,
        'reviewed_at': now.millisecondsSinceEpoch,
        'elapsed_days': res.elapsedDays,
        'scheduled_days': res.scheduledDays,
        'state_before': card.state.value,
        'stability_before': card.stability,
        'stability_after': res.nextState.stability,
        'difficulty_before': card.difficulty,
        'difficulty_after': res.nextState.difficulty,
      });
    });
  }

  // ---------------------------------------------------------------- words

  /// Grades one vocabulary word into the shared `card_state` deck `word`.
  Future<void> recordWord(String id, FsrsGrade grade) async {
    await _recordCardStateSimple(deck: 'word', cardId: id, grade: grade);
  }

  Future<Set<String>> seenWordIds() async {
    final rows = await (await db)
        .query('card_state', columns: ['card_id'], where: "deck = 'word'");
    return {for (final row in rows) row['card_id'] as String};
  }

  Future<int> wordsDue() async {
    final rows = await (await db).rawQuery(
      "SELECT COUNT(*) AS n FROM card_state WHERE deck = 'word' AND due_at IS NOT NULL AND due_at <= ?",
      [DateTime.now().millisecondsSinceEpoch],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  // ---------------------------------------------------------------- sessions

  Future<int> startSession({required int dayIndex, required int minutes}) async {
    return (await db).insert('sessions', {
      'day_index': dayIndex,
      'started_at': DateTime.now().millisecondsSinceEpoch,
      'minutes_planned': minutes,
    });
  }

  Future<void> completeSession(int id, {int spokenMinutes = 0}) async {
    await (await db).update(
      'sessions',
      {
        'completed_at': DateTime.now().millisecondsSinceEpoch,
        'minutes_spoken': spokenMinutes,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> streakDays() async {
    final rows = await (await db).query(
      'sessions',
      columns: ['completed_at'],
      where: 'completed_at IS NOT NULL',
      orderBy: 'completed_at DESC',
    );
    if (rows.isEmpty) return 0;

    final days = <DateTime>{};
    for (final r in rows) {
      final t = DateTime.fromMillisecondsSinceEpoch(r['completed_at'] as int);
      days.add(DateTime(t.year, t.month, t.day));
    }

    final now = DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    if (!days.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(cursor)) return 0;
    }
    var streak = 0;
    while (days.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Future<int> totalSessions() async {
    final d = await db;
    return Sqflite.firstIntValue(
          await d.rawQuery(
            'SELECT COUNT(*) FROM sessions WHERE completed_at IS NOT NULL',
          ),
        ) ??
        0;
  }

  // ------------------------------------------------------------- anki decks

  Future<List<int>> deckIdsByName(String name) async {
    final d = await db;
    final rows = await d.query(
      'decks',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [name],
    );
    return rows.map((r) => r['id'] as int).toList();
  }

  Future<
      List<
          ({
            int id,
            String name,
            String? sourceFile,
            int importedAt,
            int total,
            int studied,
            int fresh,
            int due,
          })>> deckSummaries() async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = await d.rawQuery(
      '''
      SELECT k.id, k.name, k.source_file, k.imported_at,
        (SELECT COUNT(*) FROM anki_cards c WHERE c.deck_id = k.id) AS total,
        (SELECT COUNT(*) FROM anki_cards c
           JOIN card_state s ON s.deck = ('anki:' || k.id) AND s.card_id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.reps > 0) AS studied,
        (SELECT COUNT(*) FROM anki_cards c
           JOIN card_state s ON s.deck = ('anki:' || k.id) AND s.card_id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.reps = 0) AS fresh,
        (SELECT COUNT(*) FROM anki_cards c
           JOIN card_state s ON s.deck = ('anki:' || k.id) AND s.card_id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.reps > 0 AND s.suspended = 0
             AND (s.due_at IS NULL OR s.due_at <= ?)) AS due
      FROM decks k
      ORDER BY k.imported_at DESC, k.id DESC
      ''',
      [now],
    );
    return rows
        .map(
          (r) => (
            id: r['id'] as int,
            name: r['name'] as String,
            sourceFile: r['source_file'] as String?,
            importedAt: r['imported_at'] as int? ?? 0,
            total: r['total'] as int? ?? 0,
            studied: r['studied'] as int? ?? 0,
            fresh: r['fresh'] as int? ?? 0,
            due: r['due'] as int? ?? 0,
          ),
        )
        .toList();
  }

  /// Due Anki cards for [deckId]: due/in-session learning cards first, then
  /// unseen cards.
  Future<List<Map<String, Object?>>> dueAnkiCards(
    int deckId, {
    int limit = 10,
  }) async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final learnAhead = now + const Duration(minutes: 20).inMilliseconds;
    return d.rawQuery(
      '''
      SELECT c.id, c.front, c.back, c.simplified
      FROM anki_cards c
      JOIN card_state s
        ON s.deck = ? AND s.card_id = CAST(c.id AS TEXT)
      WHERE c.deck_id = ?
        AND s.suspended = 0
        AND (
          s.due_at IS NULL
          OR s.due_at <= ?
          OR (s.state IN (1, 3) AND s.due_at <= ?)
        )
      ORDER BY (CASE WHEN s.reps > 0 THEN 0 ELSE 1 END) ASC,
        COALESCE(s.due_at, 0) ASC,
        c.id ASC
      LIMIT ?
      ''',
      ['anki:$deckId', deckId, now, learnAhead, limit],
    );
  }

  Future<void> recordAnkiCard(int cardId, {required bool correct}) async {
    final d = await db;
    final rows = await d.query(
      'anki_cards',
      columns: ['deck_id'],
      where: 'id = ?',
      whereArgs: [cardId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final deckId = rows.first['deck_id'] as int;
    await _recordCardStateSimple(
      deck: 'anki:$deckId',
      cardId: '$cardId',
      grade: correct ? FsrsGrade.good : FsrsGrade.again,
    );
  }

  Future<({int seen, int solid, int total})> ankiProgress(int deckId) async {
    final d = await db;
    final deckKey = 'anki:$deckId';
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            '''
            SELECT COUNT(*) FROM anki_cards c
            JOIN card_state s ON s.deck = ? AND s.card_id = CAST(c.id AS TEXT)
            WHERE c.deck_id = ?${where == null ? '' : ' AND $where'}
            ''',
            [deckKey, deckId],
          ),
        ) ??
        0;
    return (
      seen: await count('s.reps > 0'),
      solid: await count('s.state = 2'),
      total: await count(null),
    );
  }

  Future<({int deckCount, int seen, int solid, int total})>
      totalAnkiProgress() async {
    final d = await db;
    Future<int> count(String sql) async =>
        Sqflite.firstIntValue(await d.rawQuery(sql)) ?? 0;
    final deckCount = await count('SELECT COUNT(*) FROM decks');
    if (deckCount == 0) {
      return (deckCount: 0, seen: 0, solid: 0, total: 0);
    }
    return (
      deckCount: deckCount,
      seen: await count(
        "SELECT COUNT(*) FROM card_state WHERE deck LIKE 'anki:%' AND reps > 0",
      ),
      solid: await count(
        "SELECT COUNT(*) FROM card_state WHERE deck LIKE 'anki:%' AND state = 2",
      ),
      total: await count('SELECT COUNT(*) FROM anki_cards'),
    );
  }

  Future<int> replaceDeck(AnkiImportDeck deck) async {
    final d = await db;
    final importedAt = DateTime.now().millisecondsSinceEpoch;
    return d.transaction((txn) async {
      final existing = await txn.query(
        'decks',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [deck.name],
      );
      for (final row in existing) {
        final oldId = row['id'] as int;
        await txn.delete(
          'card_state',
          where: 'deck = ?',
          whereArgs: ['anki:$oldId'],
        );
        await txn.rawDelete(
          'DELETE FROM anki_state WHERE id IN '
          '(SELECT CAST(id AS TEXT) FROM anki_cards WHERE deck_id = ?)',
          [oldId],
        );
        await txn.delete('decks', where: 'id = ?', whereArgs: [oldId]);
      }

      final deckId = await txn.insert('decks', {
        'name': deck.name,
        'source_file': deck.sourceFile,
        'imported_at': importedAt,
        'card_count': deck.cardCount,
      });

      final deckKey = 'anki:$deckId';
      for (final note in deck.notes) {
        final noteId = await txn.insert('anki_notes', {
          'deck_id': deckId,
          'guid': note.guid,
          'fields': jsonEncode(note.fields),
          'tags': note.tags,
        });
        for (final card in note.cards) {
          final cardId = await txn.insert('anki_cards', {
            'note_id': noteId,
            'deck_id': deckId,
            'ordinal': card.ordinal,
            'front': card.front,
            'back': card.back,
            'simplified': card.simplified ? 1 : 0,
          });
          await txn.insert('anki_state', {'id': '$cardId'});
          await txn.insert('card_state', {
            'deck': deckKey,
            'card_id': '$cardId',
          });
        }
      }
      return deckId;
    });
  }

  Future<void> deleteDeck(int deckId) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete(
        'card_state',
        where: 'deck = ?',
        whereArgs: ['anki:$deckId'],
      );
      await txn.rawDelete(
        'DELETE FROM anki_state WHERE id IN '
        '(SELECT CAST(id AS TEXT) FROM anki_cards WHERE deck_id = ?)',
        [deckId],
      );
      await txn.delete('decks', where: 'id = ?', whereArgs: [deckId]);
    });
  }

  // ------------------------------------------------ hybrid kanji progress

  /// Returns `char -> source` (`'manual'` or `'anki_easy'`).
  Future<Map<String, String>> learnedKanji() async {
    final rows = await (await db).query(
      'kanji_progress',
      columns: ['char', 'source'],
    );
    return {
      for (final r in rows) (r['char'] as String): (r['source'] as String),
    };
  }

  Future<void> markKanjiLearned(
    String char, {
    String source = 'manual',
  }) async {
    final d = await db;
    await d.insert(
      'kanji_progress',
      {
        'char': char,
        'source': source,
        'learned_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: source == 'manual'
          ? ConflictAlgorithm.replace
          : ConflictAlgorithm.ignore,
    );
  }

  Future<void> unmarkKanji(String char) async {
    await (await db).delete(
      'kanji_progress',
      where: 'char = ?',
      whereArgs: [char],
    );
  }

  /// Extracts unique CJK kanji from [text] and marks any unlearned kanji with
  /// [source]. Returns the list of newly marked kanji characters.
  Future<List<String>> markKanjiFromText(
    String text, {
    String source = 'anki_easy',
  }) =>
      markKanjiChars(DictionaryDatabase.extractKanji(text), source: source);

  /// Marks only the explicitly provided unlearned kanji characters in
  /// `kanji_progress` and returns the newly added characters.
  Future<List<String>> markKanjiChars(
    Iterable<String> chars, {
    String source = 'anki_easy',
  }) async {
    final unique = <String>{
      for (final c in chars)
        if (c.trim().isNotEmpty) c.trim(),
    };
    if (unique.isEmpty) return const [];
    final existing = await learnedKanji();
    final added = <String>[];
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = d.batch();
    for (final ch in unique) {
      if (!existing.containsKey(ch)) {
        added.add(ch);
        batch.insert(
          'kanji_progress',
          {'char': ch, 'source': source, 'learned_at': now},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
    if (added.isNotEmpty) {
      await batch.commit(noResult: true);
    }
    return added;
  }

  // --------------------------------------------------- heatmap / smart queue

  /// Daily review counts from `revlog` keyed by local `YYYY-MM-DD` date.
  Future<Map<String, int>> dailyReviewCounts({int days = 84}) async {
    final d = await db;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days - 1));
    final rows = await d.query(
      'revlog',
      columns: ['reviewed_at'],
      where: 'reviewed_at >= ?',
      whereArgs: [start.millisecondsSinceEpoch],
    );
    final counts = <String, int>{};
    for (final r in rows) {
      final dt = DateTime.fromMillisecondsSinceEpoch(r['reviewed_at'] as int);
      final key =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  /// Due/in-session learning cards first; unseen cards optionally ordered by
  /// MorphMan-style `i+1` familiarity (fewest unknown kanji, shorter fronts).
  Future<List<Map<String, Object?>>> dueAnkiCardsSmart(
    int deckId, {
    int limit = 25,
    bool smartOrder = true,
  }) async {
    if (!smartOrder) {
      return dueAnkiCards(deckId, limit: limit);
    }
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final learnAhead = now + const Duration(minutes: 20).inMilliseconds;

    final dueRows = await d.rawQuery(
      '''
      SELECT c.id, c.front, c.back, c.simplified
      FROM anki_cards c
      JOIN card_state s
        ON s.deck = ? AND s.card_id = CAST(c.id AS TEXT)
      WHERE c.deck_id = ?
        AND s.suspended = 0
        AND (
          (s.reps > 0 AND (s.due_at IS NULL OR s.due_at <= ?))
          OR (s.state IN (1, 3) AND s.due_at <= ?)
        )
      ORDER BY COALESCE(s.due_at, 0) ASC, c.id ASC
      LIMIT ?
      ''',
      ['anki:$deckId', deckId, now, learnAhead, limit],
    );

    final remaining = limit - dueRows.length;
    if (remaining <= 0) return dueRows;

    final freshRows = await d.rawQuery(
      '''
      SELECT c.id, c.front, c.back, c.simplified
      FROM anki_cards c
      JOIN card_state s
        ON s.deck = ? AND s.card_id = CAST(c.id AS TEXT)
      WHERE c.deck_id = ?
        AND s.suspended = 0
        AND s.reps = 0
        AND s.state = 0
      ORDER BY c.id ASC
      LIMIT 200
      ''',
      ['anki:$deckId', deckId],
    );
    if (freshRows.isEmpty) return dueRows;

    final knownKanji = (await learnedKanji()).keys.toSet();
    final scored = <({Map<String, Object?> row, int unknownKanji, int len, int id})>[];
    for (final r in freshRows) {
      final front = (r['front'] as String?) ?? '';
      final plainFront = front.replaceAll(RegExp(r'\{([^{}|]+)\|[^{}|]+\}'), r'$1');
      final kanji = DictionaryDatabase.extractKanji(plainFront);
      final unknown = kanji.where((k) => !knownKanji.contains(k)).length;
      scored.add((
        row: r,
        unknownKanji: unknown,
        len: plainFront.runes.length,
        id: r['id'] as int,
      ));
    }
    scored.sort((a, b) {
      // Prioritize i+1 (0 or 1 unknown kanji), then fewest unknowns, then shorter.
      final aBucket = a.unknownKanji <= 1 ? 0 : a.unknownKanji;
      final bBucket = b.unknownKanji <= 1 ? 0 : b.unknownKanji;
      if (aBucket != bBucket) return aBucket.compareTo(bBucket);
      if (a.unknownKanji != b.unknownKanji) {
        return a.unknownKanji.compareTo(b.unknownKanji);
      }
      if (a.len != b.len) return a.len.compareTo(b.len);
      return a.id.compareTo(b.id);
    });

    return [
      ...dueRows,
      ...scored.take(remaining).map((e) => e.row),
    ];
  }

  // ------------------------------------------------ deck browser & custom add

  Future<List<Map<String, Object?>>> deckCards(
    int deckId, {
    String query = '',
    String filter = 'all',
    int limit = 200,
  }) async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final q = query.trim();
    final whereParts = <String>['c.deck_id = ?'];
    final args = <Object?>['anki:$deckId', deckId];

    if (q.isNotEmpty) {
      whereParts.add('(c.front LIKE ? OR c.back LIKE ?)');
      args.addAll(['%$q%', '%$q%']);
    }

    switch (filter) {
      case 'due':
        whereParts.add(
          's.suspended = 0 AND s.reps > 0 AND (s.due_at IS NULL OR s.due_at <= ?)',
        );
        args.add(now);
      case 'new':
        whereParts.add('s.suspended = 0 AND s.reps = 0');
      case 'suspended':
        whereParts.add('s.suspended = 1');
    }
    args.add(limit);

    return d.rawQuery(
      '''
      SELECT c.id, c.front, c.back, c.simplified,
             COALESCE(s.state, 0) AS state,
             COALESCE(s.reps, 0) AS reps,
             COALESCE(s.lapses, 0) AS lapses,
             COALESCE(s.suspended, 0) AS suspended,
             s.due_at AS due_at
      FROM anki_cards c
      LEFT JOIN card_state s
        ON s.deck = ? AND s.card_id = CAST(c.id AS TEXT)
      WHERE ${whereParts.join(' AND ')}
      ORDER BY c.id DESC
      LIMIT ?
      ''',
      args,
    );
  }

  Future<void> updateAnkiCard(
    int cardId, {
    required String front,
    required String back,
  }) async {
    await (await db).update(
      'anki_cards',
      {'front': front, 'back': back},
      where: 'id = ?',
      whereArgs: [cardId],
    );
  }

  Future<void> setCardSuspended(
    String deck,
    String cardId, {
    required bool suspended,
  }) async {
    await (await db).update(
      'card_state',
      {'suspended': suspended ? 1 : 0},
      where: 'deck = ? AND card_id = ?',
      whereArgs: [deck, cardId],
    );
  }

  Future<void> deleteAnkiCard(int deckId, int cardId) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete(
        'card_state',
        where: 'deck = ? AND card_id = ?',
        whereArgs: ['anki:$deckId', '$cardId'],
      );
      await txn.delete('anki_state', where: 'id = ?', whereArgs: ['$cardId']);
      await txn.delete('anki_cards', where: 'id = ?', whereArgs: [cardId]);
      final remaining = Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM anki_cards WHERE deck_id = ?',
              [deckId],
            ),
          ) ??
          0;
      await txn.update(
        'decks',
        {'card_count': remaining},
        where: 'id = ?',
        whereArgs: [deckId],
      );
    });
  }

  /// Saves one custom flashcard directly into [deckName] (creating the deck if
  /// needed and skipping exact duplicate `front` entries).
  Future<({int deckId, int cardId, bool alreadyExisted})> addCustomCard({
    required String front,
    required String back,
    String deckName = 'My Speaking Deck',
  }) async {
    final d = await db;
    final cleanFront = front.trim();
    final cleanBack = back.trim();
    return d.transaction((txn) async {
      final existingDeck = await txn.query(
        'decks',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: [deckName],
        limit: 1,
      );
      final int deckId;
      if (existingDeck.isNotEmpty) {
        deckId = existingDeck.first['id'] as int;
      } else {
        deckId = await txn.insert('decks', {
          'name': deckName,
          'source_file': 'koe_custom',
          'imported_at': DateTime.now().millisecondsSinceEpoch,
          'card_count': 0,
        });
      }

      final dup = await txn.query(
        'anki_cards',
        columns: ['id'],
        where: 'deck_id = ? AND front = ?',
        whereArgs: [deckId, cleanFront],
        limit: 1,
      );
      if (dup.isNotEmpty) {
        return (
          deckId: deckId,
          cardId: dup.first['id'] as int,
          alreadyExisted: true,
        );
      }

      final noteId = await txn.insert('anki_notes', {
        'deck_id': deckId,
        'guid': 'koe-${DateTime.now().microsecondsSinceEpoch}',
        'fields': jsonEncode([cleanFront, cleanBack]),
        'tags': 'koe-saved',
      });
      final cardId = await txn.insert('anki_cards', {
        'note_id': noteId,
        'deck_id': deckId,
        'ordinal': 0,
        'front': cleanFront,
        'back': cleanBack,
        'simplified': 0,
      });
      await txn.insert('anki_state', {'id': '$cardId'});
      await txn.insert('card_state', {
        'deck': 'anki:$deckId',
        'card_id': '$cardId',
      });
      final total = Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM anki_cards WHERE deck_id = ?',
              [deckId],
            ),
          ) ??
          0;
      await txn.update(
        'decks',
        {'card_count': total},
        where: 'id = ?',
        whereArgs: [deckId],
      );
      return (deckId: deckId, cardId: cardId, alreadyExisted: false);
    });
  }

  // ------------------------------------------------------- grammar progress

  Future<Set<String>> completedGrammarIds() async {
    final rows = await (await db).query(
      'grammar_progress',
      columns: ['pattern_id'],
    );
    return {for (final r in rows) r['pattern_id'] as String};
  }

  Future<void> markGrammarCompleted(String patternId, String tier) async {
    await (await db).insert(
      'grammar_progress',
      {
        'pattern_id': patternId,
        'tier': tier,
        'completed_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> seedGrammarTurns(Iterable<String> ids) async {
    final d = await db;
    final batch = d.batch();
    for (final id in ids) {
      batch.insert(
        'card_state',
        {'deck': 'grammar', 'card_id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// `card_id -> FSRS state value` for every seeded grammar turn.
  Future<Map<String, int>> grammarTurnStates() async {
    final rows = await (await db).query(
      'card_state',
      columns: ['card_id', 'state'],
      where: "deck = 'grammar'",
    );
    return {
      for (final r in rows) r['card_id'] as String: (r['state'] as int?) ?? 0,
    };
  }

  // ------------------------------------------------ FSRS card_state helpers

  static FsrsCardState cardStateFromRow(Map<String, Object?> r) {
    final dueMs = r['due_at'] as int?;
    final lastMs = r['last_review_at'] as int?;
    return FsrsCardState(
      state: FsrsCardLifecycle.fromValue((r['state'] as int?) ?? 0),
      dueAt: dueMs == null ? null : DateTime.fromMillisecondsSinceEpoch(dueMs),
      stability: (r['stability'] as num?)?.toDouble() ?? 0.0,
      difficulty: (r['difficulty'] as num?)?.toDouble() ?? 0.0,
      reps: (r['reps'] as int?) ?? 0,
      lapses: (r['lapses'] as int?) ?? 0,
      learningStep: (r['learning_step'] as int?) ?? 0,
      lastReviewAt: lastMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastMs),
      suspended: ((r['suspended'] as int?) ?? 0) == 1,
    );
  }

  static Map<String, Object?> cardStateToRow(
    String deck,
    String cardId,
    FsrsCardState s,
  ) {
    return {
      'deck': deck,
      'card_id': cardId,
      'state': s.state.value,
      'due_at': s.dueAt?.millisecondsSinceEpoch,
      'stability': s.stability,
      'difficulty': s.difficulty,
      'reps': s.reps,
      'lapses': s.lapses,
      'learning_step': s.learningStep,
      'last_review_at': s.lastReviewAt?.millisecondsSinceEpoch,
      'suspended': s.suspended ? 1 : 0,
    };
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'anki/models.dart';
import 'anki/template.dart';

/// Single SQLite database. Everything is local: no accounts, no sync, no
/// network. Deleting the app deletes the data, which is the intended
/// behaviour for a personal tool.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _cache;

  @visibleForTesting
  String? testDbPath;

  @visibleForTesting
  Future<void> resetForTest() async {
    final cached = _cache;
    _cache = null;
    if (cached != null && cached.isOpen) {
      await cached.close();
    }
  }

  Future<Database> get db async {
    final cached = _cache;
    if (cached != null) return cached;
    final path = testDbPath ?? p.join(await getDatabasesPath(), 'koe.db');
    final opened = await openDatabase(
      path,
      version: 5,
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
      },
    );
    _cache = opened;
    return opened;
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
    await d.execute(
      'CREATE INDEX idx_kana_due ON kana_state(due_at)',
    );
    await _createVocabTable(d);
    await _createDrillTable(d, 'naturalness_state');
    await _createDrillTable(d, 'grammar_state');
    await _createAnkiTables(d);
  }

  /// Every production drill tracks the same six columns, so one schema serves
  /// naturalness, grammar and anything added later.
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

  /// Words get their own table rather than a shared one: kana reviews and word
  /// reviews are answered in different ways, and mixing them would make the
  /// due-order meaningless.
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

  /// Imported Anki material. Decks own notes, notes own cards; the review
  /// state lives in `anki_state`, which is shaped exactly like `vocab_state` so
  /// the one scheduler in [_recordCard] records imported cards too.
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

  /// Days since the first launch, 0-based. Writes the start date on first
  /// call so the rotation always begins at day 0. Uses UTC calendar dates so
  /// DST transitions cannot shift the day count.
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

  /// Kana that are due now: due reviews first, then unseen material.
  Future<List<String>> dueKana(String script, {int limit = 10}) async {
    final rows = await (await db).rawQuery(
      '''
      SELECT id FROM kana_state
      WHERE script = ?
        AND (due_at IS NULL OR due_at <= ?)
      ORDER BY (CASE WHEN seen > 0 THEN 0 ELSE 1 END) ASC,
        COALESCE(due_at, 0) ASC,
        COALESCE(last_seen_at, 0) ASC
      LIMIT ?
      ''',
      [script, DateTime.now().millisecondsSinceEpoch, limit],
    );
    return rows.map((r) => r['id'] as String).toList();
  }

  Future<void> seedKana(Iterable<String> ids, String script) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.insert(
        'kana_state',
        {'id': id, 'script': script},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> recordKana(String id, {required bool correct}) =>
      _recordCard(table: 'kana_state', id: id, correct: correct);

  /// Shared review bookkeeping for kana, words, drills, and Anki cards.
  ///
  /// Fixed ladder, no tuning UI. Equal and expanding schedules perform the
  /// same in the evidence, so the app picks one and never asks.
  Future<void> _recordCard({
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

  /// [seen] counts the kana answered at least once — this is the number that
  /// moves after a single session, so the Today strip tracks it.
  ///
  /// [solid] counts the ones that survived a second, spaced review. A kana is
  /// only "solid" once it has been recalled correctly on two different days;
  /// counting a first pass as known would make a fresh session look useless.
  Future<({int seen, int solid, int total})> kanaProgress(String script) async {
    final d = await db;
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            where == null
                ? 'SELECT COUNT(*) FROM kana_state WHERE script = ?'
                : 'SELECT COUNT(*) FROM kana_state WHERE script = ? AND $where',
            [script],
          ),
        ) ??
        0;
    return (
      seen: await count('seen > 0'),
      solid: await count('streak >= 2'),
      total: await count(null),
    );
  }

  // ------------------------------------------------------------------- words

  /// Words due now: review first, new words only when nothing is waiting.
  Future<List<String>> dueVocab({int limit = 10}) async {
    final rows = await (await db).rawQuery(
      '''
      SELECT id FROM vocab_state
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

  Future<void> seedVocab(Iterable<String> ids) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.insert(
        'vocab_state',
        {'id': id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> recordVocab(String id, {required bool correct}) =>
      _recordCard(table: 'vocab_state', id: id, correct: correct);

  Future<({int seen, int solid, int total})> vocabProgress() async {
    final d = await db;
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            where == null
                ? 'SELECT COUNT(*) FROM vocab_state'
                : 'SELECT COUNT(*) FROM vocab_state WHERE $where',
          ),
        ) ??
        0;
    return (
      seen: await count('seen > 0'),
      solid: await count('streak >= 2'),
      total: await count(null),
    );
  }

  // ------------------------------------------------- productive drill tables

  /// Shared scheduler for the production drills (naturalness, grammar).
  Future<List<String>> dueDrill(String table, {int limit = 10}) async {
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
      _recordCard(table: table, id: id, correct: correct);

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

  // ------------------------------------------------------------ error ledger

  /// File a correction. [said] is what came out, [better] is what a Japanese
  /// speaker would have said instead.
  Future<int> addError({
    required String said,
    required String better,
    required String category,
    String? utterance,
  }) async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    return d.insert('errors', {
      'utterance': utterance ?? said,
      'said': said,
      'better': better,
      'category': category,
      'times_seen': 1,
      'created_at': now,
      'next_review_at': now + const Duration(days: 1).inMilliseconds,
    });
  }

  /// Corrections whose review date has arrived.
  Future<List<Map<String, Object?>>> dueErrors({int limit = 10}) async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    return d.query(
      'errors',
      where: 'next_review_at <= ?',
      whereArgs: [now],
      orderBy: 'next_review_at ASC',
      limit: limit,
    );
  }

  /// Say it right and the mistake leaves the ledger; miss it and it comes back.
  Future<void> recordErrorReview(int id, {required bool retired}) async {
    final d = await db;
    if (retired) {
      await d.delete('errors', where: 'id = ?', whereArgs: [id]);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    await d.rawUpdate(
      'UPDATE errors SET times_seen = times_seen + 1, next_review_at = ? WHERE id = ?',
      [now + const Duration(days: 1).inMilliseconds, id],
    );
  }

  Future<({int open, int retired, int due})> errorStats() async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final all = Sqflite.firstIntValue(
          await d.rawQuery('SELECT COUNT(*) FROM errors'),
        ) ??
        0;
    final due = Sqflite.firstIntValue(
          await d.rawQuery(
            'SELECT COUNT(*) FROM errors WHERE next_review_at <= ?',
            [now],
          ),
        ) ??
        0;
    return (open: all, retired: 0, due: due);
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

  /// Consecutive days, counting back from today, with at least one completed
  /// session. Today not yet done does not break the streak — that is what
  /// keeps a morning check-in from feeling like a punishment.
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
      // Allow yesterday to still count.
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

  /// Deck rows with their live counts. `fresh` is never-seen material, `due` is
  /// material whose review date has arrived, `studied` is cards seen at least once.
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
        (SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.seen > 0) AS studied,
        (SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.seen = 0) AS fresh,
        (SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
           WHERE c.deck_id = k.id AND s.seen > 0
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

  /// Cards to study now: due reviews before unseen material, like every other
  /// drill in the app.
  Future<List<Map<String, Object?>>> dueAnkiCards(
    int deckId, {
    int limit = 10,
  }) async {
    final d = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    return d.rawQuery(
      '''
      SELECT c.id, c.front, c.back, c.simplified
      FROM anki_cards c
      JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
      WHERE c.deck_id = ?
        AND (s.due_at IS NULL OR s.due_at <= ?)
      ORDER BY (CASE WHEN s.seen > 0 THEN 0 ELSE 1 END) ASC,
        COALESCE(s.due_at, 0) ASC,
        c.id ASC
      LIMIT ?
      ''',
      [deckId, now, limit],
    );
  }

  Future<void> recordAnkiCard(int cardId, {required bool correct}) =>
      _recordCard(table: 'anki_state', id: '$cardId', correct: correct);

  Future<({int seen, int solid, int total})> ankiProgress(int deckId) async {
    final d = await db;
    Future<int> count(String? where) async =>
        Sqflite.firstIntValue(
          await d.rawQuery(
            '''
            SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT)
            WHERE c.deck_id = ?${where == null ? '' : ' AND $where'}
            ''',
            [deckId],
          ),
        ) ??
        0;
    return (
      seen: await count('s.seen > 0'),
      solid: await count('s.streak >= 2'),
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
        'SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT) WHERE s.seen > 0',
      ),
      solid: await count(
        'SELECT COUNT(*) FROM anki_cards c JOIN anki_state s ON s.id = CAST(c.id AS TEXT) WHERE s.streak >= 2',
      ),
      total: await count('SELECT COUNT(*) FROM anki_cards'),
    );
  }

  /// Write a whole deck in one transaction. A deck with the same name is
  /// replaced, so re-importing the same file cannot duplicate material.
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
        }
      }
      return deckId;
    });
  }

  Future<void> deleteDeck(int deckId) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.rawDelete(
        'DELETE FROM anki_state WHERE id IN '
        '(SELECT CAST(id AS TEXT) FROM anki_cards WHERE deck_id = ?)',
        [deckId],
      );
      await txn.delete('decks', where: 'id = ?', whereArgs: [deckId]);
    });
  }
}

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Single SQLite database. Everything is local: no accounts, no sync, no
/// network. Deleting the app deletes the data, which is the intended
/// behaviour for a personal tool.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _cache;

  Future<Database> get db async {
    final cached = _cache;
    if (cached != null) return cached;
    final dir = await getDatabasesPath();
    final opened = await openDatabase(
      p.join(dir, 'koe.db'),
      version: 3,
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createVocabTable(d);
        if (oldVersion < 3) {
          await _createDrillTable(d, 'naturalness_state');
          await _createDrillTable(d, 'grammar_state');
        }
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
  /// call so the rotation always begins at day 0.
  Future<int> dayIndex() async {
    final stored = await getSetting('start_date');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (stored == null) {
      await setSetting('start_date', today.toIso8601String());
      return 0;
    }
    final start = DateTime.parse(stored);
    return today.difference(start).inDays;
  }

  // -------------------------------------------------------------------- kana

  /// Kana that are due now, least-recently-seen first. Unseen cards come
  /// last so a session never opens on something completely new when there
  /// is review work waiting.
  Future<List<String>> dueKana(String script, {int limit = 10}) async {
    final rows = await (await db).rawQuery(
      '''
      SELECT id FROM kana_state
      WHERE script = ?
        AND (due_at IS NULL OR due_at <= ?)
      ORDER BY seen ASC, COALESCE(last_seen_at, 0) ASC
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

  /// Shared review bookkeeping for kana and words.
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

  /// Words due now. Same policy as kana: review first, new words only when
  /// nothing is waiting, so a session never opens on unknown material while
  /// yesterday's words are still shaky.
  Future<List<String>> dueVocab({int limit = 10}) async {
    final rows = await (await db).rawQuery(
      '''
      SELECT id FROM vocab_state
      WHERE due_at IS NULL OR due_at <= ?
      ORDER BY seen ASC, COALESCE(last_seen_at, 0) ASC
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
      ORDER BY seen ASC, COALESCE(last_seen_at, 0) ASC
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
          await d.rawQuery('SELECT COUNT(*) FROM sessions'),
        ) ??
        0;
  }
}

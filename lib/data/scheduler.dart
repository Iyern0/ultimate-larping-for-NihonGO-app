import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../services/fsrs.dart';
import 'database.dart';

class _UndoSnapshot {
  const _UndoSnapshot({
    required this.deck,
    required this.cardId,
    required this.stateBefore,
    required this.revlogId,
  });

  final String deck;
  final String cardId;
  final FsrsCardState stateBefore;
  final int revlogId;
}

/// Session scheduler backed by `card_state` and append-only `revlog`.
///
/// Owns queue construction (due before new, new-card cap, leech exclusion),
/// interval previewing, grading (including Anki `Easy` kanji auto-marking),
/// and 1-level in-session undo.
class Scheduler {
  Scheduler({AppDatabase? database, math.Random? random})
      : _db = database ?? AppDatabase.instance,
        _random = random ?? math.Random();

  final AppDatabase _db;
  final math.Random _random;
  _UndoSnapshot? _lastAction;

  bool get canUndo => _lastAction != null;

  void clearUndo() => _lastAction = null;

  /// Builds a study queue for [deck] at [now]:
  /// due reviews (`state IN (2,3)`) first ordered by `due_at ASC`, plus
  /// active learning cards (`state = 1`) due now/within 20m, plus unseen cards
  /// (`state = 0`) up to [newPerDay] (or `fsrs_new_per_day` setting).
  Future<List<String>> loadQueue(
    String deck, {
    required DateTime now,
    int? newPerDay,
    int maxCards = 50,
  }) async {
    final d = await _db.db;
    final newCap = newPerDay ??
        await _db.getIntSetting('fsrs_new_per_day', defaultValue: 10);
    final nowMs = now.millisecondsSinceEpoch;
    final learnAheadMs = now.add(const Duration(minutes: 20)).millisecondsSinceEpoch;

    final dueRows = await d.rawQuery(
      '''
      SELECT card_id FROM card_state
      WHERE deck = ?
        AND suspended = 0
        AND (
          (state IN (2, 3) AND due_at IS NOT NULL AND due_at <= ?)
          OR (state = 1 AND (due_at IS NULL OR due_at <= ?))
        )
      ORDER BY COALESCE(due_at, 0) ASC, card_id ASC
      LIMIT ?
      ''',
      [deck, nowMs, learnAheadMs, maxCards],
    );

    final ids = [for (final r in dueRows) r['card_id'] as String];
    final remaining = maxCards - ids.length;
    if (remaining <= 0 || newCap <= 0) return ids;

    // Count new cards already introduced today in this deck so skipping days
    // does not create catch-up debt.
    final startOfDay = DateTime(now.year, now.month, now.day);
    final introducedToday = Sqflite.firstIntValue(
          await d.rawQuery(
            '''
            SELECT COUNT(*) FROM revlog
            WHERE deck = ? AND state_before = 0 AND reviewed_at >= ?
            ''',
            [deck, startOfDay.millisecondsSinceEpoch],
          ),
        ) ??
        0;
    final allowedNew = math.min(remaining, math.max(0, newCap - introducedToday));
    if (allowedNew <= 0) return ids;

    final newRows = await d.rawQuery(
      '''
      SELECT card_id FROM card_state
      WHERE deck = ? AND state = 0 AND suspended = 0
      ORDER BY card_id ASC
      LIMIT ?
      ''',
      [deck, allowedNew],
    );
    ids.addAll(newRows.map((r) => r['card_id'] as String));
    return ids;
  }

  /// Reads the current [FsrsCardState] for `(deck, cardId)`.
  Future<FsrsCardState> getState(String deck, String cardId) async {
    final d = await _db.db;
    final rows = await d.query(
      'card_state',
      where: 'deck = ? AND card_id = ?',
      whereArgs: [deck, cardId],
      limit: 1,
    );
    if (rows.isEmpty) return const FsrsCardState.fresh();
    return AppDatabase.cardStateFromRow(rows.first);
  }

  /// Previews the 4 grade button interval strings (`Again`, `Hard`, `Good`,
  /// `Easy`) without modifying the database.
  Future<Map<FsrsGrade, String>> preview(
    String deck,
    String cardId, {
    required DateTime now,
  }) async {
    final card = await getState(deck, cardId);
    final target = await _db.getDoubleSetting(
      'fsrs_retention_target',
      defaultValue: 0.90,
    );
    return Fsrs.previewLabels(
      card: card,
      now: now,
      retentionTarget: target,
    );
  }

  /// Grades `(deck, cardId)`, updates `card_state`, appends `revlog`, stores
  /// the 1-level undo snapshot, and marks ONLY the kanji explicitly listed in
  /// [kanjiToMark] when grading `Easy` on an Anki deck.
  Future<({FsrsReviewResult result, List<String> newlyMarkedKanji})> grade(
    String deck,
    String cardId,
    FsrsGrade grade, {
    required DateTime now,
    List<String>? kanjiToMark,
    bool applyFuzz = true,
  }) async {
    final target = await _db.getDoubleSetting(
      'fsrs_retention_target',
      defaultValue: 0.90,
    );
    final leechThreshold = await _db.getIntSetting(
      'fsrs_leech_threshold',
      defaultValue: 8,
    );

    final d = await _db.db;
    late FsrsCardState before;
    late FsrsReviewResult res;
    late int revlogId;

    await d.transaction((txn) async {
      final rows = await txn.query(
        'card_state',
        where: 'deck = ? AND card_id = ?',
        whereArgs: [deck, cardId],
        limit: 1,
      );
      before = rows.isEmpty
          ? const FsrsCardState.fresh()
          : AppDatabase.cardStateFromRow(rows.first);

      res = Fsrs.review(
        card: before,
        grade: grade,
        now: now,
        retentionTarget: target,
        leechThreshold: leechThreshold,
        random: _random,
        applyFuzz: applyFuzz,
      );

      await txn.insert(
        'card_state',
        AppDatabase.cardStateToRow(deck, cardId, res.nextState),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      revlogId = await txn.insert('revlog', {
        'deck': deck,
        'card_id': cardId,
        'grade': grade.value,
        'reviewed_at': now.millisecondsSinceEpoch,
        'elapsed_days': res.elapsedDays,
        'scheduled_days': res.scheduledDays,
        'state_before': before.state.value,
        'stability_before': before.stability,
        'stability_after': res.nextState.stability,
        'difficulty_before': before.difficulty,
        'difficulty_after': res.nextState.difficulty,
      });
    });

    _lastAction = _UndoSnapshot(
      deck: deck,
      cardId: cardId,
      stateBefore: before,
      revlogId: revlogId,
    );

    var addedKanji = const <String>[];
    if (grade == FsrsGrade.easy &&
        deck.startsWith('anki:') &&
        kanjiToMark != null &&
        kanjiToMark.isNotEmpty) {
      addedKanji = await _db.markKanjiChars(
        kanjiToMark,
        source: 'anki_easy',
      );
    }

    return (result: res, newlyMarkedKanji: addedKanji);
  }

  /// Restores the previous `card_state` and removes its `revlog` row.
  /// Returns `(deck, cardId)` if an undo occurred, or `null` if nothing to undo.
  Future<({String deck, String cardId})?> undo() async {
    final snap = _lastAction;
    if (snap == null) return null;
    _lastAction = null;

    final d = await _db.db;
    await d.transaction((txn) async {
      await txn.insert(
        'card_state',
        AppDatabase.cardStateToRow(snap.deck, snap.cardId, snap.stateBefore),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'revlog',
        where: 'id = ?',
        whereArgs: [snap.revlogId],
      );
    });
    return (deck: snap.deck, cardId: snap.cardId);
  }
}

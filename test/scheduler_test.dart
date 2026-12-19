import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/database.dart';
import 'package:koe/data/scheduler.dart';
import 'package:koe/services/fsrs.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('koe_sched_');
    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = p.join(tempDir.path, 'sched.db');
  });

  tearDown(() async {
    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('queue prioritizes due over new, respects new-per-day cap, suspends leeches, and supports undo',
      () async {
    final db = AppDatabase.instance;
    final d = await db.db;
    final now = DateTime(2026, 12, 10, 12, 0);

    // Insert 4 cards in deck `anki:1`: 1 mature due, 3 unseen new.
    await d.insert('card_state', {
      'deck': 'anki:1',
      'card_id': 'c-due',
      'state': 2,
      'due_at': now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      'stability': 5.0,
      'difficulty': 5.0,
      'reps': 3,
      'lapses': 7,
      'last_review_at': now.subtract(const Duration(days: 5)).millisecondsSinceEpoch,
    });
    for (final id in ['c-new1', 'c-new2', 'c-new3']) {
      await d.insert('card_state', {'deck': 'anki:1', 'card_id': id, 'state': 0});
    }

    final scheduler = Scheduler(database: db, random: math.Random(1));
    final queue = await scheduler.loadQueue('anki:1', now: now, newPerDay: 2);
    expect(queue, ['c-due', 'c-new1', 'c-new2']);

    // Grade c-due as Again -> 8th lapse -> leech suspended!
    final lapseRes = await scheduler.grade('anki:1', 'c-due', FsrsGrade.again, now: now);
    expect(lapseRes.result.nextState.suspended, isTrue);
    expect(scheduler.canUndo, isTrue);

    // Undo restores exact prior state and deletes the revlog row.
    final undone = await scheduler.undo();
    expect(undone, (deck: 'anki:1', cardId: 'c-due'));
    expect(scheduler.canUndo, isFalse);
    final restored = await scheduler.getState('anki:1', 'c-due');
    expect(restored.suspended, isFalse);
    expect(restored.lapses, 7);
    expect(await d.query('revlog'), isEmpty);

    // Grade c-new1 as Easy with explicit kanji selection -> marks ONLY 食, not 飲.
    final easyRes = await scheduler.grade(
      'anki:1',
      'c-new1',
      FsrsGrade.easy,
      now: now,
      kanjiToMark: const ['食'],
      applyFuzz: false,
    );
    expect(easyRes.newlyMarkedKanji, ['食']);
    final learned = await db.learnedKanji();
    expect(learned['食'], 'anki_easy');
    expect(learned.containsKey('飲'), isFalse);
  });
}

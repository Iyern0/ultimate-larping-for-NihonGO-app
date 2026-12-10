import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/database.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('koe_v6_mig_');
    await AppDatabase.instance.resetForTest();
  });

  tearDown(() async {
    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('v5 -> v6 migration preserves due_at verbatim, keeps legacy tables, and is idempotent',
      () async {
    final dbPath = p.join(tempDir.path, 'legacy_v5.db');
    final raw = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (d, _) async {
          await d.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
          await d.execute('CREATE TABLE kana_state (id TEXT PRIMARY KEY, script TEXT NOT NULL, seen INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, due_at INTEGER, last_seen_at INTEGER)');
          await d.execute('CREATE TABLE sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, day_index INTEGER NOT NULL, started_at INTEGER NOT NULL, completed_at INTEGER, minutes_planned INTEGER NOT NULL, minutes_spoken INTEGER NOT NULL DEFAULT 0)');
          await d.execute('CREATE TABLE errors (id INTEGER PRIMARY KEY AUTOINCREMENT, utterance TEXT NOT NULL, said TEXT NOT NULL, better TEXT NOT NULL, category TEXT NOT NULL, times_seen INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL, next_review_at INTEGER NOT NULL)');
          await d.execute('CREATE TABLE vocab_state (id TEXT PRIMARY KEY, seen INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, due_at INTEGER, last_seen_at INTEGER)');
          await d.execute('CREATE TABLE naturalness_state (id TEXT PRIMARY KEY, seen INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, due_at INTEGER, last_seen_at INTEGER)');
          await d.execute('CREATE TABLE grammar_state (id TEXT PRIMARY KEY, seen INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, due_at INTEGER, last_seen_at INTEGER)');
          await d.execute('CREATE TABLE decks (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, source_file TEXT, imported_at INTEGER NOT NULL, card_count INTEGER NOT NULL DEFAULT 0)');
          await d.execute('CREATE TABLE anki_notes (id INTEGER PRIMARY KEY AUTOINCREMENT, deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE, guid TEXT, fields TEXT NOT NULL, tags TEXT)');
          await d.execute('CREATE TABLE anki_cards (id INTEGER PRIMARY KEY AUTOINCREMENT, note_id INTEGER NOT NULL REFERENCES anki_notes(id) ON DELETE CASCADE, deck_id INTEGER NOT NULL, ordinal INTEGER NOT NULL, front TEXT NOT NULL, back TEXT NOT NULL, simplified INTEGER NOT NULL DEFAULT 0)');
          await d.execute('CREATE TABLE anki_state (id TEXT PRIMARY KEY, seen INTEGER NOT NULL DEFAULT 0, streak INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, due_at INTEGER, last_seen_at INTEGER)');
        },
      ),
    );

    const due1 = 1790000000000;
    await raw.insert('kana_state', {
      'id': 'h-a',
      'script': 'hiragana',
      'seen': 3,
      'streak': 2,
      'lapses': 1,
      'due_at': due1,
      'last_seen_at': due1 - 86400000,
    });
    await raw.insert('kana_state', {
      'id': 'h-i',
      'script': 'hiragana',
      'seen': 0,
      'streak': 0,
      'lapses': 0,
      'due_at': null,
    });
    await raw.insert('vocab_state', {
      'id': 'v-1',
      'seen': 1,
      'streak': 1,
      'lapses': 0,
      'due_at': due1,
    });
    await raw.insert('decks', {'id': 2, 'name': 'Core', 'imported_at': 10, 'card_count': 1});
    await raw.insert('anki_notes', {'id': 1, 'deck_id': 2, 'fields': '[]'});
    await raw.insert('anki_cards', {
      'id': 42,
      'note_id': 1,
      'deck_id': 2,
      'ordinal': 0,
      'front': '猫',
      'back': 'cat',
      'simplified': 0,
    });
    await raw.insert('anki_state', {
      'id': '42',
      'seen': 2,
      'streak': 3,
      'lapses': 0,
      'due_at': due1,
    });
    await raw.close();

    // Open through AppDatabase (triggers v5 -> v6).
    AppDatabase.instance.testDbPath = dbPath;
    final d = await AppDatabase.instance.db;

    final kanaMigrated = await d.query(
      'card_state',
      where: 'deck = ? AND card_id = ?',
      whereArgs: ['kana', 'h-a'],
    );
    expect(kanaMigrated.single['due_at'], due1);
    expect(kanaMigrated.single['reps'], 3);
    expect(kanaMigrated.single['lapses'], 1);
    expect(kanaMigrated.single['state'], 2);

    final unseenKana = await d.query(
      'card_state',
      where: 'deck = ? AND card_id = ?',
      whereArgs: ['kana', 'h-i'],
    );
    expect(unseenKana.single['due_at'], isNull);
    expect(unseenKana.single['state'], 0);

    final ankiMigrated = await d.query(
      'card_state',
      where: 'deck = ? AND card_id = ?',
      whereArgs: ['anki:2', '42'],
    );
    expect(ankiMigrated.single['due_at'], due1);
    expect(ankiMigrated.single['stability'], 14.0);

    // Legacy table is untouched.
    expect(await d.query('kana_state'), hasLength(2));

    // Re-opening is an idempotent no-op.
    await AppDatabase.instance.resetForTest();
    final d2 = await AppDatabase.instance.db;
    expect(await d2.query('card_state'), hasLength(4));
  });
}

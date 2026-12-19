import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/models.dart';
import 'package:koe/data/database.dart';

/// The deck tables and their queries, driven through the same SQL the phone
/// runs. Covers state rows, re-import replacement, due ordering, large decks
/// (>999 cards), and v4 -> v5 HTML sanitization migration.
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await AppDatabase.instance.resetForTest();
    await deleteDatabase(p.join(await getDatabasesPath(), 'koe.db'));
  });

  tearDownAll(() async {
    await AppDatabase.instance.resetForTest();
  });

  AnkiImportDeck deck(String name, {int cards = 2}) => AnkiImportDeck(
        name: name,
        sourceFile: '$name.apkg',
        notes: [
          for (var i = 0; i < cards; i++)
            AnkiImportNote(
              guid: '$name-$i',
              fields: ['word$i', 'reading$i', 'meaning$i'],
              tags: '',
              cards: [
                AnkiImportCard(
                  ordinal: 0,
                  front: 'word$i',
                  back: 'reading$i\nmeaning$i',
                  simplified: false,
                ),
              ],
            ),
        ],
      );

  test('import, summarize, study one card, then re-import', () async {
    final db = AppDatabase.instance;

    final firstId = await db.replaceDeck(deck('Core'));
    expect(firstId, greaterThan(0));

    var summaries = await db.deckSummaries();
    expect(summaries, hasLength(1));
    expect(summaries.single.name, 'Core');
    expect(summaries.single.total, 2);
    expect(summaries.single.studied, 0);
    expect(summaries.single.fresh, 2, reason: 'nothing studied yet');
    expect(summaries.single.due, 0);

    final due = await db.dueAnkiCards(firstId);
    expect(due, hasLength(2));
    expect(due.first['front'], 'word0');

    // Recording a review must move the card out of "fresh" and give it a
    // future due date, which only works if the TEXT id join is right.
    await db.recordAnkiCard(due.first['id']! as int, correct: true);

    summaries = await db.deckSummaries();
    expect(summaries.single.studied, 1);
    expect(summaries.single.fresh, 1);
    expect(summaries.single.due, 0, reason: 'answered correctly, so it is parked');

    var progress = await db.ankiProgress(firstId);
    expect(progress.total, 2);
    expect(progress.seen, 1);

    // Same name again: replace, never duplicate, and no orphaned state rows.
    final secondId = await db.replaceDeck(deck('Core', cards: 3));
    summaries = await db.deckSummaries();
    expect(summaries, hasLength(1));
    expect(summaries.single.total, 3);
    expect(summaries.single.fresh, 3, reason: 're-import resets the deck');
    expect(secondId, isNot(firstId));

    expect(await db.dueAnkiCards(firstId), isEmpty,
        reason: 'the replaced deck id no longer has cards');

    await db.deleteDeck(secondId);
    expect(await db.deckSummaries(), isEmpty);
    expect((await db.ankiProgress(secondId)).total, 0);
  });

  test('due reviews are returned before unseen cards', () async {
    final db = AppDatabase.instance;
    final deckId = await db.replaceDeck(deck('DueOrder', cards: 3));

    final initial = await db.dueAnkiCards(deckId, limit: 10);
    final reviewedCardId = initial[2]['id']! as int;

    // Answer the third card as missed -> due_at = now (immediately due) and seen = 1.
    await db.recordAnkiCard(reviewedCardId, correct: false);

    final ordered = await db.dueAnkiCards(deckId, limit: 10);
    expect(ordered.first['id'], reviewedCardId,
        reason: 'due review (seen > 0) must appear before unseen cards');

    await db.deleteDeck(deckId);
  });

  test('replaceDeck and deleteDeck succeed on >999 cards without SQL variable overflow',
      () async {
    final db = AppDatabase.instance;
    final id1 = await db.replaceDeck(deck('BigDeck', cards: 1050));
    expect((await db.ankiProgress(id1)).total, 1050);

    final id2 = await db.replaceDeck(deck('BigDeck', cards: 1050));
    expect(id2, isNot(id1));
    expect((await db.ankiProgress(id2)).total, 1050);

    await db.deleteDeck(id2);
    expect((await db.ankiProgress(id2)).total, 0);
  });

  test('upgrading from v4 to v5 sanitizes raw HTML inside existing anki_cards',
      () async {
    await AppDatabase.instance.resetForTest();
    final dbPath = p.join(await getDatabasesPath(), 'koe.db');
    await deleteDatabase(dbPath);

    // Create a v4 database directly with dirty HTML rows.
    final rawDb = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 4,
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
    await rawDb.insert('decks', {
      'id': 1,
      'name': 'LegacyDirty',
      'imported_at': 1,
      'card_count': 1,
    });
    await rawDb.insert('anki_notes', {
      'id': 1,
      'deck_id': 1,
      'fields': '[]',
    });
    await rawDb.insert('anki_cards', {
      'id': 1,
      'note_id': 1,
      'deck_id': 1,
      'ordinal': 0,
      'front': '<div class="f">猫</div>',
      'back': '<div class="f">猫</div><hr id=answer><span>cat</span>',
      'simplified': 0,
    });
    await rawDb.insert('anki_state', {'id': '1'});
    await rawDb.close();

    // Opening via AppDatabase triggers v4 -> v5 migration.
    final cards = await AppDatabase.instance.dueAnkiCards(1);
    expect(cards, hasLength(1));
    expect(cards.single['front'], '猫');
    expect(cards.single['back'], '猫\n---\ncat');

    await AppDatabase.instance.deleteDeck(1);
  });

  test('a TEXT state key is deleted by string parameters, not ints', () async {
    final raw = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await raw.execute(
      'CREATE TABLE anki_state (id TEXT PRIMARY KEY, seen INTEGER)',
    );
    await raw.insert('anki_state', {'id': '7', 'seen': 1});

    await raw.delete('anki_state', where: 'id IN (?)', whereArgs: ['7']);
    expect(await raw.query('anki_state'), isEmpty);

    await raw.insert('anki_state', {'id': '7', 'seen': 1});
    await raw.delete('anki_state', where: 'id IN (?)', whereArgs: [7]);
    expect(await raw.query('anki_state'), isEmpty);
    await raw.close();
  });

  test('addCustomCard, deckCards, suspend/edit/delete, smart i+1 ordering, and heatmap counts',
      () async {
    final db = AppDatabase.instance;

    final added1 = await db.addCustomCard(
      front: '{駅|えき}',
      back: 'えき\nstation',
    );
    expect(added1.alreadyExisted, isFalse);
    final addedDup = await db.addCustomCard(
      front: '{駅|えき}',
      back: 'えき\nstation',
    );
    expect(addedDup.alreadyExisted, isTrue);

    final added2 = await db.addCustomCard(
      front: '{電車|でんしゃ}',
      back: 'でんしゃ\ntrain',
    );
    await db.markKanjiChars(['駅'], source: 'manual');

    // Smart i+1 order should rank known-kanji card ({駅|えき}) ahead of 2-unknown card ({電車|でんしゃ}).
    final smart = await db.dueAnkiCardsSmart(added1.deckId, smartOrder: true);
    expect(smart.first['id'], added1.cardId);

    // Browser suspend & edit.
    await db.setCardSuspended('anki:${added1.deckId}', '${added2.cardId}', suspended: true);
    final susp = await db.deckCards(added1.deckId, filter: 'suspended');
    expect(susp, hasLength(1));
    expect(susp.single['id'], added2.cardId);

    await db.updateAnkiCard(added1.cardId, front: '駅', back: 'station updated');
    final search = await db.deckCards(added1.deckId, query: 'updated');
    expect(search, hasLength(1));

    await db.deleteAnkiCard(added1.deckId, added2.cardId);
    expect((await db.ankiProgress(added1.deckId)).total, 1);

    await db.recordAnkiCard(added1.cardId, correct: true);
    final heatmap = await db.dailyReviewCounts(days: 7);
    expect(heatmap.values.fold<int>(0, (a, b) => a + b), greaterThanOrEqualTo(1));

    await db.deleteDeck(added1.deckId);
  });
}

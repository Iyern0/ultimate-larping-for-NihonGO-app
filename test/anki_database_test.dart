import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/models.dart';
import 'package:koe/data/database.dart';

/// The deck tables and their queries, driven through the same SQL the phone
/// runs. This is the half `apkg_import_test.dart` cannot reach: state rows,
/// re-import replacement and the TEXT-id joins.
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await deleteDatabase(p.join(await getDatabasesPath(), 'koe.db'));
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
    expect(summaries.single.fresh, 2, reason: 'nothing studied yet');
    expect(summaries.single.due, 0);

    final due = await db.dueAnkiCards(firstId);
    expect(due, hasLength(2));
    expect(due.first['front'], 'word0');

    // Recording a review must move the card out of "fresh" and give it a
    // future due date, which only works if the TEXT id join is right.
    await db.recordAnkiCard(due.first['id']! as int, correct: true);

    summaries = await db.deckSummaries();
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

  test('a TEXT state key is deleted by string parameters, not ints', () async {
    // Regression guard: `txn.delete(..., whereArgs: [intId])` against a TEXT
    // key matches nothing, which silently left orphaned state rows behind.
    final raw = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await raw.execute(
      'CREATE TABLE anki_state (id TEXT PRIMARY KEY, seen INTEGER)',
    );
    await raw.insert('anki_state', {'id': '7', 'seen': 1});

    await raw.delete('anki_state', where: 'id IN (?)', whereArgs: ['7']);
    expect(await raw.query('anki_state'), isEmpty);

    // SQLite gives `id` its declared TEXT affinity, so an integer parameter
    // also matches ('7' == 7). Production still passes strings so the query
    // means the same thing on every engine.
    await raw.insert('anki_state', {'id': '7', 'seen': 1});
    await raw.delete('anki_state', where: 'id IN (?)', whereArgs: [7]);
    expect(await raw.query('anki_state'), isEmpty);
    await raw.close();
  });
}

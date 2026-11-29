import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/apkg.dart';

/// Builds a real `.apkg` on disk and reads it back with the production code.
/// SQLite here is the same engine the phone uses, so this covers the ZIP
/// probing, the SQL and the renderer together — everything except the picker.
void main() {
  late Directory work;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    work = await Directory.systemTemp.createTemp('koe_apkg_test_');
  });

  tearDown(() async {
    if (await work.exists()) await work.delete(recursive: true);
  });

  test('reads a legacy .apkg: deck name, note, card and media', () async {
    final collection = File(p.join(work.path, 'collection.anki2'));
    await _writeLegacyCollection(collection, [
      _note(id: 1, guid: 'g1', fields: ['日本', 'にほん', 'Japan']),
    ]);

    final apkg = File(p.join(work.path, 'deck.apkg'));
    await apkg.writeAsBytes(_zip({
      'collection.anki2': await collection.readAsBytes(),
      'media': utf8.encode(jsonEncode({'0': 'a.mp3'})),
      '0': utf8.encode('fake-mp3-bytes'),
    }));

    final result = await readApkg(path: apkg.path, fallbackName: 'fallback');

    expect(result.decks, hasLength(1));
    expect(result.decks.single.name, 'Core', reason: 'leaf of Japanese::Core');
    expect(result.decks.single.notes, hasLength(1));

    final card = result.decks.single.notes.single.cards.single;
    expect(card.front, '日本');
    expect(card.back, contains('にほん'));
    expect(card.back, contains('Japan'));
    expect(card.simplified, isFalse);

    expect(result.mediaNames, contains('a.mp3'));
    expect(File(p.join(result.mediaDir.path, 'a.mp3')).existsSync(), isTrue);
    expect(
      File(p.join(result.mediaDir.path, 'a.mp3')).readAsStringSync(),
      'fake-mp3-bytes',
    );
  });

  test('prefers collection.anki21b over the dummy collection.anki2', () async {
    final collection = File(p.join(work.path, 'collection.sqlite'));
    await _writeLegacyCollection(collection, [
      _note(id: 7, guid: 'g7', fields: ['猫', 'ねこ', 'cat']),
    ]);
    final compressed = ZstdEncoder().encode(await collection.readAsBytes());

    final dummy = File(p.join(work.path, 'dummy.sqlite'));
    await _writeLegacyCollection(dummy, [
      _note(id: 99, guid: 'g99', fields: ['犬', 'いぬ', 'dog']),
    ]);

    final apkg = File(p.join(work.path, 'modern.apkg'));
    await apkg.writeAsBytes(_zip({
      'collection.anki21b': compressed,
      'collection.anki2': await dummy.readAsBytes(),
    }));

    final result = await readApkg(path: apkg.path, fallbackName: 'modern');

    final card = result.decks.single.notes.single.cards.single;
    expect(card.front, '猫', reason: 'the zstd collection must win');
    expect(card.front, isNot('犬'));
  });

  test('a file that is not a zip fails with a readable message', () async {
    final junk = File(p.join(work.path, 'junk.apkg'));
    await junk.writeAsString('definitely not a zip');
    expect(
      () => readApkg(path: junk.path, fallbackName: 'junk'),
      throwsA(isA<ApkgException>()),
    );
  });

  test('a zip with no collection fails with a readable message', () async {
    final apkg = File(p.join(work.path, 'empty.apkg'));
    await apkg.writeAsBytes(_zip({'readme.txt': utf8.encode('nothing here')}));
    expect(
      () => readApkg(path: apkg.path, fallbackName: 'empty'),
      throwsA(isA<ApkgException>()),
    );
  });
}

Map<String, dynamic> _note({
  required int id,
  required String guid,
  required List<String> fields,
}) =>
    {
      'id': id,
      'guid': guid,
      'mid': 1,
      'flds': fields.join('\x1f'),
      'tags': '',
    };

Future<void> _writeLegacyCollection(
  File target,
  List<Map<String, dynamic>> notes,
) async {
  final db = await databaseFactory.openDatabase(target.path);
  await db.execute('CREATE TABLE col (id INTEGER PRIMARY KEY, models TEXT, decks TEXT)');
  await db.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, guid TEXT, mid INTEGER, flds TEXT, tags TEXT)');
  await db.execute('CREATE TABLE cards (id INTEGER PRIMARY KEY, nid INTEGER, did INTEGER, ord INTEGER)');

  final models = {
    '1': {
      'id': 1,
      'name': 'Basic',
      'flds': [
        {'name': 'Word'},
        {'name': 'Reading'},
        {'name': 'Meaning'},
      ],
      'tmpls': [
        {
          'name': 'Card 1',
          'qfmt': '{{Word}}',
          'afmt': '{{FrontSide}}<hr>{{Reading}}<br>{{Meaning}}',
        }
      ],
      'css': '',
    }
  };
  await db.insert('col', {
    'id': 1,
    'models': jsonEncode(models),
    'decks': jsonEncode({
      '10': {'name': 'Japanese::Core'}
    }),
  });
  for (final note in notes) {
    await db.insert('notes', note);
    await db.insert('cards', {
      'id': note['id'],
      'nid': note['id'],
      'did': 10,
      'ord': 0,
    });
  }
  await db.close();
}

List<int> _zip(Map<String, List<int>> entries) {
  final archive = Archive();
  for (final entry in entries.entries) {
    final bytes = entry.value;
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive);
}

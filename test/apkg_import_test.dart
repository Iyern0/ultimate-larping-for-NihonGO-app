import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/apkg.dart';

/// Builds real `.apkg` archives on disk and reads them back with production code.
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

  test('reads modern schema 18 .apkg with protobuf templates, zstd media, and out-of-order fields',
      () async {
    final collection = File(p.join(work.path, 'modern18.sqlite'));
    await _writeSchema18Collection(collection);
    final compressedCol = ZstdEncoder().encode(await collection.readAsBytes());

    // MediaEntries { repeated MediaEntry entries = 1; }
    // MediaEntry { string name = 1; }
    final entry0 = _pbString(1, 'voice.mp3');
    final mediaIndexPb = _pbBytes(1, entry0);
    final compressedMediaIndex = ZstdEncoder().encode(mediaIndexPb);
    final compressedBlob0 = ZstdEncoder().encode(utf8.encode('zstd-audio-payload'));

    final apkg = File(p.join(work.path, 'schema18.apkg'));
    await apkg.writeAsBytes(_zip({
      'collection.anki21b': compressedCol,
      'media': compressedMediaIndex,
      '0': compressedBlob0,
    }));

    final result = await readApkg(path: apkg.path, fallbackName: 'fallback');
    expect(result.decks, hasLength(1));
    expect(result.decks.single.name, 'Kaishi', reason: 'leaf of Core\\x1fKaishi');

    final cards = result.decks.single.notes.single.cards;
    expect(cards, hasLength(1));
    expect(cards.single.front, '駅');
    expect(cards.single.back, contains('えき'));
    expect(cards.single.back, contains('station'));
    expect(cards.single.back, contains('[sound:voice.mp3]'));
    expect(cards.single.back, isNot(contains('<div')));
    expect(cards.single.back, isNot(contains('<hr')));
    expect(cards.single.simplified, isTrue, reason: 'notetype config has CSS');

    expect(result.mediaNames, contains('voice.mp3'));
    expect(
      File(p.join(result.mediaDir.path, 'voice.mp3')).readAsStringSync(),
      'zstd-audio-payload',
    );
  });

  test('imports all cloze cards even when ord exceeds templates.length', () async {
    final collection = File(p.join(work.path, 'cloze.anki2'));
    final db = await databaseFactory.openDatabase(collection.path);
    await db.execute(
      'CREATE TABLE col (id INTEGER PRIMARY KEY, models TEXT, decks TEXT)',
    );
    await db.execute(
      'CREATE TABLE notes (id INTEGER PRIMARY KEY, guid TEXT, mid INTEGER, flds TEXT, tags TEXT)',
    );
    await db.execute(
      'CREATE TABLE cards (id INTEGER PRIMARY KEY, nid INTEGER, did INTEGER, ord INTEGER)',
    );
    await db.insert('col', {
      'id': 1,
      'models': jsonEncode({
        '1': {
          'id': 1,
          'name': 'Cloze',
          'type': 1,
          'flds': [
            {'name': 'Text'},
            {'name': 'Extra'},
          ],
          'tmpls': [
            {
              'name': 'Cloze',
              'qfmt': '{{cloze:Text}}',
              'afmt': '{{cloze:Text}}<hr>{{Extra}}',
            },
          ],
          'css': '',
        },
      }),
      'decks': jsonEncode({
        '1': {'name': 'ClozeDeck'},
      }),
    });
    await db.insert('notes', {
      'id': 1,
      'guid': 'c1',
      'mid': 1,
      'flds': '{{c1::日本}}の{{c2::東京}}\x1fTokyo in Japan',
      'tags': '',
    });
    await db.insert('cards', {'id': 10, 'nid': 1, 'did': 1, 'ord': 0});
    await db.insert('cards', {'id': 11, 'nid': 1, 'did': 1, 'ord': 1});
    await db.close();

    final apkg = File(p.join(work.path, 'cloze.apkg'));
    await apkg.writeAsBytes(_zip({
      'collection.anki2': await collection.readAsBytes(),
    }));

    final result = await readApkg(path: apkg.path, fallbackName: 'cloze');
    final cards = result.decks.single.notes.single.cards;
    expect(cards, hasLength(2));
    expect(cards[0].front, '[...]の東京');
    expect(cards[1].front, '日本の[...]');
    expect(cards[0].back, contains('日本の東京'));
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

Future<void> _writeSchema18Collection(File target) async {
  final db = await databaseFactory.openDatabase(target.path);
  try {
    await db.execute(
      'CREATE TABLE notetypes (id INTEGER PRIMARY KEY, name TEXT, config BLOB)',
    );
    await db.execute(
      'CREATE TABLE fields (ntid INTEGER, ord INTEGER, name TEXT)',
    );
    await db.execute(
      'CREATE TABLE templates (ntid INTEGER, ord INTEGER, name TEXT, config BLOB)',
    );
    await db.execute('CREATE TABLE decks (id INTEGER PRIMARY KEY, name TEXT)');
    await db.execute(
      'CREATE TABLE notes (id INTEGER PRIMARY KEY, guid TEXT, mid INTEGER, flds TEXT, tags TEXT)',
    );
    await db.execute(
      'CREATE TABLE cards (id INTEGER PRIMARY KEY, nid INTEGER, did INTEGER, ord INTEGER)',
    );

    // Notetype config: kind=0 (varint field 1), css='.card {}' (string field 3)
    final ntConfig = Uint8List.fromList([
      ..._pbVarint(1, 0),
      ..._pbString(3, '.card { font-size: 20px; }'),
    ]);
    await db.insert('notetypes', {'id': 10, 'name': 'Vocab', 'config': ntConfig});

    // Insert fields OUT of ordinal order to verify ORDER BY ntid, ord.
    await db.insert('fields', {'ntid': 10, 'ord': 2, 'name': 'Meaning'});
    await db.insert('fields', {'ntid': 10, 'ord': 0, 'name': 'Word'});
    await db.insert('fields', {'ntid': 10, 'ord': 1, 'name': 'Reading'});

    // Template config: q_format (field 1), a_format (field 2), q_browser (field 3)
    final tmplConfig = Uint8List.fromList([
      ..._pbString(1, '<div class="front">{{Word}}</div>'),
      ..._pbString(2, '{{FrontSide}}<hr id=answer><div class="r">{{Reading}}</div><div>{{Meaning}}</div>'),
      ..._pbString(3, '{{Word}}'),
    ]);
    await db.insert('templates', {
      'ntid': 10,
      'ord': 0,
      'name': 'Recognition',
      'config': tmplConfig,
    });

    await db.insert('decks', {'id': 5, 'name': 'Core\x1fKaishi'});
    await db.insert('notes', {
      'id': 1,
      'guid': 'n1',
      'mid': 10,
      'flds': '駅\x1fえき[sound:voice.mp3]\x1fstation',
      'tags': '',
    });
    await db.insert('cards', {'id': 1, 'nid': 1, 'did': 5, 'ord': 0});
  } finally {
    await db.close();
  }
}

List<int> _pbVarint(int field, int value) => [
      ..._encodeVarint((field << 3) | 0),
      ..._encodeVarint(value),
    ];

List<int> _pbString(int field, String value) =>
    _pbBytes(field, utf8.encode(value));

List<int> _pbBytes(int field, List<int> data) => [
      ..._encodeVarint((field << 3) | 2),
      ..._encodeVarint(data.length),
      ...data,
    ];

Uint8List _encodeVarint(int value) {
  final out = <int>[];
  var v = value;
  while (v >= 0x80) {
    out.add((v & 0x7f) | 0x80);
    v >>= 7;
  }
  out.add(v);
  return Uint8List.fromList(out);
}

Future<void> _writeLegacyCollection(
  File target,
  List<Map<String, dynamic>> notes,
) async {
  final db = await databaseFactory.openDatabase(target.path);
  await db.execute(
      'CREATE TABLE col (id INTEGER PRIMARY KEY, models TEXT, decks TEXT)');
  await db.execute(
      'CREATE TABLE notes (id INTEGER PRIMARY KEY, guid TEXT, mid INTEGER, flds TEXT, tags TEXT)');
  await db.execute(
      'CREATE TABLE cards (id INTEGER PRIMARY KEY, nid INTEGER, did INTEGER, ord INTEGER)');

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

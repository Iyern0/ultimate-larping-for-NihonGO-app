import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/dictionary_db.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DictionaryDatabase.instance.resetForTest();
    final assetPath = p.join(Directory.current.path, 'assets', 'koe_dict.db');
    expect(File(assetPath).existsSync(), isTrue, reason: 'assets/koe_dict.db must exist');
    DictionaryDatabase.instance.testDictDbPath = assetPath;
  });

  tearDownAll(() async {
    await DictionaryDatabase.instance.resetForTest();
    DictionaryDatabase.instance.testDictDbPath = null;
  });

  test('romaji, English, and kanji search work offline against koe_dict.db', () async {
    final dict = DictionaryDatabase.instance;

    final taberu = await dict.searchWords('taberu');
    expect(taberu.any((w) => w.kanji == '食べる'), isTrue);

    final eat = await dict.searchWords('eat');
    expect(eat.any((w) => w.kanji == '食べる'), isTrue);

    final counts = await dict.jlptCounts();
    for (final lvl in [5, 4, 3, 2, 1]) {
      expect(counts[lvl], greaterThan(0), reason: 'N$lvl kanji count > 0');
    }

    final kanji = await dict.getKanji('食');
    expect(kanji, isNotNull);
    expect(kanji!.jlpt, 5);
    expect(kanji.radicals, isNotEmpty);

    final examples = await dict.examplesForKanji('食');
    expect(examples, isNotEmpty);

    final strokes = await dict.allKanaStrokes();
    expect(strokes.length, 92);
    expect(strokes['あ'], isNotEmpty);
    expect(strokes['ア'], isNotEmpty);

    final taberuPitch = await dict.lookupPitch('食べる');
    expect(taberuPitch, isNotNull);
    expect(taberuPitch!.downstep, 2);

    final hashiBridge = await dict.lookupPitch('橋', reading: 'はし');
    expect(hashiBridge?.downstep, 2);
    final hashiChop = await dict.lookupPitch('箸', reading: 'はし');
    expect(hashiChop?.downstep, 1);

    final chunks = await dict.spokenChunksForText('食べる');
    expect(chunks, isNotEmpty);

    final deinflectedEat = await dict.lookupSurface('食べちゃった');
    expect(deinflectedEat?.word.headword, '食べる');
    expect(deinflectedEat?.inflectionNote, isNotNull);

    final deinflectedGo = await dict.lookupSurface('行かなかった');
    expect(deinflectedGo?.word.headword, '行く');

    final offsetHit = await dict.lookupAtOffset('昨日、寿司を食べちゃった！', 6);
    expect(offsetHit?.word.headword, '食べる');
  });
}

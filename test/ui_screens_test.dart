import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/models.dart';
import 'package:koe/data/database.dart';
import 'package:koe/data/dictionary_db.dart';
import 'package:koe/data/grammar_patterns.dart';
import 'package:koe/screens/anki_study.dart';
import 'package:koe/screens/decks.dart';
import 'package:koe/screens/dictionary_screen.dart';
import 'package:koe/screens/grammar_builder.dart';
import 'package:koe/screens/grammar_hub.dart';
import 'package:koe/data/grammar_lessons.dart';
import 'package:koe/data/grammar_turns.dart';
import 'package:koe/screens/grammar_lesson.dart';
import 'package:koe/screens/grammar_turn_practice.dart';
import 'package:koe/screens/grammar_units.dart';
import 'package:koe/screens/kana_lab.dart';
import 'package:koe/screens/kanji_progress.dart';
import 'package:koe/screens/speaking_drill.dart';
import 'package:koe/screens/today.dart';
import 'package:koe/theme.dart';

void main() {
  late Directory docsDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    docsDir = await Directory.systemTemp.createTemp('koe_widget_docs_');

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docsDir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    messenger.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.record/messages'),
      (call) async => call.method == 'hasPermission' ? false : null,
    );

    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = p.join(docsDir.path, 'ui_test.db');

    await DictionaryDatabase.instance.resetForTest();
    DictionaryDatabase.instance.testDictDbPath =
        p.join(Directory.current.path, 'assets', 'koe_dict.db');
  });

  tearDownAll(() async {
    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = null;
    await DictionaryDatabase.instance.resetForTest();
    DictionaryDatabase.instance.testDictDbPath = null;
    if (await docsDir.exists()) {
      for (var attempt = 0; attempt < 5; attempt++) {
      try {
        await docsDir.delete(recursive: true);
        break;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    }
  });

  Widget wrapScreen(
    Widget child, {
    Size size = const Size(360, 640),
    double textScale = 1.3,
    Brightness brightness = Brightness.dark,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MaterialApp(
        theme: buildKoeTheme(brightness),
        home: child,
      ),
    );
  }

  Future<void> flushAsync(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (i >= 8 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pumpUntilReady(
    WidgetTester tester,
    Widget widget, {
    Size size = const Size(360, 640),
    double textScale = 1.3,
    Brightness brightness = Brightness.dark,
  }) async {
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(
      wrapScreen(
        widget,
        size: size,
        textScale: textScale,
        brightness: brightness,
      ),
    );
    await flushAsync(tester);
  }

  testWidgets(
      'AnkiStudyScreen renders FSRS-5 4 grades, Easy auto-marks kanji, and finishes cleanly',
      (tester) async {
    final deckId = await tester.runAsync(() async {
      return AppDatabase.instance.replaceDeck(
        const AnkiImportDeck(
          name: 'Core 2k',
          sourceFile: 'core2k.apkg',
          notes: [
            AnkiImportNote(
              guid: 'g1',
              fields: ['駅', 'えき', 'train station'],
              tags: 'n5',
              cards: [
                AnkiImportCard(
                  ordinal: 0,
                  front: '{駅|えき}',
                  back: '{駅|えき}\n---\nえき\ntrain station\n{電車|でんしゃ}が{来|き}ました。[sound:eki.mp3]',
                  simplified: true,
                ),
              ],
            ),
          ],
        ),
      );
    });

    for (final size in [const Size(390, 844), const Size(360, 640)]) {
      final scale = size.width == 360 ? 1.3 : 1.0;
      await pumpUntilReady(
        tester,
        AnkiStudyScreen(key: ValueKey(size), deckId: deckId!, deckName: 'Core 2k'),
        size: size,
        textScale: scale,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Show answer'), findsOneWidget);
      expect(find.text('End'), findsOneWidget);

      await tester.tap(find.text('Show answer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(tester.takeException(), isNull);
      expect(find.text('Again'), findsOneWidget);
      expect(find.text('Hard'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('Easy'), findsOneWidget);
      expect(find.text('1.0×'), findsOneWidget);
      await tester.ensureVisible(find.text('1.0×'));
      await tester.tap(find.text('1.0×'));
      await tester.pump();
      expect(find.text('0.75×'), findsOneWidget);
      expect(find.text('Shadow'), findsOneWidget);
      expect(find.text('SIMPLIFIED'), findsOneWidget);
      expect(find.text('Audio missing'), findsOneWidget);
    }

    // Tap Easy -> completes batch and auto-marks 駅/電/車/来 in kanji_progress.
    await tester.tap(find.text('Easy'));
    await flushAsync(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('1 reviewed'), findsOneWidget);
    expect(find.text('Back to decks'), findsOneWidget);

    final learned = await tester.runAsync(() => AppDatabase.instance.learnedKanji());
    expect(learned?['駅'], 'anki_easy');

    await tester.runAsync(() => AppDatabase.instance.deleteDeck(deckId!));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('SpeakingDrillScreen supports Romaji toggle and mode switching',
      (tester) async {
    await pumpUntilReady(tester, const SpeakingDrillScreen());
    expect(tester.takeException(), isNull);
    expect(find.text('End'), findsNothing);
    expect(find.text('Romaji ON'), findsOneWidget);
    expect(find.text('tomodachi to gohan tabeta.'), findsOneWidget);

    await tester.tap(find.text('Romaji ON'));
    await flushAsync(tester);
    expect(find.text('Romaji OFF'), findsOneWidget);
    expect(find.text('tomodachi to gohan tabeta.'), findsNothing);

    await tester.tap(find.text('60s Retell'));
    await tester.pump();
    expect(find.text('Start 60s talking'), findsOneWidget);
  });

  testWidgets('All redesigned screens render in Dark and Light at 360x640 @ 1.3x without overflow',
      (tester) async {
    final screens = <Widget>[
      const TodayScreen(),
      const GrammarHubScreen(),
      GrammarBuilderScreen(pattern: grammarPatterns.first),
      const DecksScreen(),
      const KanjiProgressScreen(),
      const KanaLabScreen(),
      const DictionaryScreen(),
    ];

    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final screen in screens) {
        await pumpUntilReady(tester, screen, brightness: brightness);
        final ex = tester.takeException();
        expect(
          ex,
          isNull,
          reason:
              '${screen.runtimeType} ($brightness) threw at 360x640 @ 1.3x: $ex',
        );
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('GrammarUnitsScreen lists the six units at 360x640', (tester) async {
    await pumpUntilReady(tester, const GrammarUnitsScreen());
    expect(find.text('Ask for what you need'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump();
    }
    expect(find.text('Keep it going'), findsOneWidget);
  });

  testWidgets('GrammarTurnPractice reveals the model reply and grades',
      (tester) async {
    final library = await tester.runAsync(() => GrammarLibrary.load());
    final turn = library!.units.first.turns.first;
    await pumpUntilReady(
      tester,
      GrammarTurnPractice(title: 'React', turns: [turn]),
    );

    expect(find.text(turn.promptJp), findsOneWidget);
    while (tester.takeException() != null) {}
    await tester.tap(find.text('Reveal'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(turn.replyFor(Audience.friend).jp), findsOneWidget);
    expect(find.text('Nailed it'), findsOneWidget);
    await tester.tap(find.text('Nailed it'));
    await tester.pump(const Duration(milliseconds: 300));
    // Per-player audio channels are UUID-named and cannot be mocked; the
    // resulting platform warnings are not under test.
    while (tester.takeException() != null) {}
  });

  testWidgets('GrammarLessonScreen teaches the form then the build drill',
      (tester) async {
    // Asset-free on purpose: loading the real JSON here deadlocks the suite
    // after the practice test, and the parsing itself is covered separately.
    const lesson = GrammarLesson(
      unitId: 'react',
      form: 'plain form + んだ',
      why: 'Frames the sentence as something the other person can react to.',
      examples: [
        LessonExample(
          jp: '明日、行くんだ。',
          romaji: 'Ashita, iku n da.',
          en: 'I am going tomorrow.',
          audio: 'audio/grammar/lesson-react-1.mp3',
        ),
      ],
      build: [
        BuildItem(en: 'I am going tomorrow.', tokens: ['明日、', '行く', 'んだ。']),
        BuildItem(en: 'I am going today.', tokens: ['今日、', '行く', 'んだ。']),
      ],
    );
    const unit = GrammarUnit(id: 'react', title: 'React', blurb: 'Say it back.', turns: []);
    await pumpUntilReady(
      tester,
      const GrammarLessonScreen(unit: unit, lesson: lesson),
    );

    expect(find.text('THE FORM'), findsOneWidget);
    expect(find.text('plain form + んだ'), findsOneWidget);
    expect(find.text('明日、行くんだ。'), findsOneWidget);

    for (final token in lesson.build.first.tokens) {
      final tile = find.text(token);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Check'));
    await tester.tap(find.text('Check'));
    await tester.pump();
    expect(find.textContaining('2 / 2'), findsOneWidget);
  });
}

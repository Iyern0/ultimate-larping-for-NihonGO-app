import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/models.dart';
import 'package:koe/main.dart';
import 'package:koe/data/database.dart';
import 'package:koe/data/dictionary_db.dart';
import 'package:koe/data/grammar_patterns.dart';
import 'package:koe/data/kana.dart';
import 'package:koe/screens/anki_study.dart';
import 'package:koe/screens/conjugation_sprint.dart';
import 'package:koe/screens/deck_browser.dart';
import 'package:koe/screens/decks.dart';
import 'package:koe/screens/dictionary_screen.dart';
import 'package:koe/screens/grammar_builder.dart';
import 'package:koe/screens/grammar_hub.dart';
import 'package:koe/screens/grammar_library.dart';
import 'package:koe/data/grammar_lessons.dart';
import 'package:koe/data/grammar_turns.dart';
import 'package:koe/screens/grammar_lesson.dart';
import 'package:koe/screens/grammar_turn_practice.dart';
import 'package:koe/screens/grammar_units.dart';
import 'package:koe/screens/kana_lab.dart';
import 'package:koe/screens/kanji_progress.dart';
import 'package:koe/screens/progress_hub.dart';
import 'package:koe/screens/speaking_drill.dart';
import 'package:koe/screens/today.dart';
import 'package:koe/screens/vocab_hub.dart';
import 'package:koe/screens/words.dart';
import 'package:koe/theme.dart';
import 'package:koe/ui/shadow_loop_bar.dart';
import 'package:koe/ui/tappable_jp_text.dart';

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
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => 1,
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
    for (var i = 0; i < 60; i++) {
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
      'AnkiStudyScreen renders FSRS-5 4 grades, lets user choose kanji on Easy, and supports Speak mode',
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

    try {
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
        expect(find.text('Standard'), findsOneWidget);
        expect(find.text('Listen'), findsOneWidget);
        expect(find.text('Speak'), findsOneWidget);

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

      // Tap Easy -> opens selective kanji picker; choose ONLY 駅!
      await tester.tap(find.text('Easy'));
      await flushAsync(tester);

      expect(find.text('Which kanji do you know?'), findsOneWidget);
      await tester.tap(find.text('駅').last);
      await tester.pump();
      await tester.ensureVisible(find.text('Mark 1 learned'));
      await tester.tap(find.text('Mark 1 learned'));
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('1 reviewed').evaluate().isNotEmpty) break;
      }

      expect(tester.takeException(), isNull);
      expect(find.text('1 reviewed'), findsOneWidget);
      expect(find.text('Back to decks'), findsOneWidget);

      final learned = await tester.runAsync(() => AppDatabase.instance.learnedKanji());
      expect(learned?['駅'], 'anki_easy');
      expect(learned?.containsKey('電'), isFalse);
      expect(learned?.containsKey('車'), isFalse);
      expect(learned?.containsKey('来'), isFalse);
    } finally {
      await tester.runAsync(() => AppDatabase.instance.deleteDeck(deckId!));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 11));
    }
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
      const GrammarLibraryScreen(),
      GrammarBuilderScreen(pattern: grammarPatterns.first),
      const DecksScreen(),
      const DeckBrowserScreen(deckId: 1, deckName: 'Sample'),
      const VocabHubScreen(),
      const KanjiProgressScreen(),
      const KanaLabScreen(),
      const ProgressHubScreen(),
      const DictionaryScreen(),
      const WordsScreen(),
      const ConjugationSprintScreen(),
    ];

    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final screen in screens) {
        await pumpUntilReady(tester, screen, brightness: brightness);
        final ex = tester.takeException();
        expect(
          ex,
          isNull,
          reason:
              '${screen.runtimeType} ($brightness) threw at 360x640 @ 1.3x: $ex\n${ex?.toStringDeep()}',
        );
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('HomeShell switches 4 tabs cleanly, Progress N1 lazy grid works, and Today routes 2/3',
      (tester) async {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      await pumpUntilReady(tester, const HomeShell(), brightness: brightness);
      expect(tester.takeException(), isNull);

      for (final label in ['Grammar', 'Vocab', 'Progress', 'Home']) {
        await tester.tap(find.text(label).last);
        await flushAsync(tester);
        expect(
          tester.takeException(),
          isNull,
          reason: 'HomeShell tab $label ($brightness) threw at 360x640 @ 1.3x',
        );
      }
    }

    // Verify N1 lazy SliverGrid (1,401 kanji) and Kana Lab sub-tab inside ProgressHubScreen
    await pumpUntilReady(tester, const ProgressHubScreen());
    await tester.tap(find.text('N1'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Kana Lab'));
    await flushAsync(tester);
    expect(tester.takeException(), isNull);

    // Verify VocabHubScreen sub-tabs
    await pumpUntilReady(tester, const VocabHubScreen());
    await tester.tap(find.text('Word Bank'));
    await flushAsync(tester);
    expect(tester.takeException(), isNull);

    int? openedTab;
    await pumpUntilReady(
      tester,
      TodayScreen(onOpenTab: (i) => openedTab = i),
      brightness: Brightness.dark,
    );
    await tester.ensureVisible(find.text('JLPT N5 KANJI'));
    await tester.tap(find.text('JLPT N5 KANJI'));
    await tester.pump();
    expect(openedTab, 3);

    await tester.ensureVisible(find.text('Import .apkg deck'));
    await tester.tap(find.text('Import .apkg deck'));
    await tester.pump();
    expect(openedTab, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('GrammarUnitsScreen lists Mixed Conversation and the six units at 360x640', (tester) async {
    await pumpUntilReady(tester, const GrammarUnitsScreen());
    expect(find.text('Mixed Conversation'), findsOneWidget);
    expect(find.text('60s Reflex Sprint'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('React'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('React'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ask for what you need'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ask for what you need'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Keep it going'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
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

  testWidgets('GrammarLessonScreen walks model, register, contract, reply, shadow',
      (tester) async {
    const lesson = GrammarLesson(
      unitId: 'react',
      scene: 'A friend asks why you stopped eating out.',
      stance: 'んだ adds "it is because".',
      model: LessonLine(
        jp: '来月、日本に行くんだ。',
        romaji: 'Raigetsu, Nihon ni iku n da.',
        en: 'I am going next month, that is why.',
        audio: 'stance-react-model.mp3',
      ),
      registers: [
        RegisterLine(
          label: 'casual',
          jp: '来月、日本に行くんだ。',
          romaji: 'raigetsu iku n da',
          note: 'friends',
          audio: 'stance-react-model.mp3',
        ),
        RegisterLine(
          label: 'neutral',
          jp: '来月、日本に行くんです。',
          romaji: 'raigetsu iku n desu',
          note: 'polite',
          audio: 'stance-react-reg2.mp3',
        ),
        RegisterLine(
          label: 'formal',
          jp: '来月、日本へ行く予定です。',
          romaji: 'raigetsu iku yotei desu',
          note: 'plan',
          audio: 'stance-react-reg3.mp3',
        ),
      ],
      answer: 0,
      contracts: [
        ContractPair(base: '行くのだ', casual: '行くんだ', hint: 'のだ to んだ'),
      ],
      friend: LessonLine(
        jp: '貯金してるの？',
        romaji: 'chokin shiteru no?',
        en: 'saving?',
        audio: 'stance-react-friend.mp3',
      ),
      replies: [
        ReplyOption(jp: 'うん、行くんだ。', romaji: 'un iku n da', note: 'natural', natural: true),
        ReplyOption(jp: 'はい、行きます。', romaji: 'hai ikimasu', note: 'stiff', natural: false),
      ],
      chunks: ['来月、', '日本に', '行くんだ。'],
    );
    const unit = GrammarUnit(id: 'react', title: 'React', blurb: 'b', turns: []);
    await pumpUntilReady(
      tester,
      const GrammarLessonScreen(unit: unit, lesson: lesson),
    );

    expect(find.text('What it is doing: んだ adds "it is because".'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pump();

    await tester.tap(find.text('来月、日本に行くんだ。'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pump();

    await tester.tap(find.text('Show me'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pump();

    await tester.ensureVisible(find.text('うん、行くんだ。'));
    await tester.pump();
    await tester.tap(find.text('うん、行くんだ。'));
    await tester.pump();
    await tester.ensureVisible(find.text('I said it out loud'));
    await tester.pump();
    await tester.tap(find.text('I said it out loud'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pump();

    for (final chunk in lesson.chunks) {
      await tester.ensureVisible(find.text(chunk));
      await tester.pump();
      await tester.tap(find.text(chunk));
      await tester.pump();
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
    await tester.pump();

    expect(find.text('Use it in 20 turns'), findsOneWidget);
  });

  testWidgets('GrammarLessonScreen and GrammarTurnPractice exit via End, Back button, and system maybePop',
      (tester) async {
    final library = await tester.runAsync(() => GrammarLibrary.load());
    final turn = library!.units.first.turns.first;
    const lesson = GrammarLesson(
      unitId: 'react',
      scene: 'A friend asks why you stopped eating out.',
      stance: 'んだ adds "it is because".',
      model: LessonLine(
        jp: '来月、日本に行くんだ。',
        romaji: 'Raigetsu, Nihon ni iku n da.',
        en: 'I am going next month, that is why.',
        audio: 'stance-react-model.mp3',
      ),
      registers: [
        RegisterLine(
          label: 'casual',
          jp: '来月、日本に行くんだ。',
          romaji: 'raigetsu iku n da',
          note: 'friends',
          audio: 'stance-react-model.mp3',
        ),
      ],
      answer: 0,
      contracts: [
        ContractPair(base: '行くのだ', casual: '行くんだ', hint: 'のだ to んだ'),
      ],
      friend: LessonLine(
        jp: '貯金してるの？',
        romaji: 'chokin shiteru no?',
        en: 'saving?',
        audio: 'stance-react-friend.mp3',
      ),
      replies: [
        ReplyOption(jp: 'うん、行くんだ。', romaji: 'un iku n da', note: 'natural', natural: true),
      ],
      chunks: ['来月、', '日本に', '行くんだ。'],
    );
    const unit = GrammarUnit(id: 'react', title: 'React', blurb: 'b', turns: []);

    Future<void> verifyAllExits(Widget Function() builder, String marker) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      late BuildContext rootCtx;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildKoeTheme(Brightness.dark),
          home: Builder(
            builder: (context) {
              rootCtx = context;
              return const Scaffold(body: Center(child: Text('CALLER_ROOT')));
            },
          ),
        ),
      );
      await tester.pump();

      Future<void> pushRoute() async {
        unawaited(
          Navigator.of(rootCtx).push(
            MaterialPageRoute<void>(builder: (_) => builder()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text(marker), findsOneWidget);
      }

      Future<void> settleBack() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('CALLER_ROOT'), findsOneWidget);
        expect(find.text(marker), findsNothing);
      }

      // 1. Tap 'End' button
      await pushRoute();
      await tester.tap(find.text('End'));
      await settleBack();

      // 2. Tap leading 'Back' IconButton
      await pushRoute();
      await tester.tap(find.byTooltip('Back'));
      await settleBack();

      // 3. System back / Navigator.maybePop()
      await pushRoute();
      final childCtx = tester.element(find.text(marker));
      await Navigator.of(childCtx).maybePop();
      await settleBack();
    }

    await verifyAllExits(
      () => GrammarTurnPractice(title: 'React', turns: [turn]),
      'Pick who you are talking to, then answer out loud.',
    );
    await verifyAllExits(
      () => const GrammarLessonScreen(unit: unit, lesson: lesson),
      'One move, then use it.',
    );

    // Silence unmocked UUID audioplayers channel exceptions during disposal.
    while (tester.takeException() != null) {}
  });

  testWidgets('ConjugationSprintScreen walks setup -> reveal -> grade -> done cleanly',
      (tester) async {
    await pumpUntilReady(tester, const ConjugationSprintScreen());
    expect(find.text('Start Sprint'), findsOneWidget);

    await tester.ensureVisible(find.text('Untimed'));
    await tester.tap(find.text('Untimed'));
    await tester.pump();
    await tester.tap(find.text('Start Sprint'));
    await tester.pump();

    expect(find.text('Reveal answer'), findsOneWidget);
    await tester.tap(find.text('Reveal answer'));
    await tester.pump();

    expect(find.text('Got it!'), findsOneWidget);
    await tester.tap(find.text('Got it!'));
    await tester.pump();
    expect(find.text('✓ 1  ·  Streak 1'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pump();
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Sprint Again'), findsOneWidget);
  });

  testWidgets('TodayScreen Settings sheet opens and persists retention + daily new cap',
      (tester) async {
    await pumpUntilReady(tester, const TodayScreen());
    await tester.tap(find.byTooltip('Study settings'));
    await flushAsync(tester);

    expect(find.text('Study Settings'), findsOneWidget);
    await tester.tap(find.text('20 / day'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump();
    await tester.tap(find.text('95%'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump();

    final savedNew = await tester.runAsync(
      () => AppDatabase.instance.getIntSetting('fsrs_new_per_day', defaultValue: 10),
    );
    final savedRet = await tester.runAsync(
      () => AppDatabase.instance.getDoubleSetting('fsrs_retention_target', defaultValue: 0.9),
    );
    expect(savedNew, 20);
    expect(savedRet, closeTo(0.95, 0.001));
  });

  testWidgets('TappableJpText opens WordDetailSheet with deinflected word and ShadowLoopBar renders cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(
      wrapScreen(
        const Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TappableJpText('食べちゃった', style: TextStyle(fontSize: 22)),
              SizedBox(height: 16),
              ShadowLoopBar(ttsText: '食べちゃった'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Shadow Loop'), findsOneWidget);
    await tester.tap(find.byType(TappableJpText));
    await flushAsync(tester);

    expect(find.text('食べる'), findsOneWidget);
  });

  test('buildShuffledKanaQuizOrder never returns aiueo order, never repeats previous order, and avoids boundary repeat',
      () {
    final naturalIds = [for (final c in hiragana) c.id];
    final random = math.Random(12345);
    List<String>? prevOrder;
    String? avoidFirst;

    for (var round = 0; round < 50; round++) {
      final next = buildShuffledKanaQuizOrder(
        hiragana,
        random,
        previousOrderIds: prevOrder,
        avoidFirstId: avoidFirst,
      );
      final nextIds = [for (final c in next) c.id];
      expect(nextIds.length, hiragana.length);
      expect(nextIds.toSet(), naturalIds.toSet());
      expect(nextIds, isNot(equals(naturalIds)));
      if (prevOrder != null) {
        expect(nextIds, isNot(equals(prevOrder)));
      }
      if (avoidFirst != null) {
        expect(nextIds.first, isNot(equals(avoidFirst)));
      }
      prevOrder = nextIds;
      avoidFirst = nextIds.last;
    }

    // Adversarial RNG always returning 0 must still satisfy all guards via fallback.
    final zeroRng = _ZeroRandom();
    final small = hiragana.take(3).toList();
    final smallNatural = [for (final c in small) c.id];
    final firstSmall = buildShuffledKanaQuizOrder(
      small,
      zeroRng,
      previousOrderIds: smallNatural,
      avoidFirstId: smallNatural.first,
    );
    expect([for (final c in firstSmall) c.id], isNot(equals(smallNatural)));
    expect(firstSmall.first.id, isNot(equals(smallNatural.first)));

    final zeroHiragana = buildShuffledKanaQuizOrder(
      hiragana,
      zeroRng,
      previousOrderIds: naturalIds,
      avoidFirstId: naturalIds.first,
    );
    expect([for (final c in zeroHiragana) c.id], isNot(equals(naturalIds)));
    expect(zeroHiragana.first.id, isNot(equals(naturalIds.first)));
  });

  testWidgets('KanaLabScreen Quiz uses shuffled non-aiueo order and reshuffles on re-entry and script switch',
      (tester) async {
    String currentQuizGlyph() {
      final glyphText = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => t.style?.fontSize == 96);
      return glyphText.data!;
    }

    Future<void> scrollAndTap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
    }

    await pumpUntilReady(tester, KanaLabScreen(random: math.Random(42)));
    await scrollAndTap(find.text('Quiz'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final byGlyph = {for (final c in hiragana) c.glyph: c};
    final seen = <String>[];
    for (var i = 0; i < 6; i++) {
      final glyph = currentQuizGlyph();
      expect(byGlyph.containsKey(glyph), isTrue);
      seen.add(glyph);

      final romaji = byGlyph[glyph]!.romaji;
      await scrollAndTap(find.text(romaji));
      await flushAsync(tester);
      expect(tester.takeException(), isNull);

      await scrollAndTap(find.text('Next question'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    expect(seen, isNot(equals(['あ', 'い', 'う', 'え', 'お', 'か'])));
    expect(seen.toSet().length, 6);

    final lastQuizGlyphBeforeLeave = currentQuizGlyph();
    await scrollAndTap(find.text('Draw'));
    await tester.pump();
    await scrollAndTap(find.text('Quiz'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final reenteredGlyph = currentQuizGlyph();
    expect(reenteredGlyph, isNot(equals(lastQuizGlyphBeforeLeave)));

    await scrollAndTap(find.text('Katakana'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final katakanaGlyphs = {for (final c in katakana) c.glyph};
    expect(katakanaGlyphs.contains(currentQuizGlyph()), isTrue);
  });
}

class _ZeroRandom implements math.Random {
  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0.0;

  @override
  int nextInt(int max) => 0;
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:koe/data/anki/models.dart';
import 'package:koe/data/database.dart';
import 'package:koe/screens/anki_study.dart';
import 'package:koe/screens/decks.dart';
import 'package:koe/screens/grammar_drill.dart';
import 'package:koe/screens/naturalness_drill.dart';
import 'package:koe/screens/progress.dart';
import 'package:koe/screens/retell_screen.dart';
import 'package:koe/screens/review.dart';
import 'package:koe/screens/speaking_drill.dart';
import 'package:koe/screens/today.dart';
import 'package:koe/screens/vocab_drill.dart';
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
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.record/messages'),
      (call) async => call.method == 'hasPermission' ? false : null,
    );

    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = p.join(docsDir.path, 'ui_test.db');
  });

  tearDownAll(() async {
    await AppDatabase.instance.resetForTest();
    AppDatabase.instance.testDbPath = null;
    if (await docsDir.exists()) {
      await docsDir.delete(recursive: true);
    }
  });

  Widget wrapScreen(
    Widget child, {
    Size size = const Size(360, 640),
    double textScale = 1.3,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MaterialApp(
        theme: buildKoeTheme(Brightness.dark),
        home: child,
      ),
    );
  }

  Future<void> flushAsync(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpUntilReady(
    WidgetTester tester,
    Widget widget, {
    Size size = const Size(360, 640),
    double textScale = 1.3,
  }) async {
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(wrapScreen(widget, size: size, textScale: textScale));
    await flushAsync(tester);
  }

  testWidgets('AnkiStudyScreen renders front, structured back, audio and finishes cleanly',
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
      expect(find.text("Didn't get it"), findsOneWidget);
      expect(find.text('Got it'), findsOneWidget);
      expect(find.text('SIMPLIFIED'), findsOneWidget);
      expect(find.text('Audio missing'), findsOneWidget);
    }

    await tester.tap(find.text('Got it'));
    await flushAsync(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.text('Back to decks'), findsOneWidget);

    await tester.runAsync(() => AppDatabase.instance.deleteDeck(deckId!));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('RetellScreen renders Start talking primary button (regression check)',
      (tester) async {
    await pumpUntilReady(tester, const RetellScreen());
    expect(tester.takeException(), isNull);
    expect(find.text('Start talking'), findsOneWidget);

    await tester.tap(find.text('Start talking'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));

    await tester.tap(find.text('End'));
    await tester.pump();
    expect(find.text('Leave this session?'), findsOneWidget);

    await tester.tap(find.text('Leave'));
    await tester.pump();
  });

  testWidgets('SpeakingDrillScreen as tab root has no End button and degrades gracefully',
      (tester) async {
    await pumpUntilReady(tester, const SpeakingDrillScreen());
    expect(tester.takeException(), isNull);
    expect(find.text('End'), findsNothing);
    expect(find.text('Check mic again'), findsOneWidget);
  });

  testWidgets('All main and drill screens render at 360x640 with 1.3x text scale without overflow',
      (tester) async {
    final screens = <Widget>[
      const TodayScreen(),
      const DecksScreen(),
      const ReviewScreen(),
      const ProgressScreen(),
      const VocabDrillScreen(),
      const GrammarDrillScreen(),
      const NaturalnessDrillScreen(),
    ];

    for (final screen in screens) {
      await pumpUntilReady(tester, screen);
      expect(
        tester.takeException(),
        isNull,
        reason: '${screen.runtimeType} threw an exception at 360x640 @ 1.3x',
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });
}

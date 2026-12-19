import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:koe/theme.dart';
import 'package:koe/ui/pitch_accent.dart';

void main() {
  test('splitMorae combines small glides with preceding kana', () {
    expect(splitMorae('きょう'), ['きょ', 'う']);
    expect(splitMorae('しゃしん'), ['しゃ', 'し', 'ん']);
    expect(splitMorae('たべる'), ['た', 'べ', 'る']);
  });

  test('pitchLevels matches Heiban, Atamadaka, Nakadaka, and Odaka rules', () {
    expect(pitchLevels(3, 0), [false, true, true]); // Heiban
    expect(pitchLevels(3, 1), [true, false, false]); // Atamadaka
    expect(pitchLevels(3, 2), [false, true, false]); // Nakadaka
    expect(pitchLevels(4, 3), [false, true, true, false]); // Nakadaka
    expect(pitchLevels(3, 3), [false, true, true]); // Odaka
  });

  testWidgets('PitchAccentBadge renders morae and pattern label cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKoeTheme(Brightness.dark),
        home: const Scaffold(
          body: Center(
            child: PitchAccentBadge(reading: 'たべる', downstep: 2),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('た'), findsOneWidget);
    expect(find.text('べ'), findsOneWidget);
    expect(find.text('る'), findsOneWidget);
    expect(find.text('Nakadaka [2]'), findsOneWidget);
  });
}

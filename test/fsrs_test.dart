import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:koe/services/fsrs.dart';

void main() {
  test('interval(S, 0.9) == S within 1e-6', () {
    for (final s in [0.5, 1.0, 7.5, 30.0, 250.0]) {
      expect(Fsrs.rawIntervalDays(s, 0.9), closeTo(s, 1e-6));
    }
  });

  test('interval decreases monotonically in retention target and 0.85/0.9 ≈ 1.64', () {
    const s = 20.0;
    final i95 = Fsrs.rawIntervalDays(s, 0.95);
    final i90 = Fsrs.rawIntervalDays(s, 0.90);
    final i85 = Fsrs.rawIntervalDays(s, 0.85);
    final i80 = Fsrs.rawIntervalDays(s, 0.80);

    expect(i95, lessThan(i90));
    expect(i90, lessThan(i85));
    expect(i85, lessThan(i80));
    expect(i85 / i90, closeTo(1.64, 0.05));
  });

  test('new-card initial stability matches w[0..3] in ascending order', () {
    final sAgain = Fsrs.initialStability(FsrsGrade.again);
    final sHard = Fsrs.initialStability(FsrsGrade.hard);
    final sGood = Fsrs.initialStability(FsrsGrade.good);
    final sEasy = Fsrs.initialStability(FsrsGrade.easy);

    expect(sAgain, closeTo(Fsrs.defaultWeights[0], 1e-9));
    expect(sHard, closeTo(Fsrs.defaultWeights[1], 1e-9));
    expect(sGood, closeTo(Fsrs.defaultWeights[2], 1e-9));
    expect(sEasy, closeTo(Fsrs.defaultWeights[3], 1e-9));
    expect(sAgain < sHard && sHard < sGood && sGood < sEasy, isTrue);
  });

  test('S_next strictly increases across Hard < Good < Easy for fixed (S, D, R)', () {
    const s = 12.0;
    const d = 5.0;
    const r = 0.88;

    final sHard = Fsrs.nextRecallStability(
      stability: s,
      difficulty: d,
      retrievability: r,
      grade: FsrsGrade.hard,
    );
    final sGood = Fsrs.nextRecallStability(
      stability: s,
      difficulty: d,
      retrievability: r,
      grade: FsrsGrade.good,
    );
    final sEasy = Fsrs.nextRecallStability(
      stability: s,
      difficulty: d,
      retrievability: r,
      grade: FsrsGrade.easy,
    );

    expect(sHard, lessThan(sGood));
    expect(sGood, lessThan(sEasy));
  });

  test('lapse never increases stability across (S, D, R) grid', () {
    for (final s in [0.5, 3.0, 15.0, 120.0]) {
      for (final d in [1.0, 5.0, 10.0]) {
        for (final r in [0.2, 0.6, 0.95]) {
          final next = Fsrs.nextLapseStability(
            stability: s,
            difficulty: d,
            retrievability: r,
          );
          expect(next, lessThanOrEqualTo(s));
        }
      }
    }
  });

  test('difficulty stays within [1, 10] across 10,000 random grades', () {
    final rng = math.Random(42);
    var d = Fsrs.initialDifficulty(FsrsGrade.good);
    for (var i = 0; i < 10000; i++) {
      final grade = FsrsGrade.values[rng.nextInt(4)];
      d = Fsrs.nextDifficulty(d, grade);
      expect(d, inInclusiveRange(1.0, 10.0));
    }
  });

  test('clamps hold between 1 and 1825 days and fuzz stays within ±5%', () {
    expect(Fsrs.clampAndFuzzDays(0.1, applyFuzz: false), 1);
    expect(Fsrs.clampAndFuzzDays(99999.0, applyFuzz: false), 1825);

    final rng = math.Random(7);
    for (var i = 0; i < 200; i++) {
      final fuzzed = Fsrs.clampAndFuzzDays(100.0, random: rng, applyFuzz: true);
      expect(fuzzed, inInclusiveRange(95, 105));
    }
  });

  test('learning steps are exempt from fuzz and re-queue in minutes', () {
    final now = DateTime(2026, 12, 10, 10, 0);
    const fresh = FsrsCardState.fresh();

    final again = Fsrs.review(card: fresh, grade: FsrsGrade.again, now: now);
    final hard = Fsrs.review(card: fresh, grade: FsrsGrade.hard, now: now);
    final good = Fsrs.review(card: fresh, grade: FsrsGrade.good, now: now);
    final easy = Fsrs.review(card: fresh, grade: FsrsGrade.easy, now: now);

    expect(again.interval, const Duration(minutes: 1));
    expect(hard.interval, const Duration(minutes: 6));
    expect(good.interval, const Duration(minutes: 10));
    expect(easy.isLearningStep, isFalse);
    expect(easy.interval.inDays, greaterThanOrEqualTo(1));
  });
}

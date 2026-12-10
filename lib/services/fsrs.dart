import 'dart:math' as math;

/// Four recall grades exposed to the learner on card reveal.
enum FsrsGrade {
  again(1, 'Again'),
  hard(2, 'Hard'),
  good(3, 'Good'),
  easy(4, 'Easy');

  const FsrsGrade(this.value, this.label);
  final int value;
  final String label;

  static FsrsGrade fromValue(int value) {
    return FsrsGrade.values.firstWhere(
      (g) => g.value == value,
      orElse: () => FsrsGrade.good,
    );
  }
}

/// Lifecycle state of a card inside `card_state`.
enum FsrsCardLifecycle {
  newCard(0),
  learning(1),
  review(2),
  relearning(3);

  const FsrsCardLifecycle(this.value);
  final int value;

  static FsrsCardLifecycle fromValue(int value) {
    return FsrsCardLifecycle.values.firstWhere(
      (s) => s.value == value,
      orElse: () => FsrsCardLifecycle.newCard,
    );
  }
}

/// Immutable snapshot of one card's scheduling parameters.
class FsrsCardState {
  const FsrsCardState({
    required this.state,
    this.dueAt,
    required this.stability,
    required this.difficulty,
    required this.reps,
    required this.lapses,
    required this.learningStep,
    this.lastReviewAt,
    this.suspended = false,
  });

  const FsrsCardState.fresh()
      : state = FsrsCardLifecycle.newCard,
        dueAt = null,
        stability = 0,
        difficulty = 0,
        reps = 0,
        lapses = 0,
        learningStep = 0,
        lastReviewAt = null,
        suspended = false;

  final FsrsCardLifecycle state;
  final DateTime? dueAt;
  final double stability;
  final double difficulty;
  final int reps;
  final int lapses;
  final int learningStep;
  final DateTime? lastReviewAt;
  final bool suspended;

  FsrsCardState copyWith({
    FsrsCardLifecycle? state,
    DateTime? dueAt,
    bool clearDueAt = false,
    double? stability,
    double? difficulty,
    int? reps,
    int? lapses,
    int? learningStep,
    DateTime? lastReviewAt,
    bool? suspended,
  }) {
    return FsrsCardState(
      state: state ?? this.state,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      stability: stability ?? this.stability,
      difficulty: difficulty ?? this.difficulty,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      learningStep: learningStep ?? this.learningStep,
      lastReviewAt: lastReviewAt ?? this.lastReviewAt,
      suspended: suspended ?? this.suspended,
    );
  }
}

/// Output of scheduling one card with one grade.
class FsrsReviewResult {
  const FsrsReviewResult({
    required this.nextState,
    required this.interval,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.isLearningStep,
  });

  final FsrsCardState nextState;
  final Duration interval;
  final double elapsedDays;
  final double scheduledDays;
  final bool isLearningStep;
}

/// Pure-Dart FSRS-5 scheduler. No Flutter, no SQLite, and no `DateTime.now()`
/// inside the math — callers pass `now` explicitly for deterministic testing.
abstract final class Fsrs {
  const Fsrs._();

  static const double factor = 19.0 / 81.0;
  static const double decay = -0.5;
  static const int minReviewDays = 1;
  static const int maxReviewDays = 1825;

  /// Published FSRS-5 default weights (`w[0..18]`).
  static const List<double> defaultWeights = [
    0.40255, // w0: initial stability Again
    1.18385, // w1: initial stability Hard
    3.17300, // w2: initial stability Good
    15.69105, // w3: initial stability Easy
    7.19490, // w4: initial difficulty
    0.53450, // w5: difficulty slope
    1.46040, // w6: difficulty delta
    0.00460, // w7: difficulty mean reversion
    1.54575, // w8: recall stability gain
    0.11920, // w9: stability saturation
    1.01925, // w10: retrievability gain
    1.93950, // w11: lapse stability base
    0.11000, // w12: lapse difficulty factor
    0.29605, // w13: lapse stability power
    2.26980, // w14: lapse retrievability gain
    0.23150, // w15: hard penalty
    2.98980, // w16: easy bonus
    0.51655, // w17: reserved FSRS-5.5 short-term
    0.66210, // w18: reserved FSRS-5.5 short-term
  ];

  /// Retrievability `R(t, S) = (1 + FACTOR * t / S) ^ DECAY`.
  static double retrievability(double elapsedDays, double stability) {
    if (stability <= 0) return 0;
    final t = math.max(0.0, elapsedDays);
    return math.pow(1.0 + factor * t / stability, decay).toDouble();
  }

  /// Unclamped interval in days: `(S / FACTOR) * (r^(1/DECAY) - 1)`.
  static double rawIntervalDays(double stability, double retentionTarget) {
    final s = math.max(0.01, stability);
    final r = retentionTarget.clamp(0.5, 0.99);
    return (s / factor) * (math.pow(r, 1.0 / decay).toDouble() - 1.0);
  }

  /// Initial stability `S0(G) = w[G - 1]`.
  static double initialStability(FsrsGrade grade) {
    return defaultWeights[grade.value - 1];
  }

  /// Initial difficulty `D0(G) = clamp(w4 - exp(w5 * (G - 1)) + 1, 1, 10)`.
  static double initialDifficulty(FsrsGrade grade) {
    final w4 = defaultWeights[4];
    final w5 = defaultWeights[5];
    final raw = w4 - math.exp(w5 * (grade.value - 1)) + 1.0;
    return raw.clamp(1.0, 10.0);
  }

  /// Updated difficulty after a graded review, clamped to `[1, 10]`.
  static double nextDifficulty(double currentD, FsrsGrade grade) {
    final w6 = defaultWeights[6];
    final w7 = defaultWeights[7];
    final d0Easy = initialDifficulty(FsrsGrade.easy);
    final dPrime = currentD - w6 * (grade.value - 3);
    final dDoublePrime = w7 * d0Easy + (1.0 - w7) * dPrime;
    return dDoublePrime.clamp(1.0, 10.0);
  }

  /// Updated stability on a recall (`Hard`, `Good`, or `Easy`).
  static double nextRecallStability({
    required double stability,
    required double difficulty,
    required double retrievability,
    required FsrsGrade grade,
  }) {
    assert(grade != FsrsGrade.again);
    final w8 = defaultWeights[8];
    final w9 = defaultWeights[9];
    final w10 = defaultWeights[10];
    final w15 = defaultWeights[15];
    final w16 = defaultWeights[16];

    final s = math.max(0.01, stability);
    final d = difficulty.clamp(1.0, 10.0);
    final r = retrievability.clamp(0.0, 1.0);

    final grow = math.exp(w8) *
        (11.0 - d) *
        math.pow(s, -w9).toDouble() *
        (math.exp(w10 * (1.0 - r)) - 1.0);
    final penalty = grade == FsrsGrade.hard ? w15 : 1.0;
    final bonus = grade == FsrsGrade.easy ? w16 : 1.0;
    return s * (1.0 + grow * penalty * bonus);
  }

  /// Updated stability on a lapse (`Again`). Never exceeds prior `stability`.
  static double nextLapseStability({
    required double stability,
    required double difficulty,
    required double retrievability,
  }) {
    final w11 = defaultWeights[11];
    final w12 = defaultWeights[12];
    final w13 = defaultWeights[13];
    final w14 = defaultWeights[14];

    final s = math.max(0.01, stability);
    final d = difficulty.clamp(1.0, 10.0);
    final r = retrievability.clamp(0.0, 1.0);

    final nextS = w11 *
        math.pow(d, -w12).toDouble() *
        (math.pow(s + 1.0, w13).toDouble() - 1.0) *
        math.exp(w14 * (1.0 - r));
    return math.min(nextS, s);
  }

  /// Clamps a review interval to `[1, 1825]` days and optionally applies ±5%
  /// fuzz (deterministic when [random] is omitted/previewed).
  static int clampAndFuzzDays(
    double rawDays, {
    math.Random? random,
    bool applyFuzz = true,
  }) {
    final clamped = rawDays.round().clamp(minReviewDays, maxReviewDays);
    if (!applyFuzz || clamped <= 2) return clamped;

    final delta = math.max(1, (clamped * 0.05).round());
    final minAllowed = math.max(minReviewDays, clamped - delta);
    final maxAllowed = math.min(maxReviewDays, clamped + delta);
    if (random == null) return clamped;
    final span = maxAllowed - minAllowed + 1;
    return minAllowed + random.nextInt(span);
  }

  /// Compute the next card state and interval for [card] graded [grade] at [now].
  static FsrsReviewResult review({
    required FsrsCardState card,
    required FsrsGrade grade,
    required DateTime now,
    double retentionTarget = 0.90,
    int leechThreshold = 8,
    math.Random? random,
    bool applyFuzz = true,
  }) {
    final elapsedDays = card.lastReviewAt == null
        ? 0.0
        : math.max(
            0.0,
            now.difference(card.lastReviewAt!).inMinutes / (60.0 * 24.0),
          );

    final nextReps = card.reps + 1;
    final isLapse = grade == FsrsGrade.again;
    final nextLapses = isLapse && card.state == FsrsCardLifecycle.review
        ? card.lapses + 1
        : (isLapse && card.state == FsrsCardLifecycle.relearning
            ? card.lapses + 1
            : card.lapses);
    final suspended = nextLapses >= leechThreshold;

    // 1. New, Learning, or Relearning cards follow short learning steps until
    //    they graduate on Good (after step) or Easy (immediately).
    if (card.state == FsrsCardLifecycle.newCard) {
      final s0 = initialStability(grade);
      final d0 = initialDifficulty(grade);

      if (grade == FsrsGrade.easy) {
        final days = clampAndFuzzDays(
          rawIntervalDays(s0, retentionTarget),
          random: random,
          applyFuzz: applyFuzz,
        );
        final interval = Duration(days: days);
        return FsrsReviewResult(
          nextState: card.copyWith(
            state: FsrsCardLifecycle.review,
            dueAt: now.add(interval),
            stability: s0,
            difficulty: d0,
            reps: nextReps,
            lapses: isLapse ? card.lapses + 1 : card.lapses,
            learningStep: 0,
            lastReviewAt: now,
            suspended: false,
          ),
          interval: interval,
          elapsedDays: elapsedDays,
          scheduledDays: days.toDouble(),
          isLearningStep: false,
        );
      }

      final stepMinutes = switch (grade) {
        FsrsGrade.again => 1,
        FsrsGrade.hard => 6,
        FsrsGrade.good => 10,
        FsrsGrade.easy => 10,
      };
      final interval = Duration(minutes: stepMinutes);
      return FsrsReviewResult(
        nextState: card.copyWith(
          state: FsrsCardLifecycle.learning,
          dueAt: now.add(interval),
          stability: s0,
          difficulty: d0,
          reps: nextReps,
          lapses: card.lapses,
          learningStep: grade == FsrsGrade.good ? 1 : 0,
          lastReviewAt: now,
          suspended: false,
        ),
        interval: interval,
        elapsedDays: elapsedDays,
        scheduledDays: stepMinutes / (60.0 * 24.0),
        isLearningStep: true,
      );
    }

    if (card.state == FsrsCardLifecycle.learning ||
        card.state == FsrsCardLifecycle.relearning) {
      final baseS = card.stability > 0 ? card.stability : initialStability(grade);
      final baseD = card.difficulty > 0 ? card.difficulty : initialDifficulty(grade);

      if (grade == FsrsGrade.again) {
        const interval = Duration(minutes: 1);
        return FsrsReviewResult(
          nextState: card.copyWith(
            state: card.state,
            dueAt: now.add(interval),
            stability: baseS,
            difficulty: nextDifficulty(baseD, grade),
            reps: nextReps,
            lapses: nextLapses,
            learningStep: 0,
            lastReviewAt: now,
            suspended: suspended,
          ),
          interval: interval,
          elapsedDays: elapsedDays,
          scheduledDays: 1.0 / (60.0 * 24.0),
          isLearningStep: true,
        );
      }

      if (grade == FsrsGrade.hard) {
        const interval = Duration(minutes: 6);
        return FsrsReviewResult(
          nextState: card.copyWith(
            state: card.state,
            dueAt: now.add(interval),
            stability: baseS,
            difficulty: nextDifficulty(baseD, grade),
            reps: nextReps,
            lapses: card.lapses,
            learningStep: card.learningStep,
            lastReviewAt: now,
            suspended: card.suspended,
          ),
          interval: interval,
          elapsedDays: elapsedDays,
          scheduledDays: 6.0 / (60.0 * 24.0),
          isLearningStep: true,
        );
      }

      // Good or Easy graduates to review.
      final targetS = grade == FsrsGrade.easy
          ? math.max(baseS, initialStability(FsrsGrade.easy))
          : math.max(baseS, initialStability(FsrsGrade.good));
      final nextD = nextDifficulty(baseD, grade);
      final days = clampAndFuzzDays(
        rawIntervalDays(targetS, retentionTarget),
        random: random,
        applyFuzz: applyFuzz,
      );
      final interval = Duration(days: days);
      return FsrsReviewResult(
        nextState: card.copyWith(
          state: FsrsCardLifecycle.review,
          dueAt: now.add(interval),
          stability: targetS,
          difficulty: nextD,
          reps: nextReps,
          lapses: card.lapses,
          learningStep: 0,
          lastReviewAt: now,
          suspended: false,
        ),
        interval: interval,
        elapsedDays: elapsedDays,
        scheduledDays: days.toDouble(),
        isLearningStep: false,
      );
    }

    // 2. Mature Review card.
    final s = card.stability > 0 ? card.stability : 1.0;
    final d = card.difficulty > 0 ? card.difficulty : 5.0;
    final r = retrievability(elapsedDays, s);
    final nextD = nextDifficulty(d, grade);

    if (grade == FsrsGrade.again) {
      final lapsedS = nextLapseStability(
        stability: s,
        difficulty: d,
        retrievability: r,
      );
      const interval = Duration(minutes: 1);
      return FsrsReviewResult(
        nextState: card.copyWith(
          state: FsrsCardLifecycle.relearning,
          dueAt: now.add(interval),
          stability: lapsedS,
          difficulty: nextD,
          reps: nextReps,
          lapses: card.lapses + 1,
          learningStep: 0,
          lastReviewAt: now,
          suspended: (card.lapses + 1) >= leechThreshold,
        ),
        interval: interval,
        elapsedDays: elapsedDays,
        scheduledDays: 1.0 / (60.0 * 24.0),
        isLearningStep: true,
      );
    }

    final nextS = nextRecallStability(
      stability: s,
      difficulty: d,
      retrievability: r,
      grade: grade,
    );
    final days = clampAndFuzzDays(
      rawIntervalDays(nextS, retentionTarget),
      random: random,
      applyFuzz: applyFuzz,
    );
    final interval = Duration(days: days);
    return FsrsReviewResult(
      nextState: card.copyWith(
        state: FsrsCardLifecycle.review,
        dueAt: now.add(interval),
        stability: nextS,
        difficulty: nextD,
        reps: nextReps,
        lapses: card.lapses,
        learningStep: 0,
        lastReviewAt: now,
        suspended: false,
      ),
      interval: interval,
      elapsedDays: elapsedDays,
      scheduledDays: days.toDouble(),
      isLearningStep: false,
    );
  }

  /// Returns preview labels for all four grades without mutating state.
  static Map<FsrsGrade, String> previewLabels({
    required FsrsCardState card,
    required DateTime now,
    double retentionTarget = 0.90,
  }) {
    return {
      for (final g in FsrsGrade.values)
        g: formatInterval(
          review(
            card: card,
            grade: g,
            now: now,
            retentionTarget: retentionTarget,
            applyFuzz: false,
          ).interval,
        ),
    };
  }

  /// Compact button label for an interval (`1m`, `10m`, `3d`, `4mo`, `1.2y`).
  static String formatInterval(Duration d) {
    if (d.inMinutes < 60) {
      return '${math.max(1, d.inMinutes)}m';
    }
    if (d.inHours < 24) {
      return '${d.inHours}h';
    }
    final days = d.inDays;
    if (days < 30) {
      return '${days}d';
    }
    if (days < 365) {
      final months = (days / 30).round();
      return '${months}mo';
    }
    final years = days / 365.0;
    return years >= 10 ? '${years.round()}y' : '${years.toStringAsFixed(1)}y';
  }
}

// Plain data models. No Flutter imports — these are what the database
// stores and what the UI renders.

enum BlockKind {
  kana('Kana'),
  naturalness('Naturalness'),
  vocab('Vocabulary'),
  grammar('Grammar'),
  input('Input'),
  retell('Retell'),
  speaking('Speaking'),
  review('Review');

  const BlockKind(this.label);
  final String label;
}

class SessionBlock {
  const SessionBlock({
    required this.kind,
    required this.title,
    required this.instruction,
    required this.minutes,
  });

  final BlockKind kind;
  final String title;
  final String instruction;
  final int minutes;
}

class SessionPlan {
  const SessionPlan({
    required this.dayIndex,
    required this.blocks,
  });

  final int dayIndex;
  final List<SessionBlock> blocks;

  int get totalMinutes => blocks.fold(0, (sum, b) => sum + b.minutes);

  /// The block the session should start on — the shortest one that needs a
  /// fresh head, so the first 3 minutes feel winnable.
  SessionBlock get first => blocks.first;
}

/// The six-day rotation plus a lighter seventh day.
///
/// Built from the evidence: 6 × ~25 min beats 1 × 3 h (frequency moderates
/// gains, duration does not), every day ends in speech (production is the
/// only route with a delayed productive advantage), and no day is a
/// "catch-up" day (binge predicts quitting).
abstract final class SessionBuilder {
  const SessionBuilder._();

  static const _rotation = <List<SessionBlock>>[
    // Day 1 — foundation
    [
      SessionBlock(
        kind: BlockKind.kana,
        title: 'Kana gate',
        instruction: 'Read the row out loud before you tap each card. '
            'Sound first, then check.',
        minutes: 8,
      ),
      SessionBlock(
        kind: BlockKind.vocab,
        title: 'Core words',
        instruction: 'Say each word out loud before revealing the meaning.',
        minutes: 8,
      ),
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Say it in Japanese',
        instruction: 'Record the prompt. Speak at normal speed — do not slow '
            'down to be careful.',
        minutes: 9,
      ),
    ],
    // Day 2 — sound natural
    [
      SessionBlock(
        kind: BlockKind.naturalness,
        title: 'Fillers and pauses',
        instruction: 'Answer each prompt using あのー / えっと / そうですね '
            'before the real answer. Hesitation is the point.',
        minutes: 10,
      ),
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Free response',
        instruction: 'No script. Answer the question, then replay and find the '
            'one place you sounded flat.',
        minutes: 10,
      ),
      SessionBlock(
        kind: BlockKind.review,
        title: 'Corrections due',
        instruction: 'Say the corrected version of each past mistake.',
        minutes: 5,
      ),
    ],
    // Day 3 — grammar into speech
    [
      SessionBlock(
        kind: BlockKind.grammar,
        title: 'One pattern',
        instruction: 'Read the explanation once. Then produce three of your '
            'own sentences out loud with it.',
        minutes: 10,
      ),
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Pattern in the wild',
        instruction: 'Answer the prompts using today\'s pattern, not a '
            'different one that happens to be easier.',
        minutes: 9,
      ),
      SessionBlock(
        kind: BlockKind.vocab,
        title: 'Core words',
        instruction: 'Speak before you flip.',
        minutes: 6,
      ),
    ],
    // Day 4 — ears
    [
      SessionBlock(
        kind: BlockKind.input,
        title: 'Listen once, no text',
        instruction: 'Do not read the transcript. Catch the gist. '
            'Rewind twice maximum.',
        minutes: 12,
      ),
      SessionBlock(
        kind: BlockKind.retell,
        title: 'Retell it',
        instruction: 'Summarise what you heard in Japanese for 60 seconds. '
            'Wrong details are fine — keep talking.',
        minutes: 6,
      ),
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Say it in Japanese',
        instruction: 'Record the prompt at normal speed.',
        minutes: 7,
      ),
    ],
    // Day 5 — drill
    [
      SessionBlock(
        kind: BlockKind.naturalness,
        title: 'Contractions',
        instruction: 'Say the textbook form, then the casual form, then the '
            'casual form again without thinking.',
        minutes: 8,
      ),
      SessionBlock(
        kind: BlockKind.vocab,
        title: 'Core words',
        instruction: 'Speak before you flip.',
        minutes: 10,
      ),
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Free response',
        instruction: 'Answer the prompt, then re-record it once. '
            'The second take is the real one.',
        minutes: 7,
      ),
    ],
    // Day 6 — mixed
    [
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Three questions',
        instruction: 'Three unrelated questions. No rehearsal.',
        minutes: 10,
      ),
      SessionBlock(
        kind: BlockKind.review,
        title: 'Corrections due',
        instruction: 'Say the corrected version of each past mistake.',
        minutes: 8,
      ),
      SessionBlock(
        kind: BlockKind.grammar,
        title: 'One pattern',
        instruction: 'Explanations are capped — the session is the sentence.',
        minutes: 7,
      ),
    ],
    // Day 7 — light, still talking
    [
      SessionBlock(
        kind: BlockKind.speaking,
        title: 'Talk to yourself',
        instruction: 'Two minutes, no prompts, anything about your day. '
            'This is the day that keeps the streak alive, not a catch-up day.',
        minutes: 12,
      ),
    ],
  ];

  /// [daysSinceStart] is days since the first session, 0-based.
  /// Returns null on a day with no work left (not currently reachable —
  /// day 7 is deliberately light rather than empty).
  static SessionPlan forDay(int daysSinceStart) {
    final index = daysSinceStart % _rotation.length;
    return SessionPlan(dayIndex: index, blocks: _rotation[index]);
  }
}

/// A mistake that must come back later. Fossilization is measurable
/// (r = 0.87 for the most stable accents), so corrections cannot be
/// trusted to memory.
class ErrorEntry {
  const ErrorEntry({
    required this.id,
    required this.utterance,
    required this.whatYouSaid,
    required this.betterVersion,
    required this.category,
    required this.timesSeen,
    required this.nextReviewAt,
  });

  final int id;
  final String utterance;
  final String whatYouSaid;
  final String betterVersion;
  final ErrorCategory category;
  final int timesSeen;
  final DateTime nextReviewAt;
}

enum ErrorCategory {
  timing('Timing'),
  particle('Particle'),
  contraction('Contraction'),
  register('Register'),
  wordChoice('Word choice'),
  grammar('Grammar');

  const ErrorCategory(this.label);
  final String label;
}

/// One recording kept for comparison. The monthly monologue uses the same
/// prompt every time so six months of drift is audible.
class MonologueRecord {
  const MonologueRecord({
    required this.id,
    required this.recordedAt,
    required this.prompt,
    required this.audioPath,
    required this.durationSeconds,
    required this.moraScore,
  });

  final int id;
  final DateTime recordedAt;
  final String prompt;
  final String audioPath;
  final int durationSeconds;

  /// 0.0–1.0, or null when analysis has not run yet.
  final double? moraScore;
}

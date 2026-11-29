/// Speaking prompts: one English situation, one Japanese target.
///
/// The target is what a Japanese speaker would actually say — casual, contracted,
/// with the particles a real sentence carries. You never have to translate a
/// textbook sentence in your head.
class SpeakingPrompt {
  const SpeakingPrompt({
    required this.id,
    required this.situation,
    required this.target,
    required this.morae,
    required this.note,
  });

  final String id;

  /// English cue — what you are responding to.
  final String situation;

  /// The Japanese you are aiming at.
  final String target;

  /// Expected mora count, used by the timing check.
  final int morae;

  /// One line on what to watch.
  final String note;
}

const speakingPrompts = <SpeakingPrompt>[
  SpeakingPrompt(
    id: 's-1',
    situation: 'A friend asks what you did last night.',
    target: '友だちと ごはん 食べた。',
    morae: 11,
    note: 'Flat ending on 食べた. Do not lift the last mora.',
  ),
  SpeakingPrompt(
    id: 's-2',
    situation: 'Someone asks if you are free tomorrow.',
    target: '明日は ちょっと 無理かも。',
    morae: 12,
    note: 'ちょっと compressed, かも soft. No pause before かも.',
  ),
  SpeakingPrompt(
    id: 's-3',
    situation: 'You did not hear what they said.',
    target: 'え、もう一回 言ってくれる？',
    morae: 13,
    note: 'え short and high. くれる？ rises only at the end.',
  ),
  SpeakingPrompt(
    id: 's-4',
    situation: 'A coworker asks how the work is going.',
    target: 'いま やってる ところです。',
    morae: 12,
    note: 'です drops its vowel — des. Keep the beat, cut the voicing.',
  ),
  SpeakingPrompt(
    id: 's-5',
    situation: 'You are replying to good news.',
    target: 'うわ、マジで？ よかったじゃん。',
    morae: 14,
    note: 'The rise is on マジで, not on the whole sentence.',
  ),
  SpeakingPrompt(
    id: 's-6',
    situation: 'You want to know where they are going.',
    target: 'どこ 行くの？',
    morae: 6,
    note: 'Short. の at the end is a question particle, not a word.',
  ),
  SpeakingPrompt(
    id: 's-7',
    situation: 'You are declining politely but warmly.',
    target: 'ごめん、その日は ちょっと 予定が あって。',
    morae: 18,
    note: 'Trails off — あって without finishing is the polite move.',
  ),
  SpeakingPrompt(
    id: 's-8',
    situation: 'You agree with what they just said.',
    target: 'だよね、ほんと そう 思う。',
    morae: 12,
    note: 'Backchannel first, opinion second. That order is the natural one.',
  ),
  SpeakingPrompt(
    id: 's-9',
    situation: 'You are thinking out loud before answering.',
    target: 'んー、どう しようかな。',
    morae: 9,
    note: 'The んー is held for a beat. Silence here reads as a stall.',
  ),
  SpeakingPrompt(
    id: 's-10',
    situation: 'You are asking for a recommendation.',
    target: 'ここで おすすめの 料理 ある？',
    morae: 15,
    note: 'ある？ flat, not rising. Casual questions often do not rise.',
  ),
];

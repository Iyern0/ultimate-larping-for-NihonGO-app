/// Naturalness content.
///
/// Why this exists: the thing that makes a learner sound robotic is not
/// grammar or pitch — it is disfluency. Missing hesitation markers, missing
/// backchannels, un-contracted textbook forms. So this is production practice
/// with the target always visible: you are not recalling, you are rehearsing
/// something that has to come out without thinking.
library;

enum NaturalnessKind {
  filler('Filler'),
  backchannel('Backchannel'),
  contraction('Contraction'),
  register('Register');

  const NaturalnessKind(this.label);
  final String label;
}

class NaturalnessCard {
  const NaturalnessCard({
    required this.id,
    required this.kind,
    required this.prompt,
    required this.target,
    required this.note,
  });

  final String id;
  final NaturalnessKind kind;

  /// The situation, in English or Japanese.
  final String prompt;

  /// What a natural speaker would produce. Always visible.
  final String target;

  /// One line on why this is the natural version.
  final String note;
}

const List<NaturalnessCard> naturalnessCards = [
  // ------------------------------------------------------------------ filler
  NaturalnessCard(
    id: 'n-f1',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: 週末なにしてた？ Answer — but start with あのー.',
    target: 'あのー、ちょっと寝てた。',
    note: 'あのー buys you about a second without sounding stuck. Silence '
        'reads as "I do not understand"; あのー reads as "I am thinking".',
  ),
  NaturalnessCard(
    id: 'n-f2',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: 何食べたい？ Start with えっと.',
    target: 'えっと、ラーメンかな。',
    note: 'えっと is "let me think", not "um". Ending on かな keeps it soft '
        'instead of a flat declaration.',
  ),
  NaturalnessCard(
    id: 'n-f3',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: 日本語むずかしい？ Start with そうですね.',
    target: 'そうですね、漢字が特に。',
    note: 'そうですね is agreement plus thinking time in one move. Agreeing '
        'first is what makes a Japanese answer sound cooperative.',
  ),
  NaturalnessCard(
    id: 'n-f4',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: どこ行きたい？ Start with んー.',
    target: 'んー、海かな。',
    note: 'A hummed んー is the most casual "hold on". Holding the vowel for '
        'half a beat is the whole trick.',
  ),
  NaturalnessCard(
    id: 'n-f5',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: 今なにしてる？ Start with なんか.',
    target: 'なんか、だらだらしてる。',
    note: 'なんか fills, hedges and softens at the same time. It is one of '
        'the highest-frequency words in real casual speech.',
  ),
  NaturalnessCard(
    id: 'n-f6',
    kind: NaturalnessKind.filler,
    prompt: 'Someone asks: 元気？ Start with まあ.',
    target: 'まあ、ぼちぼち。',
    note: 'ぼちぼち ("so-so, ticking along") is the honest casual answer. '
        '元気です with a friend sounds like a customer service reply.',
  ),

  // ------------------------------------------------------------- backchannel
  NaturalnessCard(
    id: 'n-b1',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: 昨日ずっとゲームしてた。',
    target: 'へえー、そうなんだ。',
    note: 'Backchannels are the difference between a conversation and an '
        'interrogation. Not responding while someone talks reads as cold.',
  ),
  NaturalnessCard(
    id: 'n-b2',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: 明日テストある。',
    target: 'うわ、マジで？',
    note: 'うわ + マジで is how surprise actually sounds. A flat そうですか '
        'here is grammatically fine and socially wrong.',
  ),
  NaturalnessCard(
    id: 'n-b3',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: 彼女できた。',
    target: 'え、すごいじゃん。',
    note: 'じゃん turns a statement into shared excitement. It has no '
        'textbook translation and appears constantly in real talk.',
  ),
  NaturalnessCard(
    id: 'n-b4',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: ちょっと疲れた。',
    target: 'そっか、おつかれ。',
    note: 'そっか is the soft "I see". Sympathy first, advice later — '
        'advice first is the most common learner mistake here.',
  ),
  NaturalnessCard(
    id: 'n-b5',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: あの店うまいよ。',
    target: 'へえ、行ってみたい。',
    note: 'Reacting with interest, then a small want, keeps the turn alive.',
  ),
  NaturalnessCard(
    id: 'n-b6',
    kind: NaturalnessKind.backchannel,
    prompt: 'Friend says: 今日さむいね。',
    target: 'だよね、さむっ。',
    note: 'だよね is agreement that assumes you both already feel it. The cut '
        'さむっ is a real casual form, not a typo.',
  ),

  // ------------------------------------------------------------- contraction
  NaturalnessCard(
    id: 'n-c1',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: 食べてしまった',
    target: '食べちゃった',
    note: 'しまう → ちゃう. Saying the full form in casual talk sounds like '
        'reading aloud from a book.',
  ),
  NaturalnessCard(
    id: 'n-c2',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: しておく',
    target: 'しとく',
    note: 'ておく → とく. One mora instead of two, every single time.',
  ),
  NaturalnessCard(
    id: 'n-c3',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: している',
    target: 'してる',
    note: 'ている → てる. The い disappears in speech, not in writing.',
  ),
  NaturalnessCard(
    id: 'n-c4',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: ではない',
    target: 'じゃない',
    note: 'では → じゃ. In fast speech it can compress further to じゃん, but '
        'only when the meaning allows it.',
  ),
  NaturalnessCard(
    id: 'n-c5',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: 行かなくては',
    target: '行かなきゃ',
    note: 'なくては → なきゃ. Obligation, said quickly.',
  ),
  NaturalnessCard(
    id: 'n-c6',
    kind: NaturalnessKind.contraction,
    prompt: 'Textbook: 何をしているの',
    target: '何してんの',
    note: 'しているの → してんの. This is the single most common casual '
        'question you will hear.',
  ),

  // ---------------------------------------------------------------- register
  NaturalnessCard(
    id: 'n-r1',
    kind: NaturalnessKind.register,
    prompt: 'Ask a friend: are you free tomorrow? Then ask a coworker.',
    target: '明日ひま？ → 明日お時間ありますか。',
    note: 'Same question, two switches: ひま/お時間 and the verb ending. '
        'Politeness here rides on the noun more than the verb.',
  ),
  NaturalnessCard(
    id: 'n-r2',
    kind: NaturalnessKind.register,
    prompt: 'Say you do not know — to a friend, then to a stranger.',
    target: '知らない → わかりません',
    note: '知りません can sound like "that is not my business". わかりません '
        'is the safe polite default.',
  ),
  NaturalnessCard(
    id: 'n-r3',
    kind: NaturalnessKind.register,
    prompt: 'Ask "is this okay?" — to a friend, then to a shop assistant.',
    target: 'これでいい？ → これでよろしいですか。',
    note: 'よろしい is the polite version of いい. One word, and the whole '
        'sentence changes register.',
  ),
];

final Map<String, NaturalnessCard> naturalnessById = {
  for (final card in naturalnessCards) card.id: card,
};

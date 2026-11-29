/// Grammar as something you say, not something you read.
///
/// Each card is one pattern, one plain-English frame, one example, and three
/// prompts. The rule the app enforces: you do not pass the card by reading it,
/// you pass it by producing three of your own sentences out loud. Explicit
/// grammar instruction transfers weakly to free speech on its own; the
/// speaking is what carries it.
library;

class GrammarPattern {
  const GrammarPattern({
    required this.id,
    required this.name,
    required this.frame,
    required this.example,
    required this.exampleGloss,
    required this.prompts,
  });

  final String id;

  /// How the pattern is written, e.g. 〜てる.
  final String name;

  /// One line in plain English. No jargon.
  final String frame;

  final String example;
  final String exampleGloss;

  /// Three questions you have to answer aloud using the pattern.
  final List<String> prompts;
}

const List<GrammarPattern> grammarPatterns = [
  GrammarPattern(
    id: 'g-teru',
    name: '〜てる',
    frame: 'Something is happening right now, or is an ongoing state.',
    example: '今、何してる？',
    exampleGloss: 'What are you doing now?',
    prompts: [
      'Answer what you are doing right now.',
      'Say what a friend is doing these days.',
      'Ask someone what they are doing tonight.',
    ],
  ),
  GrammarPattern(
    id: 'g-ta',
    name: '〜た',
    frame: 'Plain past. Finished, done, over.',
    example: '昨日、何した？',
    exampleGloss: 'What did you do yesterday?',
    prompts: [
      'Say three things you did yesterday.',
      'Ask someone what they ate today.',
      'Say you already finished something.',
    ],
  ),
  GrammarPattern(
    id: 'g-tai',
    name: '〜たい',
    frame: 'You want to do something. Goes on the stem, not the plain form.',
    example: '何食べたい？',
    exampleGloss: 'What do you want to eat?',
    prompts: [
      'Say two things you want to do this weekend.',
      'Ask someone where they want to go.',
      'Say what you do not want to do today.',
    ],
  ),
  GrammarPattern(
    id: 'g-tekudasai',
    name: '〜て',
    frame: 'Asking someone to do something. Casual is just the て form.',
    example: 'ちょっと待って。',
    exampleGloss: 'Wait a second.',
    prompts: [
      'Ask someone to wait.',
      'Ask someone to look at something.',
      'Ask a friend to help you.',
    ],
  ),
  GrammarPattern(
    id: 'g-kara',
    name: '〜から',
    frame: 'Because. The reason comes first, then から, then the result.',
    example: '眠いから、もう寝る。',
    exampleGloss: 'I am sleepy, so I am going to bed.',
    prompts: [
      'Give a reason why you are tired.',
      'Say why you are not going out today.',
      'Explain why you like something.',
    ],
  ),
  GrammarPattern(
    id: 'g-kedo',
    name: '〜けど',
    frame: 'But — and also the softener that makes a refusal not sound blunt.',
    example: '行きたいけど、時間ない。',
    exampleGloss: 'I want to go, but I have no time.',
    prompts: [
      'Turn down an invitation politely with けど.',
      'Say something you want to do but cannot.',
      'Soften an opinion with けど at the end.',
    ],
  ),
  GrammarPattern(
    id: 'g-kamoshirenai',
    name: '〜かもしれない',
    frame: 'Maybe. Lower confidence than たぶん.',
    example: '雨かもしれない。',
    exampleGloss: 'It might rain.',
    prompts: [
      'Guess what the weather will be tomorrow.',
      'Say a friend might be late.',
      'Guess why someone is not answering.',
    ],
  ),
  GrammarPattern(
    id: 'g-tsumori',
    name: '〜つもり',
    frame: 'You intend to. A plan you have decided on.',
    example: '明日、行くつもり。',
    exampleGloss: 'I intend to go tomorrow.',
    prompts: [
      'Say what you intend to do this weekend.',
      'Say you intend to study more.',
      'Ask someone what they intend to do next year.',
    ],
  ),
  GrammarPattern(
    id: 'g-tahougaii',
    name: '〜たほうがいい',
    frame: 'Advice: you had better do this.',
    example: '早く寝たほうがいいよ。',
    exampleGloss: 'You had better go to bed early.',
    prompts: [
      'Give a friend advice about sleeping.',
      'Recommend a place to eat.',
      'Tell someone they should study more.',
    ],
  ),
  GrammarPattern(
    id: 'g-temoi',
    name: '〜てもいい？',
    frame: 'Asking permission. Rising tone makes it a question.',
    example: 'これ使ってもいい？',
    exampleGloss: 'May I use this?',
    prompts: [
      'Ask to use something.',
      'Ask if you can sit here.',
      'Ask if you can leave early.',
    ],
  ),
  GrammarPattern(
    id: 'g-naide',
    name: '〜ないで',
    frame: 'Without doing something.',
    example: '何も言わないで帰った。',
    exampleGloss: 'He went home without saying anything.',
    prompts: [
      'Say you left without eating breakfast.',
      'Say something was done without asking.',
      'Say you went out without your phone.',
    ],
  ),
  GrammarPattern(
    id: 'g-ndesukedo',
    name: '〜んですけど',
    frame: 'The soft opener. It announces that a request is coming, so the '
        'request itself does not land as a demand.',
    example: 'すみません、聞きたいんですけど。',
    exampleGloss: 'Sorry, I wanted to ask something.',
    prompts: [
      'Open a request to a stranger.',
      'Ask a shop assistant for help.',
      'Ask a coworker something awkward.',
    ],
  ),
];

final Map<String, GrammarPattern> grammarById = {
  for (final pattern in grammarPatterns) pattern.id: pattern,
};

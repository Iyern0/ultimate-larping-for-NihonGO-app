/// Speaking prompts: one English situation, one Japanese target annotated
/// with `{漢字|かんじ}` furigana and romaji so learners can speak immediately.
class SpeakingPrompt {
  const SpeakingPrompt({
    required this.id,
    required this.situation,
    required this.target,
    required this.furiganaTarget,
    required this.romaji,
    required this.morae,
    required this.note,
  });

  final String id;
  final String situation;
  final String target;
  final String furiganaTarget;
  final String romaji;
  final int morae;
  final String note;
}

const speakingPrompts = <SpeakingPrompt>[
  SpeakingPrompt(
    id: 's-1',
    situation: 'A friend asks what you did last night.',
    target: '友だちと ごはん 食べた。',
    furiganaTarget: '{友|とも}だちと ごはん {食|た}べた。',
    romaji: 'tomodachi to gohan tabeta.',
    morae: 11,
    note: 'Flat ending on 食べた. Do not lift the last mora.',
  ),
  SpeakingPrompt(
    id: 's-2',
    situation: 'Someone asks if you are free tomorrow.',
    target: '明日は ちょっと 無理かも。',
    furiganaTarget: '{明日|あした}は ちょっと {無理|むり}かも。',
    romaji: 'ashita wa chotto muri kamo.',
    morae: 12,
    note: 'ちょっと compressed, かも soft. No pause before かも.',
  ),
  SpeakingPrompt(
    id: 's-3',
    situation: 'You did not hear what they said.',
    target: 'え、もう一回 言ってくれる？',
    furiganaTarget: 'え、もう{一回|いっかい} {言|い}ってくれる？',
    romaji: 'e, mou ikkai itte kureru?',
    morae: 13,
    note: 'え short and high. くれる？ rises only at the end.',
  ),
  SpeakingPrompt(
    id: 's-4',
    situation: 'A coworker asks how the work is going.',
    target: 'いま やってる ところです。',
    furiganaTarget: 'いま やってる ところです。',
    romaji: 'ima yatteru tokoro desu.',
    morae: 12,
    note: 'です drops its vowel — des. Keep the beat, cut the voicing.',
  ),
  SpeakingPrompt(
    id: 's-5',
    situation: 'You are replying to good news.',
    target: 'うわ、マジで？ よかったじゃん。',
    furiganaTarget: 'うわ、マジで？ よかったじゃん。',
    romaji: 'uwa, maji de? yokatta jan.',
    morae: 14,
    note: 'The rise is on マジで, not on the whole sentence.',
  ),
  SpeakingPrompt(
    id: 's-6',
    situation: 'You want to know where they are going.',
    target: 'どこ 行くの？',
    furiganaTarget: 'どこ {行|い}くの？',
    romaji: 'doko iku no?',
    morae: 6,
    note: 'Short. の at the end is a question particle, not a word.',
  ),
  SpeakingPrompt(
    id: 's-7',
    situation: 'You are declining politely but warmly.',
    target: 'ごめん、その日は ちょっと 予定が あって。',
    furiganaTarget: 'ごめん、その{日|ひ}は ちょっと {予定|よてい}が あって。',
    romaji: 'gomen, sono hi wa chotto yotei ga atte.',
    morae: 18,
    note: 'Trails off — あって without finishing is the polite move.',
  ),
  SpeakingPrompt(
    id: 's-8',
    situation: 'You agree with what they just said.',
    target: 'だよね、ほんと そう 思う。',
    furiganaTarget: 'だよね、ほんと そう {思|おも}う。',
    romaji: 'da yo ne, honto sou omou.',
    morae: 12,
    note: 'Backchannel first, opinion second. That order is the natural one.',
  ),
  SpeakingPrompt(
    id: 's-9',
    situation: 'You are thinking out loud before answering.',
    target: 'んー、どう しようかな。',
    furiganaTarget: 'んー、どう しようかな。',
    romaji: 'nn-, dou shiyou ka na.',
    morae: 9,
    note: 'The んー is held for a beat. Silence here reads as a stall.',
  ),
  SpeakingPrompt(
    id: 's-10',
    situation: 'You are asking for a recommendation.',
    target: 'ここで おすすめの 料理 ある？',
    furiganaTarget: 'ここで おすすめの {料理|りょうり} ある？',
    romaji: 'koko de osusume no ryouri aru?',
    morae: 15,
    note: 'ある？ flat, not rising. Casual questions often do not rise.',
  ),
  SpeakingPrompt(
    id: 's-11',
    situation: 'You realize you forgot your umbrella at home.',
    target: 'あ、傘 忘れてきちゃった。',
    furiganaTarget: 'あ、{傘|かさ} {忘|わす}れてきちゃった。',
    romaji: 'a, kasa wasurete kichatta.',
    morae: 13,
    note: '〜ちゃった shows regret naturally — no textbook しまいました needed.',
  ),
  SpeakingPrompt(
    id: 's-12',
    situation: 'You want to soften a suggestion to grab coffee.',
    target: 'よかったら、お茶でも しない？',
    furiganaTarget: 'よかったら、お{茶|ちゃ}でも しない？',
    romaji: 'yokattara, ocha demo shinai?',
    morae: 13,
    note: 'でも ("or something") makes the invitation low-pressure.',
  ),
  SpeakingPrompt(
    id: 's-13',
    situation: 'Someone thanks you for helping them out.',
    target: 'ううん、全然 大丈夫だよ。',
    furiganaTarget: 'ううん、{全然|ぜんぜん} {大丈夫|だいじょうぶ}だよ。',
    romaji: 'uun, zenzen daijoubu da yo.',
    morae: 13,
    note: 'ううん (casual no) drops quickly; だよ warms the reassurance.',
  ),
  SpeakingPrompt(
    id: 's-14',
    situation: 'You are explaining why you are late.',
    target: '電車が 遅れちゃって、ごめんね。',
    furiganaTarget: '{電車|でんしゃ}が {遅|おく}れちゃって、ごめんね。',
    romaji: 'densha ga okurechatte, gomen ne.',
    morae: 15,
    note: 'Reason first with 〜て, apology at the end.',
  ),
  SpeakingPrompt(
    id: 's-15',
    situation: 'You want to wrap up a conversation gracefully.',
    target: 'じゃあ、そろそろ 行くね。また連絡する！',
    furiganaTarget: 'じゃあ、そろそろ {行|い}くね。また{連絡|れんらく}する！',
    romaji: 'jaa, sorosoro iku ne. mata renraku suru!',
    morae: 18,
    note: 'そろそろ ("about time to") signals leaving without sounding abrupt.',
  ),
];

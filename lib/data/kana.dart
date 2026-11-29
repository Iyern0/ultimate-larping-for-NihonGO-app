/// Kana inventory. Hand-authored because it is small, stable and must not
/// depend on network or asset loading — the first session has to work on a
/// phone with no signal.
class KanaCard {
  const KanaCard({
    required this.id,
    required this.glyph,
    required this.romaji,
    required this.row,
  });

  final String id;
  final String glyph;
  final String romaji;

  /// Teaching order group: vowels first, then k, s, t, n, h, m, y, r, w, n.
  final int row;
}

const hiragana = <KanaCard>[
  KanaCard(id: 'h-a', glyph: 'あ', romaji: 'a', row: 0),
  KanaCard(id: 'h-i', glyph: 'い', romaji: 'i', row: 0),
  KanaCard(id: 'h-u', glyph: 'う', romaji: 'u', row: 0),
  KanaCard(id: 'h-e', glyph: 'え', romaji: 'e', row: 0),
  KanaCard(id: 'h-o', glyph: 'お', romaji: 'o', row: 0),
  KanaCard(id: 'h-ka', glyph: 'か', romaji: 'ka', row: 1),
  KanaCard(id: 'h-ki', glyph: 'き', romaji: 'ki', row: 1),
  KanaCard(id: 'h-ku', glyph: 'く', romaji: 'ku', row: 1),
  KanaCard(id: 'h-ke', glyph: 'け', romaji: 'ke', row: 1),
  KanaCard(id: 'h-ko', glyph: 'こ', romaji: 'ko', row: 1),
  KanaCard(id: 'h-sa', glyph: 'さ', romaji: 'sa', row: 2),
  KanaCard(id: 'h-shi', glyph: 'し', romaji: 'shi', row: 2),
  KanaCard(id: 'h-su', glyph: 'す', romaji: 'su', row: 2),
  KanaCard(id: 'h-se', glyph: 'せ', romaji: 'se', row: 2),
  KanaCard(id: 'h-so', glyph: 'そ', romaji: 'so', row: 2),
  KanaCard(id: 'h-ta', glyph: 'た', romaji: 'ta', row: 3),
  KanaCard(id: 'h-chi', glyph: 'ち', romaji: 'chi', row: 3),
  KanaCard(id: 'h-tsu', glyph: 'つ', romaji: 'tsu', row: 3),
  KanaCard(id: 'h-te', glyph: 'て', romaji: 'te', row: 3),
  KanaCard(id: 'h-to', glyph: 'と', romaji: 'to', row: 3),
  KanaCard(id: 'h-na', glyph: 'な', romaji: 'na', row: 4),
  KanaCard(id: 'h-ni', glyph: 'に', romaji: 'ni', row: 4),
  KanaCard(id: 'h-nu', glyph: 'ぬ', romaji: 'nu', row: 4),
  KanaCard(id: 'h-ne', glyph: 'ね', romaji: 'ne', row: 4),
  KanaCard(id: 'h-no', glyph: 'の', romaji: 'no', row: 4),
  KanaCard(id: 'h-ha', glyph: 'は', romaji: 'ha', row: 5),
  KanaCard(id: 'h-hi', glyph: 'ひ', romaji: 'hi', row: 5),
  KanaCard(id: 'h-fu', glyph: 'ふ', romaji: 'fu', row: 5),
  KanaCard(id: 'h-he', glyph: 'へ', romaji: 'he', row: 5),
  KanaCard(id: 'h-ho', glyph: 'ほ', romaji: 'ho', row: 5),
  KanaCard(id: 'h-ma', glyph: 'ま', romaji: 'ma', row: 6),
  KanaCard(id: 'h-mi', glyph: 'み', romaji: 'mi', row: 6),
  KanaCard(id: 'h-mu', glyph: 'む', romaji: 'mu', row: 6),
  KanaCard(id: 'h-me', glyph: 'め', romaji: 'me', row: 6),
  KanaCard(id: 'h-mo', glyph: 'も', romaji: 'mo', row: 6),
  KanaCard(id: 'h-ya', glyph: 'や', romaji: 'ya', row: 7),
  KanaCard(id: 'h-yu', glyph: 'ゆ', romaji: 'yu', row: 7),
  KanaCard(id: 'h-yo', glyph: 'よ', romaji: 'yo', row: 7),
  KanaCard(id: 'h-ra', glyph: 'ら', romaji: 'ra', row: 8),
  KanaCard(id: 'h-ri', glyph: 'り', romaji: 'ri', row: 8),
  KanaCard(id: 'h-ru', glyph: 'る', romaji: 'ru', row: 8),
  KanaCard(id: 'h-re', glyph: 'れ', romaji: 're', row: 8),
  KanaCard(id: 'h-ro', glyph: 'ろ', romaji: 'ro', row: 8),
  KanaCard(id: 'h-wa', glyph: 'わ', romaji: 'wa', row: 9),
  KanaCard(id: 'h-wo', glyph: 'を', romaji: 'wo', row: 9),
  KanaCard(id: 'h-n', glyph: 'ん', romaji: 'n', row: 10),
];

const katakana = <KanaCard>[
  KanaCard(id: 'k-a', glyph: 'ア', romaji: 'a', row: 0),
  KanaCard(id: 'k-i', glyph: 'イ', romaji: 'i', row: 0),
  KanaCard(id: 'k-u', glyph: 'ウ', romaji: 'u', row: 0),
  KanaCard(id: 'k-e', glyph: 'エ', romaji: 'e', row: 0),
  KanaCard(id: 'k-o', glyph: 'オ', romaji: 'o', row: 0),
  KanaCard(id: 'k-ka', glyph: 'カ', romaji: 'ka', row: 1),
  KanaCard(id: 'k-ki', glyph: 'キ', romaji: 'ki', row: 1),
  KanaCard(id: 'k-ku', glyph: 'ク', romaji: 'ku', row: 1),
  KanaCard(id: 'k-ke', glyph: 'ケ', romaji: 'ke', row: 1),
  KanaCard(id: 'k-ko', glyph: 'コ', romaji: 'ko', row: 1),
  KanaCard(id: 'k-sa', glyph: 'サ', romaji: 'sa', row: 2),
  KanaCard(id: 'k-shi', glyph: 'シ', romaji: 'shi', row: 2),
  KanaCard(id: 'k-su', glyph: 'ス', romaji: 'su', row: 2),
  KanaCard(id: 'k-se', glyph: 'セ', romaji: 'se', row: 2),
  KanaCard(id: 'k-so', glyph: 'ソ', romaji: 'so', row: 2),
  KanaCard(id: 'k-ta', glyph: 'タ', romaji: 'ta', row: 3),
  KanaCard(id: 'k-chi', glyph: 'チ', romaji: 'chi', row: 3),
  KanaCard(id: 'k-tsu', glyph: 'ツ', romaji: 'tsu', row: 3),
  KanaCard(id: 'k-te', glyph: 'テ', romaji: 'te', row: 3),
  KanaCard(id: 'k-to', glyph: 'ト', romaji: 'to', row: 3),
  KanaCard(id: 'k-na', glyph: 'ナ', romaji: 'na', row: 4),
  KanaCard(id: 'k-ni', glyph: 'ニ', romaji: 'ni', row: 4),
  KanaCard(id: 'k-nu', glyph: 'ヌ', romaji: 'nu', row: 4),
  KanaCard(id: 'k-ne', glyph: 'ネ', romaji: 'ne', row: 4),
  KanaCard(id: 'k-no', glyph: 'ノ', romaji: 'no', row: 4),
  KanaCard(id: 'k-ha', glyph: 'ハ', romaji: 'ha', row: 5),
  KanaCard(id: 'k-hi', glyph: 'ヒ', romaji: 'hi', row: 5),
  KanaCard(id: 'k-fu', glyph: 'フ', romaji: 'fu', row: 5),
  KanaCard(id: 'k-he', glyph: 'ヘ', romaji: 'he', row: 5),
  KanaCard(id: 'k-ho', glyph: 'ホ', romaji: 'ho', row: 5),
  KanaCard(id: 'k-ma', glyph: 'マ', romaji: 'ma', row: 6),
  KanaCard(id: 'k-mi', glyph: 'ミ', romaji: 'mi', row: 6),
  KanaCard(id: 'k-mu', glyph: 'ム', romaji: 'mu', row: 6),
  KanaCard(id: 'k-me', glyph: 'メ', romaji: 'me', row: 6),
  KanaCard(id: 'k-mo', glyph: 'モ', romaji: 'mo', row: 6),
  KanaCard(id: 'k-ya', glyph: 'ヤ', romaji: 'ya', row: 7),
  KanaCard(id: 'k-yu', glyph: 'ユ', romaji: 'yu', row: 7),
  KanaCard(id: 'k-yo', glyph: 'ヨ', romaji: 'yo', row: 7),
  KanaCard(id: 'k-ra', glyph: 'ラ', romaji: 'ra', row: 8),
  KanaCard(id: 'k-ri', glyph: 'リ', romaji: 'ri', row: 8),
  KanaCard(id: 'k-ru', glyph: 'ル', romaji: 'ru', row: 8),
  KanaCard(id: 'k-re', glyph: 'レ', romaji: 're', row: 8),
  KanaCard(id: 'k-ro', glyph: 'ロ', romaji: 'ro', row: 8),
  KanaCard(id: 'k-wa', glyph: 'ワ', romaji: 'wa', row: 9),
  KanaCard(id: 'k-wo', glyph: 'ヲ', romaji: 'wo', row: 9),
  KanaCard(id: 'k-n', glyph: 'ン', romaji: 'n', row: 10),
];

const kanaByScript = <String, List<KanaCard>>{
  'hiragana': hiragana,
  'katakana': katakana,
};

KanaCard? kanaById(String id) {
  for (final list in kanaByScript.values) {
    for (final card in list) {
      if (card.id == id) return card;
    }
  }
  return null;
}

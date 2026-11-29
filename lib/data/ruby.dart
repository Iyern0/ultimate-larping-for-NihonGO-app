/// Reading annotations for the vocab example sentences.
///
/// Notation: `{base|reading}` wraps **only the kanji run**, so okurigana stays
/// outside the braces and renders at full size — `{食|た}べた` reads た over 食,
/// then べた at normal size.
///
/// A card with no entry here renders its example as plain text. That is the
/// intended fallback, not an oversight: a missing reading degrades to the old
/// look instead of showing a wrong one. Examples with no kanji are therefore
/// absent on purpose.
const Map<String, String> exampleRuby = {
  'v-taberu': 'ごはん{食|た}べた？',
  'v-nomu': 'なんか{飲|の}む？',
  'v-iku': 'どこ{行|い}くの？',
  'v-kuru': 'こっち{来|き}て。',
  'v-miru': 'これ{見|み}て。',
  'v-kiku': 'ちょっと{聞|き}いてもいい？',
  'v-hanasu': '{日本語|にほんご}{話|はな}せる？',
  'v-kau': 'それどこで{買|か}ったの？',
  'v-matsu': 'ちょっと{待|ま}って。',
  'v-chotto': 'ちょっと{待|ま}って。',
  'v-suru': '{何|なに}してるの？',
  'v-aru': '{時間|じかん}ある？',
  'v-iru': '{今|いま}どこにいるの？',
  'v-wakaru': '{全然|ぜんぜん}わかんない。',
  'v-shiru': '{知|し}ってる？',
  'v-omou': 'いいと{思|おも}う。',
  'v-iu': 'なんて{言|い}った？',
  'v-neru': 'もう{寝|ね}る。',
  'v-okiru': '{何時|なんじ}に{起|お}きた？',
  'v-hataraku': '{今日|きょう}{働|はたら}く？',
  'v-asobu': '{今度|こんど}{遊|あそ}ぼう。',
  'v-suki': 'これ{好|す}き。',
  'v-kirai': 'それ{嫌|きら}い。',
  'v-yabai': 'やばい、{忘|わす}れた。',
  'v-omoshiroi': '{面白|おもしろ}いね。',
  'v-muzukashii': '{日本語|にほんご}むずかしい。',
  'v-daijoubu': '{大丈夫|だいじょうぶ}？',
  'v-muri': 'それは{無理|むり}。',
  'v-hontou': '{本当|ほんとう}？',
  'v-zenzen': '{全然|ぜんぜん}{大丈夫|だいじょうぶ}。',
  'v-mou': 'もう{食|た}べた。',
  'v-ima': '{今|いま}どこ？',
  'v-atode': '{後|あと}でね。',
  'v-kyou': '{今日|きょう}ひま？',
  'v-ashita': '{明日|あした}ね。',
  'v-tomodachi': '{友達|ともだち}なの？',
  'v-shigoto': '{仕事|しごと}{終|お}わった？',
  'v-gakkou': '{学校|がっこう}{行|い}く？',
  'v-ie': '{家|いえ}にいる。',
  'v-okane': 'お{金|かね}ない。',
  'v-jikan': '{時間|じかん}ない。',
  'v-zenbu': '{全部|ぜんぶ}{食|た}べた。',
  'v-ikko': '{一個|いっこ}ちょうだい。',
  'v-nani': '{何|なに}これ？',
  'v-dare': '{誰|だれ}？',
  'v-doko': 'どこ{行|い}く？',
};

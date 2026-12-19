/// Pure-Dart Japanese conjugation & deinflection engine for spoken drills
/// and Yomitan-style tap-any-word dictionary lookups.
library;

enum VerbClass {
  godan('Godan u-verb'),
  ichidan('Ichidan ru-verb'),
  suru('Suru verb'),
  kuru('Kuru verb'),
  iAdjective('i-adjective'),
  naAdjective('na-adjective');

  const VerbClass(this.label);
  final String label;

  bool get isVerb =>
      this == godan || this == ichidan || this == suru || this == kuru;
}

enum ConjugationTarget {
  casualNegative(
    cue: 'Negative (casual)',
    shortTag: '〜ない',
    explain: 'Casual present/future negative ("don\'t / won\'t").',
    group: ConjugationGroup.pastNegative,
  ),
  casualPast(
    cue: 'Past (casual)',
    shortTag: '〜た',
    explain: 'Plain past ("did") — same sound rule as the 〜て form.',
    group: ConjugationGroup.pastNegative,
  ),
  casualPastNegative(
    cue: 'Past negative (casual)',
    shortTag: '〜なかった',
    explain: 'Plain past negative ("didn\'t").',
    group: ConjugationGroup.pastNegative,
  ),
  teForm(
    cue: 'Link / Request (〜て)',
    shortTag: '〜て',
    explain: 'Connects actions and opens casual requests.',
    group: ConjugationGroup.pastNegative,
  ),
  progressiveCasual(
    cue: 'Right now (casual 〜てる)',
    shortTag: '〜てる',
    explain: 'Spoken contraction of 〜ている ("am doing / state").',
    group: ConjugationGroup.casualContractions,
  ),
  accidentalCasual(
    cue: 'Finish / Slip (casual 〜ちゃう)',
    shortTag: '〜ちゃう',
    explain: 'Spoken contraction of 〜てしまう ("end up doing / finish").',
    group: ConjugationGroup.casualContractions,
  ),
  accidentalPastCasual(
    cue: 'Already / Oops (casual 〜ちゃった)',
    shortTag: '〜ちゃった',
    explain: 'Past spoken contraction of 〜てしまった ("already did / oops").',
    group: ConjugationGroup.casualContractions,
  ),
  inAdvanceCasual(
    cue: 'Prep ahead (casual 〜とく)',
    shortTag: '〜とく',
    explain: 'Spoken contraction of 〜ておく ("do in advance").',
    group: ConjugationGroup.casualContractions,
  ),
  wantTo(
    cue: 'Want to (〜たい)',
    shortTag: '〜たい',
    explain: 'Attaches to the ます stem ("want to ...").',
    group: ConjugationGroup.politeCasual,
  ),
  mustCasual(
    cue: 'Have to (casual 〜なきゃ)',
    shortTag: '〜なきゃ',
    explain: 'Casual spoken must ("gotta ...") from 〜なければ.',
    group: ConjugationGroup.casualContractions,
  ),
  potential(
    cue: 'Can do (〜られる / 〜える)',
    shortTag: 'Can',
    explain: 'Potential form ("can / able to").',
    group: ConjugationGroup.politeCasual,
  ),
  conditionalTara(
    cue: 'If / When (〜たら)',
    shortTag: '〜たら',
    explain: 'Most versatile spoken conditional ("if / when").',
    group: ConjugationGroup.politeCasual,
  ),
  politeMasu(
    cue: 'Polite (〜ます / 〜です)',
    shortTag: '〜ます',
    explain: 'Standard polite form used with colleagues and strangers.',
    group: ConjugationGroup.politeCasual,
  );

  const ConjugationTarget({
    required this.cue,
    required this.shortTag,
    required this.explain,
    required this.group,
  });

  final String cue;
  final String shortTag;
  final String explain;
  final ConjugationGroup group;
}

enum ConjugationGroup {
  all('All Spoken'),
  casualContractions('Casual Contractions'),
  pastNegative('Past & Negative'),
  politeCasual('Polite ↔ Casual');

  const ConjugationGroup(this.label);
  final String label;
}

class ConjugationResult {
  const ConjugationResult({
    required this.kanji,
    required this.reading,
    required this.romaji,
    required this.ruleHint,
  });

  final String kanji;
  final String reading;
  final String romaji;
  final String ruleHint;
}

class ConjugationEntry {
  const ConjugationEntry({
    required this.kanji,
    required this.reading,
    required this.furigana,
    required this.romaji,
    required this.meaning,
    required this.wordClass,
  });

  final String kanji;
  final String reading;
  final String furigana;
  final String romaji;
  final String meaning;
  final VerbClass wordClass;
}

typedef DeinflectCandidate = ({String baseForm, String reason});

class ConjugationEngine {
  static const _godanRows = <String, ({String a, String i, String e, String te, String ta, String roA, String roI, String roE, String roTe, String roTa, bool voiced})>{
    'う': (a: 'わ', i: 'い', e: 'え', te: 'って', ta: 'った', roA: 'wa', roI: 'i', roE: 'e', roTe: 'tte', roTa: 'tta', voiced: false),
    'つ': (a: 'た', i: 'ち', e: 'て', te: 'って', ta: 'った', roA: 'ta', roI: 'chi', roE: 'te', roTe: 'tte', roTa: 'tta', voiced: false),
    'る': (a: 'ら', i: 'り', e: 'れ', te: 'って', ta: 'った', roA: 'ra', roI: 'ri', roE: 're', roTe: 'tte', roTa: 'tta', voiced: false),
    'む': (a: 'ま', i: 'み', e: 'め', te: 'んで', ta: 'んだ', roA: 'ma', roI: 'mi', roE: 'me', roTe: 'nde', roTa: 'nda', voiced: true),
    'ぶ': (a: 'ば', i: 'び', e: 'べ', te: 'んで', ta: 'んだ', roA: 'ba', roI: 'bi', roE: 'be', roTe: 'nde', roTa: 'nda', voiced: true),
    'ぬ': (a: 'な', i: 'に', e: 'ね', te: 'んで', ta: 'んだ', roA: 'na', roI: 'ni', roE: 'ne', roTe: 'nde', roTa: 'nda', voiced: true),
    'く': (a: 'か', i: 'き', e: 'け', te: 'いて', ta: 'いた', roA: 'ka', roI: 'ki', roE: 'ke', roTe: 'ite', roTa: 'ita', voiced: false),
    'ぐ': (a: 'が', i: 'ぎ', e: 'げ', te: 'いで', ta: 'いだ', roA: 'ga', roI: 'gi', roE: 'ge', roTe: 'ide', roTa: 'ida', voiced: true),
    'す': (a: 'さ', i: 'し', e: 'せ', te: 'して', ta: 'した', roA: 'sa', roI: 'shi', roE: 'se', roTe: 'shite', roTa: 'shita', voiced: false),
  };

  static const _roEndings = {
    'う': 'u',
    'つ': 'tsu',
    'る': 'ru',
    'む': 'mu',
    'ぶ': 'bu',
    'ぬ': 'nu',
    'く': 'ku',
    'ぐ': 'gu',
    'す': 'su',
  };

  static bool supportsTarget(VerbClass wordClass, ConjugationTarget target) {
    if (wordClass.isVerb) return true;
    return switch (target) {
      ConjugationTarget.casualNegative ||
      ConjugationTarget.casualPast ||
      ConjugationTarget.casualPastNegative ||
      ConjugationTarget.teForm ||
      ConjugationTarget.conditionalTara ||
      ConjugationTarget.politeMasu =>
        true,
      _ => false,
    };
  }

  /// Conjugates [entry] into [target] with natural casual contractions.
  static ConjugationResult conjugate(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    switch (entry.wordClass) {
      case VerbClass.godan:
        return _conjugateGodan(entry, target);
      case VerbClass.ichidan:
        return _conjugateIchidan(entry, target);
      case VerbClass.suru:
        return _conjugateSuru(entry, target);
      case VerbClass.kuru:
        return _conjugateKuru(entry, target);
      case VerbClass.iAdjective:
        return _conjugateIAdj(entry, target);
      case VerbClass.naAdjective:
        return _conjugateNaAdj(entry, target);
    }
  }

  static String _stripLast(String s, int n) =>
      s.length <= n ? '' : s.substring(0, s.length - n);

  static String _romajiStem(String romaji, String kanaEnding) {
    final tail = _roEndings[kanaEnding];
    if (tail != null && romaji.endsWith(tail)) {
      return romaji.substring(0, romaji.length - tail.length);
    }
    return romaji;
  }

  static String _replaceSuffix(String full, String oldSuffix, String newSuffix) {
    if (oldSuffix.isNotEmpty && full.endsWith(oldSuffix)) {
      return '${full.substring(0, full.length - oldSuffix.length)}$newSuffix';
    }
    return '$full$newSuffix';
  }

  static ConjugationResult _conjugateGodan(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final last = entry.reading.substring(entry.reading.length - 1);
    final row = _godanRows[last];
    if (row == null) {
      return ConjugationResult(
        kanji: entry.kanji,
        reading: entry.reading,
        romaji: entry.romaji,
        ruleHint: entry.wordClass.label,
      );
    }

    final kStem = _stripLast(entry.kanji, 1);
    final rStem = _stripLast(entry.reading, 1);
    final roStem = _romajiStem(entry.romaji, last);
    final isIku = entry.reading == 'いく' || entry.kanji == '行く';

    final teKana = isIku ? 'って' : row.te;
    final taKana = isIku ? 'った' : row.ta;
    final teRo = isIku ? 'tte' : row.roTe;
    final taRo = isIku ? 'tta' : row.roTa;
    final onbinBase = _stripLast(teKana, 1);
    final onbinRo = _stripLast(teRo, 2);

    switch (target) {
      case ConjugationTarget.casualNegative:
        return ConjugationResult(
          kanji: '$kStem${row.a}ない',
          reading: '$rStem${row.a}ない',
          romaji: '$roStem${row.roA}nai',
          ruleHint: 'Godan $last → ${row.a} + ない',
        );
      case ConjugationTarget.casualPast:
        return ConjugationResult(
          kanji: '$kStem$taKana',
          reading: '$rStem$taKana',
          romaji: '$roStem$taRo',
          ruleHint: isIku ? '行く exception → 行った' : 'Godan $last → $taKana',
        );
      case ConjugationTarget.casualPastNegative:
        return ConjugationResult(
          kanji: '$kStem${row.a}なかった',
          reading: '$rStem${row.a}なかった',
          romaji: '$roStem${row.roA}nakatta',
          ruleHint: 'Godan $last → ${row.a} + なかった',
        );
      case ConjugationTarget.teForm:
        return ConjugationResult(
          kanji: '$kStem$teKana',
          reading: '$rStem$teKana',
          romaji: '$roStem$teRo',
          ruleHint: isIku ? '行く exception → 行って' : 'Godan $last → $teKana',
        );
      case ConjugationTarget.progressiveCasual:
        final endKana = row.voiced ? 'でる' : 'てる';
        final endRo = row.voiced ? 'deru' : 'teru';
        return ConjugationResult(
          kanji: '$kStem$onbinBase$endKana',
          reading: '$rStem$onbinBase$endKana',
          romaji: '$roStem$onbinRo$endRo',
          ruleHint: '$teKanaいる contracts to $teKanaる',
        );
      case ConjugationTarget.accidentalCasual:
        final endKana = row.voiced ? 'じゃう' : 'ちゃう';
        final endRo = row.voiced ? 'jau' : 'chau';
        return ConjugationResult(
          kanji: '$kStem$onbinBase$endKana',
          reading: '$rStem$onbinBase$endKana',
          romaji: '$roStem$onbinRo$endRo',
          ruleHint: '$teKanaしまう contracts to $onbinBase$endKana',
        );
      case ConjugationTarget.accidentalPastCasual:
        final endKana = row.voiced ? 'じゃった' : 'ちゃった';
        final endRo = row.voiced ? 'jatta' : 'chatta';
        return ConjugationResult(
          kanji: '$kStem$onbinBase$endKana',
          reading: '$rStem$onbinBase$endKana',
          romaji: '$roStem$onbinRo$endRo',
          ruleHint: '$teKanaしまった contracts to $onbinBase$endKana',
        );
      case ConjugationTarget.inAdvanceCasual:
        final endKana = row.voiced ? 'どく' : 'とく';
        final endRo = row.voiced ? 'doku' : 'toku';
        return ConjugationResult(
          kanji: '$kStem$onbinBase$endKana',
          reading: '$rStem$onbinBase$endKana',
          romaji: '$roStem$onbinRo$endRo',
          ruleHint: '$teKanaおく contracts to $onbinBase$endKana',
        );
      case ConjugationTarget.wantTo:
        return ConjugationResult(
          kanji: '$kStem${row.i}たい',
          reading: '$rStem${row.i}たい',
          romaji: '$roStem${row.roI}tai',
          ruleHint: 'ます stem ($rStem${row.i}) + たい',
        );
      case ConjugationTarget.mustCasual:
        return ConjugationResult(
          kanji: '$kStem${row.a}なきゃ',
          reading: '$rStem${row.a}なきゃ',
          romaji: '$roStem${row.roA}nakya',
          ruleHint: '${row.a}なければ contracts to ${row.a}なきゃ',
        );
      case ConjugationTarget.potential:
        return ConjugationResult(
          kanji: '$kStem${row.e}る',
          reading: '$rStem${row.e}る',
          romaji: '$roStem${row.roE}ru',
          ruleHint: 'Godan $last → ${row.e}る',
        );
      case ConjugationTarget.conditionalTara:
        return ConjugationResult(
          kanji: '$kStem$taKanaら',
          reading: '$rStem$taKanaら',
          romaji: '$roStem${taRo}ra',
          ruleHint: 'Past ($rStem$taKana) + ら',
        );
      case ConjugationTarget.politeMasu:
        return ConjugationResult(
          kanji: '$kStem${row.i}ます',
          reading: '$rStem${row.i}ます',
          romaji: '$roStem${row.roI}masu',
          ruleHint: 'Godan $last → ${row.i} + ます',
        );
    }
  }

  static ConjugationResult _conjugateIchidan(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final kStem = _stripLast(entry.kanji, 1);
    final rStem = _stripLast(entry.reading, 1);
    final roStem = _romajiStem(entry.romaji, 'る');

    return switch (target) {
      ConjugationTarget.casualNegative => ConjugationResult(
          kanji: '$kStemない',
          reading: '$rStemない',
          romaji: '${roStem}nai',
          ruleHint: 'Drop る + ない',
        ),
      ConjugationTarget.casualPast => ConjugationResult(
          kanji: '$kStemた',
          reading: '$rStemた',
          romaji: '${roStem}ta',
          ruleHint: 'Drop る + た',
        ),
      ConjugationTarget.casualPastNegative => ConjugationResult(
          kanji: '$kStemなかった',
          reading: '$rStemなかった',
          romaji: '${roStem}nakatta',
          ruleHint: 'Drop る + なかった',
        ),
      ConjugationTarget.teForm => ConjugationResult(
          kanji: '$kStemて',
          reading: '$rStemて',
          romaji: '${roStem}te',
          ruleHint: 'Drop る + て',
        ),
      ConjugationTarget.progressiveCasual => ConjugationResult(
          kanji: '$kStemてる',
          reading: '$rStemてる',
          romaji: '${roStem}teru',
          ruleHint: '〜ている contracts to 〜てる',
        ),
      ConjugationTarget.accidentalCasual => ConjugationResult(
          kanji: '$kStemちゃう',
          reading: '$rStemちゃう',
          romaji: '${roStem}chau',
          ruleHint: '〜てしまう contracts to 〜ちゃう',
        ),
      ConjugationTarget.accidentalPastCasual => ConjugationResult(
          kanji: '$kStemちゃった',
          reading: '$rStemちゃった',
          romaji: '${roStem}chatta',
          ruleHint: '〜てしまった contracts to 〜ちゃった',
        ),
      ConjugationTarget.inAdvanceCasual => ConjugationResult(
          kanji: '$kStemとく',
          reading: '$rStemとく',
          romaji: '${roStem}toku',
          ruleHint: '〜ておく contracts to 〜とく',
        ),
      ConjugationTarget.wantTo => ConjugationResult(
          kanji: '$kStemたい',
          reading: '$rStemたい',
          romaji: '${roStem}tai',
          ruleHint: 'Drop る + たい',
        ),
      ConjugationTarget.mustCasual => ConjugationResult(
          kanji: '$kStemなきゃ',
          reading: '$rStemなきゃ',
          romaji: '${roStem}nakya',
          ruleHint: '〜なければ contracts to 〜なきゃ',
        ),
      ConjugationTarget.potential => ConjugationResult(
          kanji: '$kStemられる',
          reading: '$rStemられる',
          romaji: '${roStem}rareru',
          ruleHint: 'Drop る + られる',
        ),
      ConjugationTarget.conditionalTara => ConjugationResult(
          kanji: '$kStemたら',
          reading: '$rStemたら',
          romaji: '${roStem}tara',
          ruleHint: 'Drop る + たら',
        ),
      ConjugationTarget.politeMasu => ConjugationResult(
          kanji: '$kStemます',
          reading: '$rStemます',
          romaji: '${roStem}masu',
          ruleHint: 'Drop る + ます',
        ),
    };
  }

  static ConjugationResult _conjugateSuru(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final kPrefix = _stripLast(entry.kanji, 2);
    final rPrefix = _stripLast(entry.reading, 2);
    final roPrefix = entry.romaji.endsWith('suru')
        ? entry.romaji.substring(0, entry.romaji.length - 4)
        : '';

    return switch (target) {
      ConjugationTarget.casualNegative => ConjugationResult(
          kanji: '$kPrefixしない',
          reading: '$rPrefixしない',
          romaji: '${roPrefix}shinai',
          ruleHint: 'する → しない',
        ),
      ConjugationTarget.casualPast => ConjugationResult(
          kanji: '$kPrefixした',
          reading: '$rPrefixした',
          romaji: '${roPrefix}shita',
          ruleHint: 'する → した',
        ),
      ConjugationTarget.casualPastNegative => ConjugationResult(
          kanji: '$kPrefixしなかった',
          reading: '$rPrefixしなかった',
          romaji: '${roPrefix}shinakatta',
          ruleHint: 'する → しなかった',
        ),
      ConjugationTarget.teForm => ConjugationResult(
          kanji: '$kPrefixして',
          reading: '$rPrefixして',
          romaji: '${roPrefix}shite',
          ruleHint: 'する → して',
        ),
      ConjugationTarget.progressiveCasual => ConjugationResult(
          kanji: '$kPrefixしてる',
          reading: '$rPrefixしてる',
          romaji: '${roPrefix}shiteru',
          ruleHint: 'している → してる',
        ),
      ConjugationTarget.accidentalCasual => ConjugationResult(
          kanji: '$kPrefixしちゃう',
          reading: '$rPrefixしちゃう',
          romaji: '${roPrefix}shichau',
          ruleHint: 'してしまう → しちゃう',
        ),
      ConjugationTarget.accidentalPastCasual => ConjugationResult(
          kanji: '$kPrefixしちゃった',
          reading: '$rPrefixしちゃった',
          romaji: '${roPrefix}shichatta',
          ruleHint: 'してしまった → しちゃった',
        ),
      ConjugationTarget.inAdvanceCasual => ConjugationResult(
          kanji: '$kPrefixしとく',
          reading: '$rPrefixしとく',
          romaji: '${roPrefix}shitoku',
          ruleHint: 'しておく → しとく',
        ),
      ConjugationTarget.wantTo => ConjugationResult(
          kanji: '$kPrefixしたい',
          reading: '$rPrefixしたい',
          romaji: '${roPrefix}shitai',
          ruleHint: 'する → したい',
        ),
      ConjugationTarget.mustCasual => ConjugationResult(
          kanji: '$kPrefixしなきゃ',
          reading: '$rPrefixしなきゃ',
          romaji: '${roPrefix}shinakya',
          ruleHint: 'しなければ → しなきゃ',
        ),
      ConjugationTarget.potential => ConjugationResult(
          kanji: '$kPrefixできる',
          reading: '$rPrefixできる',
          romaji: '${roPrefix}dekiru',
          ruleHint: 'する → できる',
        ),
      ConjugationTarget.conditionalTara => ConjugationResult(
          kanji: '$kPrefixしたら',
          reading: '$rPrefixしたら',
          romaji: '${roPrefix}shitara',
          ruleHint: 'する → したら',
        ),
      ConjugationTarget.politeMasu => ConjugationResult(
          kanji: '$kPrefixします',
          reading: '$rPrefixします',
          romaji: '${roPrefix}shimasu',
          ruleHint: 'する → します',
        ),
    };
  }

  static ConjugationResult _conjugateKuru(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final kStem = _stripLast(entry.kanji, 1); // '来' or ''
    final rStem = _stripLast(entry.reading, 2);
    final hasKanji = kStem.isNotEmpty && entry.kanji.startsWith('来');

    ConjugationResult make(String kSuffix, String rSuffix, String ro, String hint) =>
        ConjugationResult(
          kanji: hasKanji ? '$kStem$kSuffix' : '$rStem$rSuffix',
          reading: '$rStem$rSuffix',
          romaji: ro,
          ruleHint: hint,
        );

    return switch (target) {
      ConjugationTarget.casualNegative => make('ない', 'こない', 'konai', '来る → こない'),
      ConjugationTarget.casualPast => make('た', 'きた', 'kita', '来る → きた'),
      ConjugationTarget.casualPastNegative =>
        make('なかった', 'こなかった', 'konakatta', '来る → こなかった'),
      ConjugationTarget.teForm => make('て', 'きて', 'kite', '来る → きて'),
      ConjugationTarget.progressiveCasual =>
        make('てる', 'きてる', 'kiteru', '来ている → きてる'),
      ConjugationTarget.accidentalCasual =>
        make('ちゃう', 'きちゃう', 'kichau', '来てしまう → きちゃう'),
      ConjugationTarget.accidentalPastCasual =>
        make('ちゃった', 'きちゃった', 'kichatta', '来てしまった → きちゃった'),
      ConjugationTarget.inAdvanceCasual =>
        make('とく', 'きとく', 'kitoku', '来ておく → きとく'),
      ConjugationTarget.wantTo => make('たい', 'きたい', 'kitai', '来る → きたい'),
      ConjugationTarget.mustCasual => make('なきゃ', 'こなきゃ', 'konakya', '来なければ → こなきゃ'),
      ConjugationTarget.potential =>
        make('られる', 'こられる', 'korareru', '来る → こられる'),
      ConjugationTarget.conditionalTara => make('たら', 'きたら', 'kitara', '来る → きたら'),
      ConjugationTarget.politeMasu => make('ます', 'きます', 'kimasu', '来る → きます'),
    };
  }

  static ConjugationResult _conjugateIAdj(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final isIi = entry.reading == 'いい' || entry.kanji == '良い';
    final kStem = isIi
        ? (entry.kanji == '良い' ? '良' : 'よ')
        : _stripLast(entry.kanji, 1);
    final rStem = isIi ? 'よ' : _stripLast(entry.reading, 1);
    final roStem = isIi
        ? 'yo'
        : (entry.romaji.endsWith('i')
            ? entry.romaji.substring(0, entry.romaji.length - 1)
            : entry.romaji);

    return switch (target) {
      ConjugationTarget.casualNegative => ConjugationResult(
          kanji: '$kStemくない',
          reading: '$rStemくない',
          romaji: '${roStem}kunai',
          ruleHint: isIi ? 'いい exception → よくない' : 'Drop い + くない',
        ),
      ConjugationTarget.casualPast => ConjugationResult(
          kanji: '$kStemかった',
          reading: '$rStemかった',
          romaji: '${roStem}katta',
          ruleHint: isIi ? 'いい exception → よかった' : 'Drop い + かった',
        ),
      ConjugationTarget.casualPastNegative => ConjugationResult(
          kanji: '$kStemくなかった',
          reading: '$rStemくなかった',
          romaji: '${roStem}kunakatta',
          ruleHint: isIi ? 'いい exception → よくなかった' : 'Drop い + くなかった',
        ),
      ConjugationTarget.teForm => ConjugationResult(
          kanji: '$kStemくて',
          reading: '$rStemくて',
          romaji: '${roStem}kute',
          ruleHint: isIi ? 'いい exception → よくて' : 'Drop い + くて',
        ),
      ConjugationTarget.conditionalTara => ConjugationResult(
          kanji: '$kStemかったら',
          reading: '$rStemかったら',
          romaji: '${roStem}kattara',
          ruleHint: isIi ? 'いい exception → よかったら' : 'Drop い + かったら',
        ),
      ConjugationTarget.politeMasu => ConjugationResult(
          kanji: '${entry.kanji}です',
          reading: '${entry.reading}です',
          romaji: '${entry.romaji} desu',
          ruleHint: 'い-adj + です',
        ),
      _ => ConjugationResult(
          kanji: entry.kanji,
          reading: entry.reading,
          romaji: entry.romaji,
          ruleHint: entry.wordClass.label,
        ),
    };
  }

  static ConjugationResult _conjugateNaAdj(
    ConjugationEntry entry,
    ConjugationTarget target,
  ) {
    final kBase = _replaceSuffix(entry.kanji, 'な', '');
    final rBase = _replaceSuffix(entry.reading, 'な', '');
    final roBase = _replaceSuffix(entry.romaji, ' na', '').trim();

    return switch (target) {
      ConjugationTarget.casualNegative => ConjugationResult(
          kanji: '$kBaseじゃない',
          reading: '$rBaseじゃない',
          romaji: '$roBase ja nai',
          ruleHint: 'な-adj + じゃない',
        ),
      ConjugationTarget.casualPast => ConjugationResult(
          kanji: '$kBaseだった',
          reading: '$rBaseだった',
          romaji: '$roBase datta',
          ruleHint: 'な-adj + だった',
        ),
      ConjugationTarget.casualPastNegative => ConjugationResult(
          kanji: '$kBaseじゃなかった',
          reading: '$rBaseじゃなかった',
          romaji: '$roBase ja nakatta',
          ruleHint: 'な-adj + じゃなかった',
        ),
      ConjugationTarget.teForm => ConjugationResult(
          kanji: '$kBaseで',
          reading: '$rBaseで',
          romaji: '$roBase de',
          ruleHint: 'な-adj + で',
        ),
      ConjugationTarget.conditionalTara => ConjugationResult(
          kanji: '$kBaseだったら',
          reading: '$rBaseだったら',
          romaji: '$roBase dattara',
          ruleHint: 'な-adj + だったら',
        ),
      ConjugationTarget.politeMasu => ConjugationResult(
          kanji: '$kBaseです',
          reading: '$rBaseです',
          romaji: '$roBase desu',
          ruleHint: 'な-adj + です',
        ),
      _ => ConjugationResult(
          kanji: entry.kanji,
          reading: entry.reading,
          romaji: entry.romaji,
          ruleHint: entry.wordClass.label,
        ),
    };
  }

  static const _aToGodan = {
    'わ': 'う',
    'た': 'つ',
    'ら': 'る',
    'ま': 'む',
    'ば': 'ぶ',
    'な': 'ぬ',
    'か': 'く',
    'が': 'ぐ',
    'さ': 'す',
  };

  static const _iToGodan = {
    'い': 'う',
    'ち': 'つ',
    'り': 'る',
    'み': 'む',
    'び': 'ぶ',
    'に': 'ぬ',
    'き': 'く',
    'ぎ': 'ぐ',
    'し': 'す',
  };

  static const _eToGodan = {
    'え': 'う',
    'て': 'つ',
    'れ': 'る',
    'め': 'む',
    'べ': 'ぶ',
    'ね': 'ぬ',
    'け': 'く',
    'げ': 'ぐ',
    'せ': 'す',
  };

  /// Generates candidate dictionary forms + inflection notes for [surface].
  static List<DeinflectCandidate> deinflect(String surface) {
    final clean = surface.trim();
    if (clean.length < 2) return const [];

    final out = <DeinflectCandidate>[];
    final seen = <String>{};

    void add(String base, String reason) {
      if (base.isEmpty || base == clean) return;
      if (seen.add(base)) out.add((baseForm: base, reason: reason));
    }

    // 1. Casual contractions & te/ta forms
    const onbinRules = <({String ending, String reason, List<String> restore})>[
      (ending: 'ちゃった', reason: 'casual 〜てしまった', restore: ['る']),
      (ending: 'っちゃった', reason: 'casual 〜てしまった', restore: ['う', 'つ', 'る']),
      (ending: 'いちゃった', reason: 'casual 〜てしまった', restore: ['く']),
      (ending: 'しちゃった', reason: 'casual 〜てしまった', restore: ['す', 'する']),
      (ending: 'んじゃった', reason: 'casual 〜てしまった', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いじゃった', reason: 'casual 〜てしまった', restore: ['ぐ']),
      (ending: 'ちゃう', reason: 'casual 〜てしまう', restore: ['る']),
      (ending: 'っちゃう', reason: 'casual 〜てしまう', restore: ['う', 'つ', 'る']),
      (ending: 'いちゃう', reason: 'casual 〜てしまう', restore: ['く']),
      (ending: 'しちゃう', reason: 'casual 〜てしまう', restore: ['す', 'する']),
      (ending: 'んじゃう', reason: 'casual 〜てしまう', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いじゃう', reason: 'casual 〜てしまう', restore: ['ぐ']),
      (ending: 'てる', reason: 'casual 〜ている', restore: ['る']),
      (ending: 'ってる', reason: 'casual 〜ている', restore: ['う', 'つ', 'る']),
      (ending: 'いてる', reason: 'casual 〜ている', restore: ['く']),
      (ending: 'してる', reason: 'casual 〜ている', restore: ['す', 'する']),
      (ending: 'んでる', reason: 'casual 〜ている', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いでる', reason: 'casual 〜ている', restore: ['ぐ']),
      (ending: 'てた', reason: 'casual 〜ていた', restore: ['る']),
      (ending: 'ってた', reason: 'casual 〜ていた', restore: ['う', 'つ', 'る']),
      (ending: 'いてた', reason: 'casual 〜ていた', restore: ['く']),
      (ending: 'してた', reason: 'casual 〜ていた', restore: ['す', 'する']),
      (ending: 'んでた', reason: 'casual 〜ていた', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'とく', reason: 'casual 〜ておく', restore: ['る']),
      (ending: 'っとく', reason: 'casual 〜ておく', restore: ['う', 'つ', 'る']),
      (ending: 'いとく', reason: 'casual 〜ておく', restore: ['く']),
      (ending: 'しとく', reason: 'casual 〜ておく', restore: ['す', 'する']),
      (ending: 'んどく', reason: 'casual 〜ておく', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いたら', reason: 'conditional 〜たら', restore: ['く']),
      (ending: 'いだら', reason: 'conditional 〜たら', restore: ['ぐ']),
      (ending: 'ったら', reason: 'conditional 〜たら', restore: ['う', 'つ', 'る']),
      (ending: 'んだら', reason: 'conditional 〜たら', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'したら', reason: 'conditional 〜たら', restore: ['す', 'する']),
      (ending: 'たら', reason: 'conditional 〜たら', restore: ['る']),
      (ending: 'って', reason: 'te-form', restore: ['う', 'つ', 'る']),
      (ending: 'んで', reason: 'te-form', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いて', reason: 'te-form', restore: ['く']),
      (ending: 'いで', reason: 'te-form', restore: ['ぐ']),
      (ending: 'して', reason: 'te-form', restore: ['す', 'する']),
      (ending: 'った', reason: 'past 〜た', restore: ['う', 'つ', 'る']),
      (ending: 'んだ', reason: 'past 〜だ', restore: ['む', 'ぶ', 'ぬ']),
      (ending: 'いた', reason: 'past 〜た', restore: ['く']),
      (ending: 'いだ', reason: 'past 〜だ', restore: ['ぐ']),
      (ending: 'した', reason: 'past 〜た', restore: ['す', 'する']),
    ];

    for (final rule in onbinRules) {
      if (clean.endsWith(rule.ending) && clean.length > rule.ending.length) {
        final stem = clean.substring(0, clean.length - rule.ending.length);
        // Special 行く (いっ* / 行っ*) recovery
        if (rule.ending.startsWith('っ') && (stem == '行' || stem == 'い')) {
          add('$stemく', rule.reason);
        }
        // Special 来る (きちゃった / きてる / きた / きとく)
        if ((rule.ending == 'ちゃった' ||
                rule.ending == 'ちゃう' ||
                rule.ending == 'てる' ||
                rule.ending == 'てた' ||
                rule.ending == 'とく' ||
                rule.ending == 'たら') &&
            (stem == '来' || stem == 'き')) {
          add(stem == '来' ? '来る' : 'くる', rule.reason);
        }
        for (final suf in rule.restore) {
          add('$stem$suf', rule.reason);
        }
      }
    }

    // 2. Simple Ichidan て/た/て
    if (clean.endsWith('て') && clean.length > 1) {
      add('${_stripLast(clean, 1)}る', 'te-form');
    }
    if (clean.endsWith('た') && clean.length > 1) {
      add('${_stripLast(clean, 1)}る', 'past 〜た');
    }

    // 3. Negative / must casual (〜なかった, 〜ない, 〜なきゃ)
    for (final pair in const [
      ('くなかった', 'past negative adj'),
      ('くない', 'negative adj'),
      ('かったら', 'past conditional adj'),
      ('かった', 'past adj'),
      ('くて', 'te-form adj'),
      ('なかった', 'past negative'),
      ('なきゃ', 'casual must 〜なきゃ'),
      ('ない', 'negative 〜ない'),
    ]) {
      final suf = pair.$1;
      if (clean.endsWith(suf) && clean.length > suf.length) {
        final stem = clean.substring(0, clean.length - suf.length);
        if (suf.startsWith('く') || suf.startsWith('かっ')) {
          if (stem == '良' || stem == 'よ') {
            add('良い', pair.$2);
            add('いい', pair.$2);
          } else {
            add('$stemい', pair.$2);
          }
          continue;
        }
        // Suru / Kuru / Ichidan / Godan a-row
        if (stem == 'し') {
          add('する', pair.$2);
        } else if (stem.endsWith('し') && stem.length > 1) {
          add('${_stripLast(stem, 1)}する', pair.$2);
        }
        if (stem == '来' || stem == 'こ') {
          add(stem == '来' ? '来る' : 'くる', pair.$2);
        }
        add('$stemる', pair.$2);
        final last = stem.substring(stem.length - 1);
        final godanEnd = _aToGodan[last];
        if (godanEnd != null) {
          add('${_stripLast(stem, 1)}$godanEnd', pair.$2);
        }
      }
    }

    // 4. Polite & want-to stems (〜ます, 〜ました, 〜ません, 〜たい)
    for (final pair in const [
      ('ませんでした', 'polite past negative'),
      ('ました', 'polite past'),
      ('ません', 'polite negative'),
      ('ます', 'polite 〜ます'),
      ('たかった', 'wanted to'),
      ('たくない', 'don\'t want to'),
      ('たい', 'want to 〜たい'),
    ]) {
      final suf = pair.$1;
      if (clean.endsWith(suf) && clean.length > suf.length) {
        final stem = clean.substring(0, clean.length - suf.length);
        if (stem == 'し') {
          add('する', pair.$2);
        } else if (stem.endsWith('し') && stem.length > 1) {
          add('${_stripLast(stem, 1)}する', pair.$2);
        }
        if (stem == '来' || stem == 'き') {
          add(stem == '来' ? '来る' : 'くる', pair.$2);
        }
        add('$stemる', pair.$2);
        final last = stem.substring(stem.length - 1);
        final godanEnd = _iToGodan[last];
        if (godanEnd != null) {
          add('${_stripLast(stem, 1)}$godanEnd', pair.$2);
        }
      }
    }

    // 5. Potential (〜られる / e-row 〜る)
    if (clean.endsWith('られる') && clean.length > 3) {
      final stem = clean.substring(0, clean.length - 3);
      add('$stemる', 'potential / passive');
      if (stem == '来' || stem == 'こ') {
        add(stem == '来' ? '来る' : 'くる', 'potential');
      }
    } else if (clean.endsWith('る') && clean.length > 2) {
      final stem = _stripLast(clean, 1);
      final last = stem.substring(stem.length - 1);
      final godanEnd = _eToGodan[last];
      if (godanEnd != null) {
        add('${_stripLast(stem, 1)}$godanEnd', 'potential');
      }
    }

    return out;
  }
}

/// High-frequency everyday spoken pool (40 entries) for the 60s Reflex Sprint.
const List<ConjugationEntry> conjugationSprintPool = [
  ConjugationEntry(kanji: '行く', reading: 'いく', furigana: '{行|い}く', romaji: 'iku', meaning: 'to go', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '来る', reading: 'くる', furigana: '{来|く}る', romaji: 'kuru', meaning: 'to come', wordClass: VerbClass.kuru),
  ConjugationEntry(kanji: '帰る', reading: 'かえる', furigana: '{帰|かえ}る', romaji: 'kaeru', meaning: 'to go home', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '食べる', reading: 'たべる', furigana: '{食|た}べる', romaji: 'taberu', meaning: 'to eat', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '飲む', reading: 'のむ', furigana: '{飲|の}む', romaji: 'nomu', meaning: 'to drink', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '買う', reading: 'かう', furigana: '{買|か}う', romaji: 'kau', meaning: 'to buy', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '見る', reading: 'みる', furigana: '{見|み}る', romaji: 'miru', meaning: 'to watch / see', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '聞く', reading: 'きく', furigana: '{聞|き}く', romaji: 'kiku', meaning: 'to listen / ask', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '話す', reading: 'はなす', furigana: '{話|はな}す', romaji: 'hanasu', meaning: 'to speak / chat', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '言う', reading: 'いう', furigana: '{言|い}う', romaji: 'iu', meaning: 'to say', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '読む', reading: 'よむ', furigana: '{読|よ}む', romaji: 'yomu', meaning: 'to read', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '書く', reading: 'かく', furigana: '{書|か}く', romaji: 'kaku', meaning: 'to write', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '待つ', reading: 'まつ', furigana: '{待|ま}つ', romaji: 'matsu', meaning: 'to wait', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '会う', reading: 'あう', furigana: '{会|あ}う', romaji: 'au', meaning: 'to meet', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '作る', reading: 'つくる', furigana: '{作|つく}る', romaji: 'tsukuru', meaning: 'to make', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '使う', reading: 'つかう', furigana: '{使|つか}う', romaji: 'tsukau', meaning: 'to use', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '忘れる', reading: 'わすれる', furigana: '{忘|わす}れる', romaji: 'wasureru', meaning: 'to forget', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '覚える', reading: 'おぼえる', furigana: '{覚|おぼ}える', romaji: 'oboeru', meaning: 'to memorize / remember', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '寝る', reading: 'ねる', furigana: '{寝|ね}る', romaji: 'neru', meaning: 'to sleep', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '起きる', reading: 'おきる', furigana: '{起|お}きる', romaji: 'okiru', meaning: 'to wake up', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '出る', reading: 'でる', furigana: '{出|で}る', romaji: 'deru', meaning: 'to leave / go out', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '入る', reading: 'はいる', furigana: '{入|はい}る', romaji: 'hairu', meaning: 'to enter', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '急ぐ', reading: 'いそぐ', furigana: '{急|いそ}ぐ', romaji: 'isogu', meaning: 'to hurry', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '遊ぶ', reading: 'あそぶ', furigana: '{遊|あそ}ぶ', romaji: 'asobu', meaning: 'to hang out / play', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '休む', reading: 'やすむ', furigana: '{休|やす}む', romaji: 'yasumu', meaning: 'to rest / take a day off', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '終わる', reading: 'おわる', furigana: '{終|お}わる', romaji: 'owaru', meaning: 'to finish', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: '始める', reading: 'はじめる', furigana: '{始|はじ}める', romaji: 'hajimeru', meaning: 'to start', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '教える', reading: 'おしえる', furigana: '{教|おし}える', romaji: 'oshieru', meaning: 'to teach / tell', wordClass: VerbClass.ichidan),
  ConjugationEntry(kanji: '分かる', reading: 'わかる', furigana: '{分|わ}かる', romaji: 'wakaru', meaning: 'to understand', wordClass: VerbClass.godan),
  ConjugationEntry(kanji: 'する', reading: 'する', furigana: 'する', romaji: 'suru', meaning: 'to do', wordClass: VerbClass.suru),
  ConjugationEntry(kanji: '勉強する', reading: 'べんきょうする', furigana: '{勉強|べんきょう}する', romaji: 'benkyou suru', meaning: 'to study', wordClass: VerbClass.suru),
  ConjugationEntry(kanji: '練習する', reading: 'れんしゅうする', furigana: '{練習|れんしゅう}する', romaji: 'renshuu suru', meaning: 'to practice', wordClass: VerbClass.suru),
  ConjugationEntry(kanji: '準備する', reading: 'じゅんびする', furigana: '{準備|じゅんび}する', romaji: 'junbi suru', meaning: 'to prepare', wordClass: VerbClass.suru),
  ConjugationEntry(kanji: '高い', reading: 'たかい', furigana: '{高|たか}い', romaji: 'takai', meaning: 'expensive / tall', wordClass: VerbClass.iAdjective),
  ConjugationEntry(kanji: '安い', reading: 'やすい', furigana: '{安|やす}い', romaji: 'yasui', meaning: 'cheap', wordClass: VerbClass.iAdjective),
  ConjugationEntry(kanji: 'いい', reading: 'いい', furigana: 'いい', romaji: 'ii', meaning: 'good', wordClass: VerbClass.iAdjective),
  ConjugationEntry(kanji: '忙しい', reading: 'いそがしい', furigana: '{忙|いそが}しい', romaji: 'isogashii', meaning: 'busy', wordClass: VerbClass.iAdjective),
  ConjugationEntry(kanji: '楽しい', reading: 'たのしい', furigana: '{楽|たの}しい', romaji: 'tanoshii', meaning: 'fun / enjoyable', wordClass: VerbClass.iAdjective),
  ConjugationEntry(kanji: '静か', reading: 'しずか', furigana: '{静|しず}か', romaji: 'shizuka', meaning: 'quiet', wordClass: VerbClass.naAdjective),
  ConjugationEntry(kanji: '大丈夫', reading: 'だいじょうぶ', furigana: '{大丈夫|だいじょうぶ}', romaji: 'daijoubu', meaning: 'all good / okay', wordClass: VerbClass.naAdjective),
];

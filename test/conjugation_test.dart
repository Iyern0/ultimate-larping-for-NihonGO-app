import 'package:flutter_test/flutter_test.dart';

import 'package:koe/services/conjugation.dart';

void main() {
  ConjugationEntry byKanji(String kanji) =>
      conjugationSprintPool.firstWhere((e) => e.kanji == kanji);

  test('Godan, Ichidan, Irregular, and Adjective conjugations produce accurate spoken forms', () {
    final iku = byKanji('行く');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.casualNegative).kanji, '行かない');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.casualPast).kanji, '行った');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.teForm).kanji, '行って');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.accidentalPastCasual).kanji, '行っちゃった');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.inAdvanceCasual).kanji, '行っとく');
    expect(ConjugationEngine.conjugate(iku, ConjugationTarget.mustCasual).kanji, '行かなきゃ');

    final nomu = byKanji('飲む');
    expect(ConjugationEngine.conjugate(nomu, ConjugationTarget.casualNegative).kanji, '飲まない');
    expect(ConjugationEngine.conjugate(nomu, ConjugationTarget.casualPast).kanji, '飲んだ');
    expect(ConjugationEngine.conjugate(nomu, ConjugationTarget.accidentalCasual).kanji, '飲んじゃう');
    expect(ConjugationEngine.conjugate(nomu, ConjugationTarget.inAdvanceCasual).kanji, '飲んどく');

    final kau = byKanji('買う');
    expect(ConjugationEngine.conjugate(kau, ConjugationTarget.casualNegative).kanji, '買わない');
    expect(ConjugationEngine.conjugate(kau, ConjugationTarget.inAdvanceCasual).kanji, '買っとく');

    final taberu = byKanji('食べる');
    expect(ConjugationEngine.conjugate(taberu, ConjugationTarget.progressiveCasual).kanji, '食べてる');
    expect(ConjugationEngine.conjugate(taberu, ConjugationTarget.accidentalPastCasual).kanji, '食べちゃった');
    expect(ConjugationEngine.conjugate(taberu, ConjugationTarget.potential).kanji, '食べられる');

    final kuru = byKanji('来る');
    expect(ConjugationEngine.conjugate(kuru, ConjugationTarget.casualNegative).reading, 'こない');
    expect(ConjugationEngine.conjugate(kuru, ConjugationTarget.casualPast).reading, 'きた');
    expect(ConjugationEngine.conjugate(kuru, ConjugationTarget.accidentalCasual).reading, 'きちゃう');

    final suru = byKanji('勉強する');
    expect(ConjugationEngine.conjugate(suru, ConjugationTarget.casualPast).kanji, '勉強した');
    expect(ConjugationEngine.conjugate(suru, ConjugationTarget.potential).kanji, '勉強できる');

    final ii = byKanji('いい');
    expect(ConjugationEngine.conjugate(ii, ConjugationTarget.casualPast).kanji, 'よかった');
    expect(ConjugationEngine.conjugate(ii, ConjugationTarget.casualNegative).kanji, 'よくない');

    final takai = byKanji('高い');
    expect(ConjugationEngine.conjugate(takai, ConjugationTarget.casualPast).kanji, '高かった');
    expect(ConjugationEngine.conjugate(takai, ConjugationTarget.casualPastNegative).kanji, '高くなかった');

    final shizuka = byKanji('静か');
    expect(ConjugationEngine.conjugate(shizuka, ConjugationTarget.casualPast).kanji, '静かだった');
    expect(ConjugationEngine.conjugate(shizuka, ConjugationTarget.casualNegative).kanji, '静かじゃない');
  });

  test('deinflect recovers dictionary stems for casual contractions and past/negative forms', () {
    expect(
      ConjugationEngine.deinflect('食べちゃった').any((c) => c.baseForm == '食べる'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('飲んじゃう').any((c) => c.baseForm == '飲む'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('買っとく').any((c) => c.baseForm == '買う'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('行かなきゃ').any((c) => c.baseForm == '行く'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('行かなかった').any((c) => c.baseForm == '行く'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('食べてる').any((c) => c.baseForm == '食べる'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('高かった').any((c) => c.baseForm == '高い'),
      isTrue,
    );
    expect(
      ConjugationEngine.deinflect('来ない').any((c) => c.baseForm == '来る'),
      isTrue,
    );
  });
}

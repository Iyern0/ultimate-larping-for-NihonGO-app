# Revamping the Grammar section — evidence and recommendation

Date: 2026-12-10 · Status: **proposal, not approved** · Scope: the `Grammar` tab of Koe (0.8.0)

Three parallel research passes fed this: (1) casual spoken Japanese linguistics, (2) second-language
speaking pedagogy, (3) a market scan of grammar products. Every load-bearing claim carries a URL at
the end; where the evidence is weak it says so.

## 1. Why the current section cannot work for the goal

Goal stated by the owner: *talk casually, not recite textbook Japanese*.

What the code does today:

| Fact | Where |
|---|---|
| 50 patterns ordered by **JLPT band** (Foundation N5 / Conversational N4–N3 / Native N2–N1) | `lib/data/grammar_patterns.dart:81` |
| Every pattern is *one pass*: Rule → 2 tile assemblies → 1 particle blank → "I said it — mark complete" | `lib/screens/grammar_builder.dart:26,118-153` |
| Completion is permanent: one `completed_at` row, never rescheduled | `lib/data/database.dart:242-247, 1040-1054` |
| English cue is the primary prompt ("As for today, I am free.") | `lib/data/grammar_patterns.dart:92` |
| 22 of 101 tile sentences are です/ます sentences | measured with `grep -c です` |
| No Japanese audio anywhere in the app; no TTS dependency | `pubspec.yaml` |
| Grammar never appears in the `Today` plan or the FSRS scheduler | `lib/data/scheduler.dart` has no grammar reference |

Five consequences, each with evidence behind it:

1. **One pass teaches declarative knowledge, and it decays.** Explicit instruction produces large
   gains on *constrained* tests (fill-blank, sentence-join) but only mixed evidence on free
   production — the exact measure that matters here ([Norris & Ortega](https://onlinelibrary.wiley.com/doi/abs/10.1111/0023-8333.00136),
   [Ellis 2006](https://faculty.weber.edu/tmathews/sli/readings/ellis%202006.pdf),
   [Shintani 2015](https://academic.oup.com/applij/article-abstract/36/3/306/2422461)).
2. **Nothing is scheduled, so nothing is retrieved.** Production-from-memory beats recognition and
   repetition (d≈0.62–0.85, 54.9% of the gain held at 2 months) — but only if it repeats
   ([Kang, Gollan & Pashler](https://doi.org/10.3758/s13423-013-0450-z),
   [Rose et al.](https://doi.org/10.1111/lang.12602)).
3. **Tiles and blanks train recognition, not saying.** Skill acquisition is specific: comprehension
   training raised speed but did **not** reduce production errors
   ([DeKeyser & Suzuki 2025](https://yuichisuzuki.net/wp-content/uploads/2025/07/PreprintDeKeyser-R.-M.-Suzuki-Y.-2025.-Skill-acquisition-theory.-In-B.-VanPatten-G.-D.-Keating-S.-Wulff-Eds.-Theories-in-second-language-acquisition-An-introduction-4th-ed.-pp.-157-182-.pdf)).
4. **It is silent.** Casual Japanese is largely *sound reduction*: ている→てる, てしまう→ちゃう,
   なければ→なきゃ, ら→ん ([Japanese with Anime](https://www.japanesewithanime.com/2019/07/contractions.html)).
   52% of utterances in ~400 minutes of TV/radio speech contained a contraction, including formal
   settings ([Luo](https://www.taiwanjapanese.url.tw/GAKUHO/27.files/No27-B10.pdf)). You cannot
   learn these by reading them.
5. **The formality story is wrong-way-round.** だ vs です is not "casual vs polite" — だ is
   self-directed and expressive, です is socially directed distance
   ([Tofugu](https://www.tofugu.com/japanese/da-vs-desu-in-real-life/)). And JLPT order is a *testing
   syllabus*: instructed and naturalistic learners follow the same developmental order, >96%
   identical in a 3-year Japanese study, and it "differed greatly from the order of instruction"
   ([Huter 1997](https://phin.upb.de/phin2/p2t2.htm), [Pienemann](https://doi.org/10.1017/s0272263100005015)).
   Gating on N5→N1 fights the learner's stage for no conversational payoff.

## 2. What the evidence supports instead

| Mechanism | What it buys | Strength | What it means for Koe |
|---|---|---|---|
| Pushed output + interaction | Negotiating meaning and repairing breakdowns: 71–86% of interactors advanced a stage vs 14–16% of controls; meta d≈1.07 | ●●● | Every item must end in *saying something*, with an information gap — not a quiz |
| Formulaic sequences / chunks | ~55% of spoken-text slots are prefabricated; chunks exist to bypass analysis | ●●● (statistic) | Teach `〜んだけど`, `〜てくれる？`, `〜ちゃった` as unbreakable units |
| Retrieval on **production** | .40 vs .27 and .34 vs .19 vs repetition; d=0.62–0.85 | ●●● | Prompt = cue → say it aloud → reveal; schedule *prompts*, not cards |
| Repetition with variation (interleaved) | Beats blocked practice on delayed tests | ●●● | Same pattern, new subject/place/tense each rep; never the same sentence twice |
| Immediate, brief corrective feedback via **prompts** not recasts | Prompts d=0.74 between-group | ●●● | One correction, as a question ("casual form?"), never a paragraph |
| Shadowing / prosody | Improves comprehensibility and pitch-accent; durable spontaneous gains weak | ●●○ / ●○○ | Worth 3 min/day as an input rail, not as the grammar mechanism |
| Explanations | Help when aimed at the *next* stage, after failure | ●●● (caveat) | ≤2 sentences, only after a missed attempt, tied to that error |
| JLPT gating | Nothing for conversation | — | Cut it |

Corpus reality check on ordering: sentence-final particles by frequency in CEJC (60 speakers) are
ね 6426 > よ 5063 > か 2558 > よね 2343 > の 1930 > な 1266 > じゃん 1030 > かな 918 > さ 898 >
っけ 446 > わ 222 ([Suzuki et al.](https://conference.wdc-jp.com/jass/48/contents/common/doc/7-2.pdf)).
Back-channels run 227 per 3 minutes vs 73 in American English
([Maynard via Japanese Rituals](https://japaneserituals.com/aizuchi/)). None of the 50 patterns
teaches any of this.

## 3. The gap no product owns

Every major grammar product trains recognition of written standard Japanese, one pattern at a time:
Bunpro (typed cloze SRS), Renshuu (MCQ, devs say grammar can't be typed-graded), NativShark
(dialogue, but one fixed path), Satori (reading), Migaku (mining), Jalup (i+1 sentences),
Japanese Ammo (the only mainstream source that *names* casual forms as a topic, but no practice
loop). See sources §6.

What none scores:

- **register switching** — same content, told to a friend vs a boss, both correct;
- **contraction production** — full form in, spoken form out;
- **turn-taking** — replying inside a turn, with aizuchi and ~1s latency.

Small new products have spotted it (Kuzushi, Japan Cat, Okaeri, Tomo) — so it is a known gap, not
an empty field.

## 4. Recommendation: five changes

### 4.1 Change the unit from *pattern* to *turn*

A turn is one line of conversation, with the model reply in the register the learner chose:

```dart
Turn {
  id, unit, function,              // function: react | ask | explain | soften | compress | connect
  promptAudio, promptJp, promptEn, // the line you hear / read
  replies: [{register: friend|colleague|stranger, jp, audio, note}],
  contrast: {jp, why},             // the wrong-ish alternative, and why it is off
  notes: [≤2 sentences],           // shown only after a miss
}
```

### 4.2 Make it audio-first and spoken

Every prompt and every model reply is audio. Play the prompt, say your reply aloud *before*
revealing; reveal; compare. No English cue as the primary prompt — English becomes a toggle.

### 4.3 Register toggle on every turn

Friend / colleague / stranger. The learner picks, then must produce the matching form. Grading is
on *appropriateness* (did you pick だ or です correctly), which is the skill that makes speech stop
sounding robotic.

### 4.4 Schedule it with the FSRS that already exists

Introduce grammar turns as cards in the existing `card_state` / `revlog` model (no new scheduler):
misses come back in 4h/12h/24h ("ghost" rescheduling, borrowed from Bunpro), passes at 3d/7d/21d.
Grammar finally shows up in `Today`.

### 4.5 Explain only after failure

Delete the up-front rule screen as the default path. Keep it behind a "why?" on the miss, ≤2
sentences, attached to the exact error. Rule-first chapters are the single thing the evidence
least supports for speaking.

## 5. Content: 6 units × 20 turns (120 turns)

| Unit | Function | Example turns |
|---|---|---|
| 1 React | keep the floor, back-channel | うん / そうなんだ / マジで？ / へえ、いいね |
| 2 Ask | get info casually | 明日って暇？ / 何だっけ？ / これ、どこで買ったの？ |
| 3 Explain | んだ / んだけど / から / けど | ちょっと疲れてるんだ / 明日行くんだけど、一緒にどう？ |
| 4 Soften | favors, permission, hedges | 貸してくれる？ / 見てもいい？ / 行こうかな |
| 5 Compress | contractions | 食べてる？ / 忘れちゃった / 買っといて / 行かなきゃ |
| 6 Connect | discourse markers, repair | っていうか / なんかさ / そういうことじゃなくて |

Each unit ends with a 4-turn dialogue at natural speed: shadow → re-speak with one detail changed
→ same again 15% faster (4/3/2 technique, fluency gains persist ~4 weeks and transfer to new topics
([de Jong & Perfetti](https://sites.pitt.edu/~perfetti/PDF/de%20Jong%20Language%20Learning.pdf))).

The 50 existing patterns are **kept as a read-only reference library** — nothing is thrown away.

## 6. Audio: three routes

| Route | How | Cost | Risk |
|---|---|---|---|
| A. On-device TTS (`flutter_tts`) | `setLanguage('ja-JP')`, system engine | 0 assets | Japanese voice may be absent; auto-download broke in newer Google TTS; Samsung One UI 7 made its engine private ([#596](https://github.com/dlutton/flutter_tts/issues/596)); quality varies per phone |
| B. Bundled MP3s, generated once | cloud TTS at build time, ~300 clips ≈ 2–3 MB | one-time generation + repo bytes | needs a generation step and a script; best quality/consistency |
| C. Reuse deck media | only for imported Anki cards | 0 | does not cover the 120 authored turns |

Recommendation: **B for the 120 core turns**, with **A as the offline fallback** for any free text
(and a visible "install the Japanese voice" prompt when missing).

## 7. Effort

| Piece | Estimate |
|---|---|
| Content authoring (120 turns, audio, register variants, contrast notes) | the bulk — ~15–20 h of writing/review |
| Data model + schema v7 (turn cards reusing `card_state`) | ~0.5 day |
| Grammar v2 screen (audio-first loop, register toggle, reveal) | ~1 day |
| Scheduling integration + Today surfacing | ~0.5 day |
| Audio generation script + asset wiring | ~0.5 day |
| Dialogue caps + 4/3/2 flow | ~0.5 day |

## 8. Options for the owner

| Option | What ships | Effort | Verdict |
|---|---|---|---|
| **2. Retrofit** | keep the 50 patterns; add audio, register variants, FSRS scheduling, kill rule-first | ~2 days | Cheapest; still sentence-level, keeps the JLPT skeleton |
| **1. Turn trainer** (recommended) | the 5 changes above, 120 turns, 6 functional units, old patterns as reference | ~3–4 days + content | Directly targets casual speech; the gap no product owns |
| **3. Full speaking gym** | 1 + dialogue units + shadowing + latency/rep-taking score | ~1 week+ | Best long-term; needs audio pipeline and more content |

## 9. Decisions needed

1. Audio: bundled MP3s (route B) or on-device TTS (route A)?
2. Option 1, 2, or 3?
3. Who writes the 120 turns — me (draft + you review) or do you have decks/sentences to seed from?
4. Keep the 50 patterns as a reference library, or remove them?

## 10. Sources

Casual linguistics: [Tae Kim — ending particles](https://guidetojapanese.org/learn/grammar/sentence_ending),
[Tae Kim — casual patterns](https://guidetojapanese.org/learn/grammar/slang),
[Japanese with Anime — contractions](https://www.japanesewithanime.com/2019/07/contractions.html),
[Migaku — casual form](https://migaku.com/blog/japanese/japanese-casual-form),
[Tofugu — んだ/んです](https://www.tofugu.com/japanese-grammar/explanatory-nda-ndesu-noda-nodesu/),
[Tofugu — だ vs です](https://www.tofugu.com/japanese/da-vs-desu-in-real-life/),
[CEJC sentence-final particles](https://conference.wdc-jp.com/jass/48/contents/common/doc/7-2.pdf),
[Luo — contraction teaching](https://www.taiwanjapanese.url.tw/GAKUHO/27.files/No27-B10.pdf),
[Shimojo — zero particle](https://twpl.library.utoronto.ca/index.php/twpl/article/download/6178/3167/0),
[Tofugu — aizuchi](https://www.tofugu.com/japanese/aizuchi-japanese-listening/),
[Tofugu — と](https://www.tofugu.com/japanese-grammar/particle-to/),
[Tofugu — ね](https://www.tofugu.com/japanese-grammar/particle-ne/),
[Tofugu — よ](https://www.tofugu.com/japanese-grammar/particle-yo/),
[Tofugu — senpai](https://www.tofugu.com/japanese/senpai/),
[Maggie Sensei — 若者言葉](https://maggiesensei.com/2010/05/07/%E8%8B%A5%E8%80%85%E8%A8%80%E8%91%89wakamono-kotoba-young-peoples-japanese/).

Pedagogy: [Norris & Ortega](https://onlinelibrary.wiley.com/doi/abs/10.1111/0023-8333.00136),
[Ellis 2006](https://faculty.weber.edu/tmathews/sli/readings/ellis%202006.pdf),
[Shintani 2015](https://academic.oup.com/applij/article-abstract/36/3/306/2422461),
[DeKeyser & Suzuki 2025](https://yuichisuzuki.net/wp-content/uploads/2025/07/PreprintDeKeyser-R.-M.-Suzuki-Y.-2025.-Skill-acquisition-theory.-In-B.-VanPatten-G.-D.-Keating-S.-Wulff-Eds.-Theories-in-second-language-acquisition-An-introduction-4th-ed.-pp.-157-182-.pdf),
[Mackey 1999](https://eprints.lancs.ac.uk/id/eprint/59850/1/download5.pdf),
[Mackey & Goo](https://eprints.lancs.ac.uk/id/eprint/59863),
[Kang, Gollan & Pashler](https://doi.org/10.3758/s13423-013-0450-z),
[Rose et al.](https://doi.org/10.1111/lang.12602),
[Erman & Warren](https://lextutor.ca/multiwords/n_gram/erman_warren_2000.pdf),
[Wray 2000](https://academic.oup.com/applij/article/21/4/463/183112),
[Lyster & Saito](https://doi.org/10.1017/s0272263109990520),
[de Jong & Perfetti](https://sites.pitt.edu/~perfetti/PDF/de%20Jong%20Language%20Learning.pdf),
[Pienemann 1984](https://doi.org/10.1017/s0272263100005015),
[Huter 1997](https://phin.upb.de/phin2/p2t2.htm),
[Kawaguchi 2000](https://doi.org/10.1111/1467-9582.00063),
[pretesting effect](https://doi.org/10.1037/a0016496),
[interleaving](https://yuichisuzuki.net/wp-content/uploads/2023/04/Nakata-Suzuki-2019-MLJ.pdf).

Market: [Bunpro](https://bunpro.jp/pricing), [Tofugu's Bunpro review](https://www.tofugu.com/reviews/bunpro/),
[ghost reviews](https://community.bunpro.jp/t/ghost-reviews-update-july-12-2018/315),
[Renshuu forum](https://www.renshuu.org/forums/topics/17641/),
[NativShark](https://www.nativshark.com/pricing),
[Satori](https://www.satorireader.com/how-it-works),
[Migaku](https://migaku.com/grammar),
[Jalup review](https://www.reddit.com/r/LearnJapanese/comments/1p1kp58/i_completed_jalup_heres_my_review/),
[learner complaint: know but can't produce](https://www.reddit.com/r/LearnJapanese/comments/gjim2j/i_know_the_grammar_structure_but_cannot_produce/),
[Bunpro sentence-memorisation thread](https://www.reddit.com/r/LearnJapanese/comments/u44fg7/opinions_on_bunpro_for_grammar/),
[textbook vs casual thread](https://www.reddit.com/r/LearnJapanese/comments/6kq5qy/difference_between_textbook_japanese_and_casual/).
